public with sharing class ProductFamilyPlanningController {
    
    private static final Integer currentYear = Date.today().year();
    private static final Integer lastYear = Date.today().year() - 1;
    
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getSubCompanyOptions() {
        List<PicklistOption> options = new List<PicklistOption>();
        Schema.DescribeFieldResult fieldResult = Account.Sub_Company__c.getDescribe();
        List<Schema.PicklistEntry> picklistEntries = fieldResult.getPicklistValues();
        
        for (Schema.PicklistEntry entry : picklistEntries) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        return options;
    }
    
    @AuraEnabled
    public static ProductFamilyResultWrapper getProductFamilyRevenues(String subCompany, Decimal totalAnnualTarget, Id targetSettingsRecordId) {
        try {
            if (String.isBlank(subCompany)) {
                throw new AuraHandledException('Sub Company is required.');
            }
            
            String revenueField = getRevenueField(subCompany);
            if (revenueField == null) {
                throw new AuraHandledException('Unknown Sub Company: ' + subCompany);
            }
            
            String targetField = getTargetField(subCompany);
            if (targetField == null) {
                throw new AuraHandledException('Unknown Sub Company: ' + subCompany);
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
            
            // Get target from TargetSetting__c record
            String targetSettingsQuery = 'SELECT Id, ' + targetField + ' FROM TargetSetting__c WHERE Id = :targetSettingsRecordId LIMIT 1';
            TargetSetting__c targetSettings = Database.query(targetSettingsQuery);
            Decimal totalSubCompanyTarget = (Decimal)targetSettings.get(targetField) != null
                ? (Decimal)targetSettings.get(targetField)
                : 0;
            
            if (results.isEmpty()) {
                ProductFamilyResultWrapper emptyResult = new ProductFamilyResultWrapper();
                emptyResult.families = new List<ProductFamilyRevenueWrapper>();
                emptyResult.totalAnnualTarget = totalSubCompanyTarget;
                emptyResult.totalLastYearRevenue = 0;
                return emptyResult;
            }
            
            // Calculate total last year revenue across all families for this subCompany (for share calculation)
            Decimal totalLastYearRevenue = 0;
            for (AggregateResult ar : results) {
                Decimal rev = (Decimal)ar.get('totalRevenue');
                if (rev != null) {
                    totalLastYearRevenue += rev;
                }
            }
            
            // Use target from settings for current year allocation
            totalAnnualTarget = totalSubCompanyTarget;
            
            List<ProductFamilyRevenueWrapper> wrappers = new List<ProductFamilyRevenueWrapper>();
            for (AggregateResult ar : results) {
                String family = (String)ar.get('family');
                Decimal revenue = (Decimal)ar.get('totalRevenue');
                if (revenue == null || revenue <= 0) {
                    continue;
                }
                
                Decimal revenueShare = (totalLastYearRevenue > 0)
                    ? (revenue / totalLastYearRevenue) * 100
                    : 0;
                
                // Calculate current year target based on share
                Decimal currentYearTarget = (revenueShare / 100) * totalAnnualTarget;
                
                ProductFamilyRevenueWrapper wrapper = new ProductFamilyRevenueWrapper();
                wrapper.familyName = family;
                wrapper.lastYearRevenue = revenue;
                wrapper.revenueShare = revenueShare;
                wrapper.currentYearTarget = currentYearTarget;
                wrapper.subCompany = subCompany;
                wrappers.add(wrapper);
            }
            
            System.debug('Product Family Wrappers: ' + wrappers.size());
            
            ProductFamilyResultWrapper result = new ProductFamilyResultWrapper();
            result.families = wrappers;
            result.totalAnnualTarget = totalAnnualTarget;
            result.totalLastYearRevenue = totalLastYearRevenue;
            return result;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching product family revenues: ' + e.getMessage());
        }
    }
    
    private static String getRevenueField(String subCompany) {
        if (subCompany == 'Al Borg') {
            return 'AlBorg_Revenue__c';
        } else if (subCompany == 'Borgscan') {
            return 'AlBorgscan_Revenue__c';
        } else if (subCompany == 'Al Mokhtabar') {
            return 'AlMokhtabar_Revenue__c';
        }
        return null;
    }
    
    private static String getTargetField(String subCompany) {
        if (subCompany == 'Al Borg') {
            return 'TotalBorgTarget__c';
        } else if (subCompany == 'Borgscan') {
            return 'TotalBorgscanTarget__c';
        } else if (subCompany == 'Al Mokhtabar') {
            return 'TotalMokhtabarTarget__c';
        }
        return null;
    }
    
    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
        
        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
    
    public class ProductFamilyRevenueWrapper {
        @AuraEnabled public String familyName { get; set; }
        @AuraEnabled public Decimal lastYearRevenue { get; set; }
        @AuraEnabled public Decimal revenueShare { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
        @AuraEnabled public String subCompany { get; set; }
    }
    
    @AuraEnabled
    public static String submitProductFamilyTargets(List<ProductFamilyTargetInput> familyTargets, String subCompany, Id targetSettingsRecordId) {
        try {
            if (familyTargets == null || familyTargets.isEmpty()) {
                throw new AuraHandledException('No family targets provided.');
            }
            
            if (String.isBlank(subCompany)) {
                throw new AuraHandledException('Sub Company is required.');
            }
            
            // Convert list to map for batch processing
            Map<String, Decimal> familyTargetMap = new Map<String, Decimal>();
            for (ProductFamilyTargetInput input : familyTargets) {
                if (String.isNotBlank(input.familyName) && input.currentYearTarget != null) {
                    familyTargetMap.put(input.familyName, input.currentYearTarget);
                }
            }
            
            if (familyTargetMap.isEmpty()) {
                throw new AuraHandledException('No valid family targets to process.');
            }
            
            // Queue batch job
            ProductFamilyTargetDistributionBatch batch = new ProductFamilyTargetDistributionBatch(
                familyTargetMap,
            subCompany,
            targetSettingsRecordId
                );
            
            Id batchJobId = Database.executeBatch(batch, 200);
            
            System.debug('Batch job queued with ID: ' + batchJobId);
            return batchJobId;
            
        } catch (Exception e) {
            System.debug('Error submitting targets: ' + e.getMessage());
            throw new AuraHandledException('Error submitting product family targets: ' + e.getMessage());
        }
    }
    
    public class ProductFamilyTargetInput {
        @AuraEnabled public String familyName { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
        @AuraEnabled public String subCompany { get; set; }
    }
    
    public class ProductFamilyResultWrapper {
        @AuraEnabled public List<ProductFamilyRevenueWrapper> families { get; set; }
        @AuraEnabled public Decimal totalAnnualTarget { get; set; }
        @AuraEnabled public Decimal totalLastYearRevenue { get; set; }
    }
}