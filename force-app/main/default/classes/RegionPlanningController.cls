public with sharing class RegionPlanningController {
    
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
    
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getTargetTypeOptions() {
        return new List<PicklistOption>{
            new PicklistOption('Revenue', 'Revenue'),
            new PicklistOption('Visits', 'Visits'),
            new PicklistOption('Tests', 'Tests')
        };
    }
    
    @AuraEnabled
    public static RegionResultWrapper getRegionRevenues(String subCompany, String targetType, Id targetSettingsRecordId) {
        try {
            if (String.isBlank(subCompany)) {
                throw new AuraHandledException('Sub Company is required.');
            }
            
            if (String.isBlank(targetType)) {
                throw new AuraHandledException('Target Type is required.');
            }
            
            String revenueField = getRevenueFieldName(subCompany, targetType);
            if (revenueField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination.');
            }
            
            String branchTargetField = getTargetFieldName(subCompany, targetType);
            if (branchTargetField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination for branch target.');
            }
            
            // Query 1: Get last year revenue aggregated by Region (for share calculation and display)
            String lastYearRevenueQuery =
                'SELECT Account__r.Region__c region, SUM(' + revenueField + ') totalRevenue ' +
                'FROM AccountTargetRevenue__c ' +
                'WHERE Type__c = \'Year\' ' +
                'AND Year__c = :lastYear ' +
                'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
                'AND Account__r.Sub_Company__c = :subCompany ' +
                'AND Account__r.Region__c != null ' +
                'GROUP BY Account__r.Region__c ' +
                'ORDER BY Account__r.Region__c';
            
            List<AggregateResult> lastYearResults = Database.query(lastYearRevenueQuery);
            System.debug('last year results: ' + lastYearResults);
            
            // Get Account IDs of established branches (those with last year data)
            Set<Id> establishedAccountIds = new Set<Id>();
            for (AccountTargetRevenue__c atr : [
                SELECT Account__c FROM AccountTargetRevenue__c
                WHERE Type__c = 'Year'
                AND Year__c = :lastYear
                AND Account__r.Record_Type_Name__c = 'Branch'
                AND Account__r.Sub_Company__c = :subCompany
            ]) {
                establishedAccountIds.add(atr.Account__c);
            }
            System.debug('Established branch account count: ' + establishedAccountIds.size());
            
            // Query 2: Get current year targets aggregated by Region (only established branches)
            String currentYearTargetQuery =
                'SELECT Account__r.Region__c region, SUM(' + branchTargetField + ') totalTarget ' +
                'FROM AccountTargetRevenue__c ' +
                'WHERE Type__c = \'Year\' ' +
                'AND Year__c = :currentYear ' +
                'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
                'AND Account__r.Sub_Company__c = :subCompany ' +
                'AND Account__r.Region__c != null ' +
                'AND Account__c IN :establishedAccountIds ' +
                'GROUP BY Account__r.Region__c ' +
                'ORDER BY Account__r.Region__c';
            
            List<AggregateResult> currentYearResults = Database.query(currentYearTargetQuery);
            System.debug('current year results: ' + currentYearResults);
            
            // Build map of region -> current year target
            Map<String, Decimal> regionToCurrentTarget = new Map<String, Decimal>();
            Decimal totalSubCompanyTarget = 0;
            for (AggregateResult ar : currentYearResults) {
                String regionName = (String)ar.get('region');
                Decimal target = (Decimal)ar.get('totalTarget');
                if (target != null) {
                    regionToCurrentTarget.put(regionName, target);
                    totalSubCompanyTarget += target;
                }
            }
            
            if (lastYearResults.isEmpty()) {
                RegionResultWrapper emptyResult = new RegionResultWrapper();
                emptyResult.regions = new List<RegionRevenueWrapper>();
                emptyResult.totalAnnualTarget = totalSubCompanyTarget;
                emptyResult.totalLastYearRevenue = 0;
                return emptyResult;
            }
            
            // Calculate total last year revenue across all regions for this subCompany (for share calculation)
            Decimal totalLastYearRevenue = 0;
            for (AggregateResult ar : lastYearResults) {
                Decimal rev = (Decimal)ar.get('totalRevenue');
                if (rev != null) {
                    totalLastYearRevenue += rev;
                }
            }
            
            List<RegionRevenueWrapper> wrappers = new List<RegionRevenueWrapper>();
            for (AggregateResult ar : lastYearResults) {
                String regionName = (String)ar.get('region');
                Decimal revenue = (Decimal)ar.get('totalRevenue');
                
                if (revenue == null || revenue <= 0) {
                    continue;
                }
                
                Decimal revenueShare = (totalLastYearRevenue > 0)
                    ? (revenue / totalLastYearRevenue) * 100
                    : 0;
                
                // Get current year target from the aggregated branch targets (set by Branch Planning)
                Decimal currentYearTarget = regionToCurrentTarget.containsKey(regionName)
                    ? regionToCurrentTarget.get(regionName)
                    : 0;
                
                RegionRevenueWrapper wrapper = new RegionRevenueWrapper();
                wrapper.regionName = regionName;
                wrapper.lastYearRevenue = revenue;
                wrapper.revenueShare = revenueShare;
                wrapper.currentYearTarget = currentYearTarget;
                wrapper.subCompany = subCompany;
                wrapper.targetType = targetType;
                wrappers.add(wrapper);
            }
            
            System.debug('Region Wrappers: ' + wrappers.size());
            
            RegionResultWrapper result = new RegionResultWrapper();
            result.regions = wrappers;
            result.totalAnnualTarget = totalSubCompanyTarget;
            result.totalLastYearRevenue = totalLastYearRevenue;
            return result;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching region revenues: ' + e.getMessage());
        }
    }
    
    @AuraEnabled
    public static AreaResultWrapper getAreaRevenues(String regionName, Decimal regionTarget, String subCompany, String targetType) {
        try {
            if (String.isBlank(regionName)) {
                throw new AuraHandledException('Region name is required.');
            }
            
            if (String.isBlank(subCompany)) {
                throw new AuraHandledException('Sub Company is required.');
            }
            
            if (String.isBlank(targetType)) {
                throw new AuraHandledException('Target Type is required.');
            }
            
            String revenueField = getRevenueFieldName(subCompany, targetType);
            if (revenueField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination.');
            }
            
            String branchTargetField = getTargetFieldName(subCompany, targetType);
            if (branchTargetField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination for branch target.');
            }
            
            // Query 1: Get last year revenue aggregated by Area within this Region
            String lastYearRevenueQuery =
                'SELECT Account__r.Area__c area, SUM(' + revenueField + ') totalRevenue ' +
                'FROM AccountTargetRevenue__c ' +
                'WHERE Type__c = \'Year\' ' +
                'AND Year__c = :lastYear ' +
                'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
                'AND Account__r.Sub_Company__c = :subCompany ' +
                'AND Account__r.Region__c = :regionName ' +
                'AND Account__r.Area__c != null ' +
                'GROUP BY Account__r.Area__c ' +
                'ORDER BY Account__r.Area__c';
            
            List<AggregateResult> lastYearResults = Database.query(lastYearRevenueQuery);
            System.debug('Area last year results for region ' + regionName + ': ' + lastYearResults);
            
            if (lastYearResults.isEmpty()) {
                AreaResultWrapper emptyResult = new AreaResultWrapper();
                emptyResult.areas = new List<AreaRevenueWrapper>();
                emptyResult.regionTarget = regionTarget;
                emptyResult.totalLastYearRevenue = 0;
                return emptyResult;
            }
            
            // Calculate total last year revenue within this region (for share calculation)
            Decimal totalLastYearRevenue = 0;
            for (AggregateResult ar : lastYearResults) {
                Decimal rev = (Decimal)ar.get('totalRevenue');
                if (rev != null) {
                    totalLastYearRevenue += rev;
                }
            }
            
            // Get established branch Account IDs (those with last year data) for this region
            Set<Id> establishedAccountIds = new Set<Id>();
            for (AccountTargetRevenue__c atr : [
                SELECT Account__c FROM AccountTargetRevenue__c
                WHERE Type__c = 'Year'
                AND Year__c = :lastYear
                AND Account__r.Record_Type_Name__c = 'Branch'
                AND Account__r.Sub_Company__c = :subCompany
                AND Account__r.Region__c = :regionName
            ]) {
                establishedAccountIds.add(atr.Account__c);
            }
            
            // Query 2: Get current year targets aggregated by Area (established branches only)
            String currentYearTargetQuery =
                'SELECT Account__r.Area__c area, SUM(' + branchTargetField + ') totalTarget ' +
                'FROM AccountTargetRevenue__c ' +
                'WHERE Type__c = \'Year\' ' +
                'AND Year__c = :currentYear ' +
                'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
                'AND Account__r.Sub_Company__c = :subCompany ' +
                'AND Account__r.Region__c = :regionName ' +
                'AND Account__r.Area__c != null ' +
                'AND Account__c IN :establishedAccountIds ' +
                'GROUP BY Account__r.Area__c';
            
            List<AggregateResult> currentYearResults = Database.query(currentYearTargetQuery);
            System.debug('Area current year target results for region ' + regionName + ': ' + currentYearResults);
            
            Map<String, Decimal> areaToCurrentTarget = new Map<String, Decimal>();
            for (AggregateResult ar : currentYearResults) {
                String area = (String)ar.get('area');
                Decimal target = (Decimal)ar.get('totalTarget');
                if (target != null) {
                    areaToCurrentTarget.put(area, target);
                }
            }
            
            List<AreaRevenueWrapper> wrappers = new List<AreaRevenueWrapper>();
            for (AggregateResult ar : lastYearResults) {
                String areaName = (String)ar.get('area');
                Decimal revenue = (Decimal)ar.get('totalRevenue');
                
                if (revenue == null || revenue <= 0) {
                    continue;
                }
                
                // Calculate share within this region
                Decimal revenueShare = (totalLastYearRevenue > 0)
                    ? (revenue / totalLastYearRevenue) * 100
                    : 0;
                
                // Use actual branch target sum for this area instead of proportional calculation
                Decimal defaultTarget = areaToCurrentTarget.containsKey(areaName)
                    ? areaToCurrentTarget.get(areaName)
                    : 0;
                
                AreaRevenueWrapper wrapper = new AreaRevenueWrapper();
                wrapper.areaName = areaName;
                wrapper.regionName = regionName;
                wrapper.lastYearRevenue = revenue;
                wrapper.revenueShare = revenueShare;
                wrapper.defaultTarget = defaultTarget;
                wrapper.subCompany = subCompany;
                wrapper.targetType = targetType;
                wrappers.add(wrapper);
            }
            
            System.debug('Area Wrappers for region ' + regionName + ': ' + wrappers.size());
            
            AreaResultWrapper result = new AreaResultWrapper();
            result.areas = wrappers;
            result.regionTarget = regionTarget;
            result.totalLastYearRevenue = totalLastYearRevenue;
            return result;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching area revenues: ' + e.getMessage());
        }
    }
    
    @AuraEnabled
    public static String submitAllTargets(List<RegionAreaInput> allRegionAreas, String subCompany, String targetType) {
        try {
            if (allRegionAreas == null || allRegionAreas.isEmpty()) {
                throw new AuraHandledException('No region/area targets provided.');
            }
            
            if (String.isBlank(subCompany)) {
                throw new AuraHandledException('Sub Company is required.');
            }
            
            if (String.isBlank(targetType)) {
                throw new AuraHandledException('Target Type is required.');
            }
            
            String branchTargetField = getTargetFieldName(subCompany, targetType);
            if (branchTargetField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination.');
            }
            
            String revenueField = getRevenueFieldName(subCompany, targetType);
            if (revenueField == null) {
                throw new AuraHandledException('Invalid Sub Company or Target Type combination for revenue field.');
            }
            
            // Validate that total areas within each region equals the region target
            for (RegionAreaInput regionInput : allRegionAreas) {
                Decimal totalAreaTarget = 0;
                for (AreaTargetInput areaInput : regionInput.areas) {
                    if (areaInput.currentYearTarget != null) {
                        totalAreaTarget += areaInput.currentYearTarget;
                    }
                }
                
                Decimal tolerance = 1;
                if (Math.abs(totalAreaTarget - regionInput.regionTarget) > tolerance) {
                    throw new AuraHandledException('Region "' + regionInput.regionName + '": Area total (' +
                        totalAreaTarget + ') must equal region target (' + regionInput.regionTarget + ').');
                }
            }
            
            // Build a map of Area -> new target for processing
            Map<String, Decimal> areaToNewTarget = new Map<String, Decimal>();
            for (RegionAreaInput regionInput : allRegionAreas) {
                for (AreaTargetInput areaInput : regionInput.areas) {
                    areaToNewTarget.put(areaInput.areaName, areaInput.currentYearTarget);
                }
            }
            
            // Execute the batch job to distribute targets
            RegionTargetDistributionBatch batchJob = new RegionTargetDistributionBatch(areaToNewTarget, subCompany, targetType);
            Id batchJobId = Database.executeBatch(batchJob, 200);
            
            System.debug('Started RegionTargetDistributionBatch with Job Id: ' + batchJobId);
            
            return 'Target distribution job started successfully. Job ID: ' + batchJobId + '. You will receive an email notification when the job completes.';
            
        } catch (AuraHandledException ahe) {
            System.debug(LoggingLevel.ERROR, 'submitAllTargets AuraHandledException: ' + ahe.getStackTraceString());
            throw ahe;
        } catch (Exception e) {
            String errorMsg = 'Error submitting all targets: ' + e.getMessage() + ' | ' + e.getStackTraceString();
            System.debug(LoggingLevel.ERROR, errorMsg);
            AuraHandledException ahe = new AuraHandledException(errorMsg);
            ahe.setMessage(errorMsg);
            throw ahe;
        }
    }
    
    public static String getRevenueFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue') {
                return 'AlBorg_Revenue__c';
            } else if (targetType == 'Visits') {
                return 'AlBorgNumberofVisits__c';
            } else if (targetType == 'Tests') {
                return 'AlBorgNumberofTests__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue') {
                return 'AlBorgscan_Revenue__c';
            } else if (targetType == 'Visits') {
                return 'AlBorgscanNumberofVisits__c';
            } else if (targetType == 'Tests') {
                return 'AlBorgscanNumberofTests__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue') {
                return 'AlMokhtabar_Revenue__c';
            } else if (targetType == 'Visits') {
                return 'AlMokhtabarNumberofvisits__c';
            } else if (targetType == 'Tests') {
                return 'AlMokhtabarNumberofTests__c';
            }
        }
        return null;
    }
    
    public static String getTargetFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue') {
                return 'Al_borg_Planned_Target__c';
            } else if (targetType == 'Visits') {
                return 'AlBorg_Visits_Planned_Target__c';
            } else if (targetType == 'Tests') {
                return 'AlBorg_Tests_Planned_Target__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue') {
                return 'Al_Borgscan_Planned_Target__c';
            } else if (targetType == 'Visits') {
                return 'AlBorgscan_Visits_Planned_Target__c';
            } else if (targetType == 'Tests') {
                return 'AlBorgscan_Tests_Planned_Target__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue') {
                return 'Al_Mokhtabar_Planned_Target__c';
            } else if (targetType == 'Visits') {
                return 'AlMokhtabar_Visits_Planned_Target__c';
            } else if (targetType == 'Tests') {
                return 'AlMokhtabar_Tests_Planned_Target__c';
            }
        }
        return null;
    }
    
    public static String getTotalTargetFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue') {
                return 'TotalBorgTarget__c';
            } else if (targetType == 'Visits') {
                return 'Total_Borg_Visits_Target__c';
            } else if (targetType == 'Tests') {
                return 'Total_Borg_Tests_Target__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue') {
                return 'TotalBorgscanTarget__c';
            } else if (targetType == 'Visits') {
                return 'Total_Borgscan_Visits_Target__c';
            } else if (targetType == 'Tests') {
                return 'Total_Borgscan_Tests_Target__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue') {
                return 'TotalMokhtabarTarget__c';
            } else if (targetType == 'Visits') {
                return 'Total_Mokhtabar_Visits_Target__c';
            } else if (targetType == 'Tests') {
                return 'Total_Mokhtabar_Tests_Target__c';
            }
        }
        return null;
    }
    
    // Wrapper Classes
    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
        
        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
    
    public class RegionRevenueWrapper {
        @AuraEnabled public String regionName { get; set; }
        @AuraEnabled public Decimal lastYearRevenue { get; set; }
        @AuraEnabled public Decimal revenueShare { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
        @AuraEnabled public String subCompany { get; set; }
        @AuraEnabled public String targetType { get; set; }
    }
    
    public class RegionTargetInput {
        @AuraEnabled public String regionName { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
        @AuraEnabled public String subCompany { get; set; }
        @AuraEnabled public String targetType { get; set; }
    }
    
    public class RegionResultWrapper {
        @AuraEnabled public List<RegionRevenueWrapper> regions { get; set; }
        @AuraEnabled public Decimal totalAnnualTarget { get; set; }
        @AuraEnabled public Decimal totalLastYearRevenue { get; set; }
    }
    
    public class AreaRevenueWrapper {
        @AuraEnabled public String areaName { get; set; }
        @AuraEnabled public String regionName { get; set; }
        @AuraEnabled public Decimal lastYearRevenue { get; set; }
        @AuraEnabled public Decimal revenueShare { get; set; }
        @AuraEnabled public Decimal defaultTarget { get; set; }
        @AuraEnabled public String subCompany { get; set; }
        @AuraEnabled public String targetType { get; set; }
    }
    
    public class AreaResultWrapper {
        @AuraEnabled public List<AreaRevenueWrapper> areas { get; set; }
        @AuraEnabled public Decimal regionTarget { get; set; }
        @AuraEnabled public Decimal totalLastYearRevenue { get; set; }
    }
    
    public class AreaTargetInput {
        @AuraEnabled public String areaName { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
    }
    
    public class RegionAreaInput {
        @AuraEnabled public String regionName { get; set; }
        @AuraEnabled public Decimal regionTarget { get; set; }
        @AuraEnabled public List<AreaTargetInput> areas { get; set; }
    }
}