public with sharing class BranchPlanningController {
    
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
    
    public static String getRevenueFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue'){
                return 'AlBorg_Revenue__c';
            } else if (targetType == 'Visits'){
                return 'AlBorgNumberofVisits__c';
            } else if (targetType == 'Tests'){
                return 'AlBorgNumberofTests__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue'){
                return 'AlBorgscan_Revenue__c';
            } else if (targetType == 'Visits'){
                return 'AlBorgscanNumberofVisits__c';
            } else if (targetType == 'Tests'){
                return 'AlBorgscanNumberofTests__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue'){
                return 'AlMokhtabar_Revenue__c';
            } else if (targetType == 'Visits'){
                return 'AlMokhtabarNumberofvisits__c';
            } else if (targetType == 'Tests'){
                return 'AlMokhtabarNumberofTests__c';
            }
        }
        return null;
    }
    
    @AuraEnabled
    public static List<AccountRevenueWrapper> getFilteredBranches(String subCompany, String targetType) {
        try {
            // 1) Get ATRs for last year and this subCompany, only branches, revenue > 0
            String revenueField;
            revenueField = getRevenueFieldName(subCompany, targetType);
            if (revenueField == null) {
                throw new AuraHandledException('Invalid Sub-Company or Target Type');
            }
            String atrsQuery =
                'SELECT Id, Account__c, ' + revenueField +
                ' FROM AccountTargetRevenue__c' +
                ' WHERE Year__c = :lastYear' +
                ' AND Type__c = \'Year\'' +
                ' AND ' + revenueField + ' > 0' +
                ' AND Account__r.Record_Type_Name__c = \'Branch\'' +
                ' LIMIT 200';
            
            List<AccountTargetRevenue__c> atrs = Database.query(atrsQuery);
            System.debug('Filtered ATRs Size: ' + atrs.size());
            if (atrs.isEmpty()) {
                return new List<AccountRevenueWrapper>();
            }
            
            Set<Id> accountIds = new Set<Id>();
            for (AccountTargetRevenue__c atr : atrs) {
                accountIds.add(atr.Account__c);
            }
            
            // 2) Query the branch accounts for those IDs
            String query =
                'SELECT Id, Sub_Company__c, Name,' +
                ' (SELECT Id, Year__c, ' + revenueField +
                '  FROM AccountTargetRevenues__r' +
                '  WHERE Type__c = \'Year\' AND Year__c = :lastYear)' +
                ' FROM Account' +
                ' WHERE Record_Type_Name__c = \'Branch\'' +
                ' AND Id IN :accountIds';
            
            if (String.isNotBlank(subCompany)) {
                query += ' AND Sub_Company__c = :subCompany';
            }
            
            System.debug('getFilteredBranches query: ' + query);
            List<Account> accounts = Database.query(query);
            System.debug('Filtered Accounts Size: ' + accounts.size());
            
            // 3) Get total subCompany revenue
            Decimal subCompanyLastYearRevenue = getBranchesLastYearRevenues(subCompany, targetType);
            
            if (subCompanyLastYearRevenue == null || subCompanyLastYearRevenue == 0) {
                return new List<AccountRevenueWrapper>();
            }
            
            // 4) Build wrappers using the same branch revenue logic
            List<AccountRevenueWrapper> wrappedAccounts = new List<AccountRevenueWrapper>();
            for (Account acc : accounts) {
                if (acc.AccountTargetRevenues__r.isEmpty()) {
                    continue;
                }
                AccountTargetRevenue__c atr = acc.AccountTargetRevenues__r[0];
                
                Decimal branchLastYearRevenue = (Decimal)atr.get(revenueField);
                
                if (branchLastYearRevenue <= 0) {
                    continue;
                }
                
                Decimal branchLastYearRevenueShare = (branchLastYearRevenue / subCompanyLastYearRevenue) * 100;
                AccountRevenueWrapper wrapper =
                    new AccountRevenueWrapper(acc, branchLastYearRevenue, branchLastYearRevenueShare);
                wrappedAccounts.add(wrapper);
            }
            
            return wrappedAccounts;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
    
    @AuraEnabled
    public static void planAnnualBranchesRevenue(Id targetSettingsRecordId, String subCompany, String targetType) {
        System.debug('Starting Annual Branch Planning Batch with Target Settings Id: ' + targetSettingsRecordId + ', SubCompany: ' + subCompany + ', TargetType: ' + targetType);
        AnnualBranchPlanning batch = new AnnualBranchPlanning(targetSettingsRecordId, subCompany, targetType);
        Database.executeBatch(batch, 20);
    }
    
    public static Decimal getBranchesLastYearRevenues(String subCompany, String targetType){
        String field = getRevenueFieldName(subCompany, targetType);
        if (field == null) {
            return 0;
        }
        
        List<AggregateResult> agg = Database.query(
            'SELECT SUM(' + field + ') sumVal FROM AccountTargetRevenue__c WHERE Year__c = :lastYear AND Type__c = \'Year\' AND Account__r.Record_Type_Name__c = \'Branch\' AND Account__r.Sub_Company__c = :subCompany'
            );
        
        if (!agg.isEmpty()) {
            Decimal v = (Decimal)agg[0].get('sumVal');
            return v != null ? v : 0;
        }
        
        return 0;
    }
    
    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
        
        public PicklistOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
    
    public class AccountRevenueWrapper {
        @AuraEnabled public Account account { get; set; }
        @AuraEnabled public Decimal lastYearRevenue { get; set; }
        @AuraEnabled public Decimal revenueShare { get; set; }
        public AccountRevenueWrapper(Account account, Decimal lastYearRevenue, Decimal revenueShare) {
            this.account = account;
            this.lastYearRevenue = lastYearRevenue;
            this.revenueShare = revenueShare;
        }
    }
}