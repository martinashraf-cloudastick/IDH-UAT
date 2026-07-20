public class ProductFamilyTargetDistributionBatch implements Database.Batchable<SObject> {
    
    private Map<String, Decimal> familyTargetMap;
    private Map<String, Decimal> familyTotalRevenueMap = new Map<String, Decimal>();
    private String subCompany;
    private Integer currentYear;
    private Integer lastYear;
    private String revenueField;
    private String targetField;
    private Id targetSettingId;
    
    public ProductFamilyTargetDistributionBatch(Map<String, Decimal> familyTargets, String subCompany, Id targetSettingId) {
        this.familyTargetMap = familyTargets;
        this.subCompany = subCompany;
        this.currentYear = Date.today().year();
        this.lastYear = Date.today().year() - 1;
        this.targetSettingId = targetSettingId;
        List<String> fields = getRevenueAndTargetFields(subCompany);
        this.revenueField = fields[0];
        this.targetField = fields[1];
        
        if (this.revenueField == null) {
            throw new IllegalArgumentException('Invalid Sub Company: ' + subCompany);
        }
        
        // sum revenue by product family for last year
        String aggQuery =
            'SELECT Product__r.Family family, SUM(' + revenueField + ') totalRevenue ' +
            'FROM Product_Target_Revenue__c ' +
            'WHERE Type__c = \'Year\' ' +
            'AND Year__c = :lastYear ' +
            'AND Product__r.Family != null ' +
            'GROUP BY Product__r.Family ' +
            'ORDER BY Product__r.Family';
        
        System.debug('Aggregate Query: ' + aggQuery);
        List<AggregateResult> results = Database.query(aggQuery);
        for (AggregateResult ar : results) {
            String family = (String)ar.get('family');
            Decimal totalRevenue = (Decimal)ar.get('totalRevenue');
            familyTotalRevenueMap.put(family, totalRevenue);
        }
    }
    
    public Database.QueryLocator start(Database.BatchableContext bc) {
        List<String> quotedFamilies = new List<String>();
        for (String fam : familyTargetMap.keySet()) {
            String safeFam = fam.replace('\'', '\\\'');
            quotedFamilies.add('\'' + safeFam + '\'');
        }
        String families = String.join(quotedFamilies, ', ');
        System.debug('Processing families: ' + families);
        String query =
            'SELECT Id, Family, ' +
            '(SELECT Id, ' + revenueField + ', Year__c, Type__c FROM Product_Target_Revenues__r ' +
            'WHERE Type__c = \'Year\' AND (Year__c = :lastYear OR Year__c = :currentYear)) ' +
            'FROM Product2 WHERE Family IN (' + families + ')';
        
        System.debug('Batch Query: ' + query);
        // System.debug('familyTargetMap: ' + familyTargetMap);
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext bc, List<Product2> scope) {
        list<Product_Target_Revenue__c> ptrsToUpdate = new list<Product_Target_Revenue__c>();
        for (Product2 product : scope) {
            // find current year ptr and last year ptr
            Product_Target_Revenue__c currentYearPtr;
            Product_Target_Revenue__c lastYearPtr;
            for (Product_Target_Revenue__c ptr : product.Product_Target_Revenues__r) {
                if (ptr.Year__c == currentYear) {
                    currentYearPtr = ptr;
                } else if (ptr.Year__c == lastYear && ptr.get(revenueField) != null && (Decimal)ptr.get(revenueField) > 0) {
                    lastYearPtr = ptr;
                    system.debug('==========='+ lastYearPtr);
                }
            }
               system.debug('==========='+ lastYearPtr);
            if (currentYearPtr == null || lastYearPtr == null)
                continue;
            
            // current year target = (last year revenue / total last year revenue for family) * family target
            Decimal lastYearRevenue = (Decimal)lastYearPtr.get(revenueField);
            Decimal familyTarget = familyTargetMap.get(product.Family);
            Decimal totalFamilyLastYearRevenue = familyTotalRevenueMap.get(product.Family);
            if (familyTarget == null || totalFamilyLastYearRevenue == null || totalFamilyLastYearRevenue <= 0) {
                System.debug('Skipping product ' + product.Id + ' - no target or no revenue for family ' + product.Family);
                continue;
            }
            Decimal currentYearTarget = (lastYearRevenue / totalFamilyLastYearRevenue) * familyTarget;
            currentYearPtr.put(targetField, currentYearTarget);
            ptrsToUpdate.add(currentYearPtr);
        }
        
        
        // Partial update
        if (!ptrsToUpdate.isEmpty()) {
            System.debug('Updating ' + ptrsToUpdate.size() + ' Product_Target_Revenue__c records.');
            Database.SaveResult[] results = Database.update(ptrsToUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('Failed to update Product_Target_Revenue__c Id: ' + ptrsToUpdate[i].Id + ', Error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        System.debug('ProductFamilyTargetDistributionBatch completed for Sub Company: ' + subCompany);
        
        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedBy.Email
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];
        
        System.debug('Batch Status: ' + job.Status +
            ', Processed: ' + job.JobItemsProcessed + '/' + job.TotalJobItems +
            ', Errors: ' + job.NumberOfErrors);
    }
    
    private List<String> getRevenueAndTargetFields(String subCompany) {
        if (subCompany == 'Al Borg') {
            return new List<String>{'AlBorg_Revenue__c', 'AlBorgTarget__c'};
        } else if (subCompany == 'Borgscan') {
            return new List<String>{'AlBorgscan_Revenue__c', 'AlBorgscanTarget__c'};
        } else if (subCompany == 'Al Mokhtabar') {
            return new List<String>{'AlMokhtabar_Revenue__c', 'AlMokhtabarTarget__c'};
        }
        return null;
    }
}