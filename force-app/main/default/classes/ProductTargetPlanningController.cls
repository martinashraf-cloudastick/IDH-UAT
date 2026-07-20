public with sharing class ProductTargetPlanningController {
    
    // ------------------------------------------------------------
    // 1. Get Product Family picklist values from Product2.Family
    // ------------------------------------------------------------
    @AuraEnabled(cacheable=true)
    public static List<String> getBusinessUnits() {
        List<String> results = new List<String>();
        Schema.DescribeFieldResult f = Product2.Family.getDescribe();
        
        for (Schema.PicklistEntry p : f.getPicklistValues()) {
            results.add(p.getLabel());
        }
        return results;
    }
    
    @AuraEnabled(cacheable=true)
    public static Decimal getFamilyTarget(String businessUnit, String subCompany) {
        Integer currentYear = Date.today().year();
        String targetField = resolveTargetField(subCompany);
        String aggQuery = 'SELECT SUM(' + targetField + ') totalTarget ' +
            'FROM Product_Target_Revenue__c ' +
            'WHERE Year__c = :currentYear ' +
            'AND Product__r.Family = :businessUnit ' +
            'AND Type__c = \'' + 'Year' + '\'';
        
        List<AggregateResult> results = Database.query(aggQuery);
        return results.isEmpty() ? 0 : (Decimal)results[0].get('totalTarget');
    }
    
    public static Decimal getFamilyLastYearRevenue(String businessUnit, String subCompany) {
        Integer lastYear = Date.today().year() - 1;
        String revenueField = resolveRevenueField(subCompany);
        String aggQuery = 'SELECT SUM(' + revenueField + ') totalRevenue ' +
            'FROM Product_Target_Revenue__c ' +
            'WHERE Year__c = :lastYear ' +
            'AND Product__r.Family = :businessUnit ' +
            'AND Type__c = \'' + 'Year' + '\'';
        
        List<AggregateResult> results = Database.query(aggQuery);
        return results.isEmpty() ? 0 : (Decimal)results[0].get('totalRevenue');
    }
    
    // ------------------------------------------------------------
    // 2. Query last-year Product_Target_Revenue__c records
    //    Based on Business Unit + Sub-company
    // ------------------------------------------------------------
    @AuraEnabled(cacheable=true)
    public static List<WrapperRow> getLastYearData(String businessUnit,
    String subCompany) {
        
        if (String.isBlank(subCompany) || subCompany == 'None') {
            throw new AuraHandledException('Please choose a sub-company.');
        }
        
        Integer lastYear = Date.today().year() - 1;
        
        List<Product_Target_Revenue__c> records = [
            SELECT Id, Name, Product__c, Product__r.Name, Product__r.Family,
                   Year__c, Month__c,
                   Revenue__c,Type__c,
                   AlBorg_Revenue__c, AlBorgTarget__c,
                   AlBorgscan_Revenue__c, AlBorgscanTarget__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarTarget__c, Walkin_Revenue__c, Corporate_Revenue__c, WalkinTarget__c, CorporateTarget__c,
                   Current_Year_Revenue__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :lastYear
              AND Product__r.Family = :businessUnit
              AND Current_Year_Revenue__c = null
              AND Type__c = 'Year'
            ORDER BY Product__r.Name, Month__c
            // LIMIT 2000
        ];
        
        String revField    = resolveRevenueField(subCompany);
        String targetField = resolveTargetField(subCompany);
        
        Decimal businessUnitLastYearRevenue =  getFamilyLastYearRevenue(businessUnit, subCompany);
        Decimal businessUnitTarget = getFamilyTarget(businessUnit, subCompany);
        List<WrapperRow> response = new List<WrapperRow>();
        for (Product_Target_Revenue__c r : records) {
            Decimal revenue = r.get(revField) != null ? (Decimal) r.get(revField) : 0;
            Decimal target = 0;
            Decimal revenueShare = 0;
            if (businessUnitLastYearRevenue > 0 && businessUnitTarget > 0) {
                revenueShare = revenue / businessUnitLastYearRevenue;
                target = (businessUnitTarget * revenueShare);
            }
            
            response.add(new WrapperRow(
                r.Id,
            r.Product__r != null ? r.Product__r.Name : null,
            r.Year__c,
            revenue,
            revenueShare.setScale(3),
            target
                ));
        }
        
        return response;
    }
    
    
    // ------------------------------------------------------------
    // 3. Start Batch to apply factor & distribute targets
    //    distribution: list of 12 percentages that must sum to 100
    // ------------------------------------------------------------
    public class ProductTargetInput {
        @AuraEnabled public Id recordId { get; set; }
        @AuraEnabled public Decimal targetValue { get; set; }
    }
    
    @AuraEnabled
    public static String startBatch(String businessUnit,
    String subCompany,
    List<ProductTargetInput> targets,
    List<Decimal> distribution) {
        
        if (String.isBlank(subCompany) || subCompany == 'None') {
            throw new AuraHandledException('Please choose a sub-company.');
        }
        
        if (targets == null || targets.isEmpty()) {
            throw new AuraHandledException('Please enter at least one target.');
        }
        
        if (distribution == null || distribution.size() != 12) {
            throw new AuraHandledException('Distribution list must contain 12 values (one per month).');
        }
        
        Decimal totalDist = 0;
        for (Decimal d : distribution) {
            if (d != null) {
                totalDist += d;
            }
        }
        if (totalDist.setScale(2) != 100.00) {
            throw new AuraHandledException(
                'Distribution percentages must total 100%. Current total: ' +
                String.valueOf(totalDist.setScale(2))
                );
        }
        
        // Sum all user-entered targets
        Decimal totalTargets = 0;
        Map<Id, Decimal> targetMap = new Map<Id, Decimal>();
        for (ProductTargetInput t : targets) {
            if (t == null || t.recordId == null) {
                continue;
            }
            Decimal tv = t.targetValue == null ? 0 : t.targetValue;
            totalTargets += tv;
            targetMap.put(t.recordId, tv);
        }
        
        if (targetMap.isEmpty()) {
            throw new AuraHandledException('No valid targets were provided.');
        }
        
        // Get total allowed target for this family + sub-company using aggregate
        Integer currentYear = Date.today().year();
        String targetField = resolveTargetField(subCompany);
        
        String aggQuery = 'SELECT SUM(' + targetField + ') totalTarget ' +
            'FROM Product_Target_Revenue__c ' +
            'WHERE Year__c = :currentYear ' +
            'AND Product__r.Family = :businessUnit ' +
            'AND Current_Year_Revenue__c = null ' +
            'AND Type__c = \'' + 'Year' + '\'';
        
        List<AggregateResult> aggResults = Database.query(aggQuery);
        Decimal familyTotalTarget = 0;
        if (!aggResults.isEmpty() && aggResults[0].get('totalTarget') != null) {
            familyTotalTarget = (Decimal) aggResults[0].get('totalTarget');
        }
        
        if (familyTotalTarget <= 0) {
            throw new AuraHandledException('No total target found for this family and sub-company.');
        }
        
        if (totalTargets > familyTotalTarget) {
            throw new AuraHandledException('Total entered targets (' + String.valueOf(totalTargets.setScale(2)) +
                ') exceed allowed family target (' + String.valueOf(familyTotalTarget.setScale(2)) + ').');
        }
        
        Database.executeBatch(
            new ProductTargetRevenueBatch(businessUnit, subCompany, targetMap, distribution),
        200
            );
        
        return 'Batch started';
    }
    
    
    // ------------------------------------------------------------
    // Dynamic revenue field selector
    // ------------------------------------------------------------
    private static String resolveRevenueField(String subCompany) {
        if (subCompany == 'AlBorg')      return 'AlBorg_Revenue__c';
        if (subCompany == 'AlBorgscan')  return 'AlBorgscan_Revenue__c';
        if (subCompany == 'AlMokhtabar') return 'AlMokhtabar_Revenue__c';
        if (subCompany == 'Walkin')    return 'Walkin_Revenue__c';
        if (subCompany == 'Corporate')    return 'Corporate_Revenue__c';
        throw new AuraHandledException('Invalid sub-company');
    }
    
    // ------------------------------------------------------------
    // Dynamic target field selector
    // ------------------------------------------------------------
    private static String resolveTargetField(String subCompany) {
        if (subCompany == 'AlBorg')      return 'AlBorgTarget__c';
        if (subCompany == 'AlBorgscan')  return 'AlBorgscanTarget__c';
        if (subCompany == 'AlMokhtabar') return 'AlMokhtabarTarget__c';
        if (subCompany == 'Walkin')    return 'WalkinTarget__c';
        if (subCompany == 'Corporate')    return 'CorporateTarget__c';
        throw new AuraHandledException('Invalid sub-company');
    }
    
    // ------------------------------------------------------------
    // Wrapper returned to LWC
    // ------------------------------------------------------------
    public class WrapperRow {
        @AuraEnabled public Id recordId;
        // @AuraEnabled public String name;
        @AuraEnabled public String productName;
        // @AuraEnabled public String family;
        @AuraEnabled public Decimal year;
        // @AuraEnabled public Decimal month;
        @AuraEnabled public Decimal revenue;
        @AuraEnabled public Decimal revenueShare;
        @AuraEnabled public Decimal targetValue;
        
        public WrapperRow(Id recordId,
        String productName,
        Decimal year,
        Decimal revenue, Decimal revenueShare, Decimal targetValue) {
            
            this.recordId   = recordId;
            this.productName = productName;
            this.year       = year;
            this.revenue    = revenue;
            this.revenueShare = revenueShare;
            this.targetValue = targetValue;
        }
    }
}