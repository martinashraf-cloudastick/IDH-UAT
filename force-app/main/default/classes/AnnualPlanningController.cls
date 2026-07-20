public with sharing class AnnualPlanningController {
    
    public static final Integer lastYear = Date.today().year() - 1;
    
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getAccountTypeOptions() {
        List<PicklistOption> options = new List<PicklistOption>();
        Schema.DescribeFieldResult fieldResult = Account.AccountType__c.getDescribe();
        List<Schema.PicklistEntry> picklistEntries = fieldResult.getPicklistValues();
        
        for (Schema.PicklistEntry entry : picklistEntries) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        return options;
    }
    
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
    public static List<PicklistOption> getCategoryOptions() {
        List<PicklistOption> options = new List<PicklistOption>();
        Schema.DescribeFieldResult fieldResult = Account.Category__c.getDescribe();
        List<Schema.PicklistEntry> picklistEntries = fieldResult.getPicklistValues();
        
        for (Schema.PicklistEntry entry : picklistEntries) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        return options;
    }
    
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getClassOptions() {
        List<PicklistOption> options = new List<PicklistOption>();
        Schema.DescribeFieldResult fieldResult = Account.Class__c.getDescribe();
        List<Schema.PicklistEntry> picklistEntries = fieldResult.getPicklistValues();
        
        for (Schema.PicklistEntry entry : picklistEntries) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getLabel(), entry.getValue()));
            }
        }
        return options;
    }
    
    @AuraEnabled(cacheable=true)
    public static String getRevenueField(String subCompany, String targetType, String revenueType) {
        List<String> fields = CalculateAnnualRevenue.getRevenueAndTargetFields(subCompany, targetType, revenueType);
        if (fields == null || fields.isEmpty()) return null;
        return fields[0];
    }
    
    @AuraEnabled
    public static List<AccountRevenueWrapper> getFilteredAccounts(String accountType, String subCompany, String category, String targetType, String revenueType, String classType) {
        
        String revenueField = getRevenueField(subCompany, targetType, revenueType);
        if (revenueField == null) {
            throw new AuraHandledException('Invalid combination of Sub Company and Target Type and Revenue Type.');
        }
        
        // First, get AccountTargetRevenue__c records for last year with revenue > 0
        String atrsQuery = 'SELECT Id, Account__c, AlBorg_Revenue__c FROM AccountTargetRevenue__c WHERE Year__c = :lastYear AND ' + revenueField +' > 0 LIMIT 200';
        List<AccountTargetRevenue__c> atrs = Database.query(atrsQuery);
        
        Set<Id> accountIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : atrs) {
            accountIds.add(atr.Account__c);
        }
        
        String query = 'SELECT Id, Name, AccountType__c, Sub_Company__c, Category__c, (SELECT Id, Year__c, '
            + 'Walkin_Revenue__c, Corporate_Revenue__c, '
            + 'AlBorg_Revenue__c, AlBorgCorporateRevenue__c, AlBorgWalkInRevenue__c, '
            + 'AlBorgNumberofTests__c, AlBorgCorporateTests__c, AlBorgWalkInTests__c, '
            + 'AlBorgNumberofVisits__c, AlBorgCorporateVisits__c, AlBorgWalkInVisits__c, '
            + 'AlBorgscan_Revenue__c, AlBorgScanCorporateRevenue__c, AlBorgScanWalkInRevenue__c, '
            + 'AlBorgscanNumberofTests__c, AlBorgScanCorporateTests__c, AlBorgScanWalkInTests__c, '
            + 'AlBorgscanNumberofVisits__c, AlBorgScanCorporateVisits__c, AlBorgScanWalkInVisits__c, '
            + 'AlMokhtabar_Revenue__c, AlMokhtabarCorporateRevenue__c, AlMokhtabarWalkInRevenue__c, '
            + 'AlMokhtabarNumberofTests__c, AlMokhtabarCorporateTests__c, AlMokhtabarWalkInTests__c, '
            + 'AlMokhtabarNumberofvisits__c, AlMokhtabarCorporateVisits__c, AlMokhtabarWalkInVisits__c '
            + 'FROM AccountTargetRevenues__r WHERE Type__c = \'Year\' AND Year__c = :lastYear LIMIT 1) '
            + 'FROM Account WHERE Id IN :accountIds';
        List<String> conditions = new List<String>();
        
        if (String.isNotBlank(accountType)) {
            conditions.add('AccountType__c = :accountType');
        }
        if (String.isNotBlank(subCompany)) {
            if (accountType == 'Dr Lead')
                conditions.add('List_of_IDH_companies__c INCLUDES (:subCompany)');
            else
                conditions.add('Sub_Company__c = :subCompany');
        }
        if (String.isNotBlank(category)) {
            conditions.add('Category__c = :category');
        }
        
        if (String.isNotBlank(classType) && accountType == 'Dr Lead') {
            conditions.add('Class__c = :classType');
        }
        
        if (!conditions.isEmpty()) {
            query += ' AND ' + String.join(conditions, ' AND ');
        }
        
        System.debug('conditions: ' + conditions);
        System.debug('getFilteredAccounts query: ' + query);
        List<Account> accounts = Database.query(query);
        System.debug('Filtered Accounts Size: ' + accounts.size());
        System.debug('Filtered Accounts: ' + accounts);
        
        List<AccountRevenueWrapper> accountRevenueWrappers = new List<AccountRevenueWrapper>();
        for (Account acc : accounts) {
            if (acc.AccountTargetRevenues__r.isEmpty()) {
                continue;
            }
            System.debug('Account Name: ' + acc.Name + ' - Revenue Field: ' + revenueField);
            Decimal revenueValue = (Decimal)acc.AccountTargetRevenues__r[0].get(revenueField);
            System.debug('Account Name: ' + acc.Name + ' - Revenue Value: ' + revenueValue);
            if (revenueValue == null || revenueValue == 0) {
                continue;
            }
            accountRevenueWrappers.add(new AccountRevenueWrapper(acc, revenueValue));
        }
        return accountRevenueWrappers;
    }
    
    @AuraEnabled
    public static Decimal getDefaultFactorIncrease(String subCompany, String accountType, String targetType, String revenueType, Id targetSettingsId) {
        try {
            System.debug('Fetching default factor increase for SubCompany: ' + subCompany + ', AccountType: ' + accountType + ', TargetType: ' + targetType + ', RevenueType: ' + revenueType + ', TargetSettingsId: ' + targetSettingsId);
            String percentageField = getPercentageField(subCompany, accountType, targetType, revenueType);
            System.debug('Percentage Field: ' + percentageField);
            String settingsQuery = 'SELECT Id, Name, ' + percentageField + ' FROM TargetSetting__c WHERE Id = :targetSettingsId LIMIT 1';
            TargetSetting__c targetSettings = Database.query(settingsQuery);
            System.debug('Target Settings: ' + targetSettings);
            Decimal defaultPercentage = (Decimal)targetSettings.get(percentageField);
            return defaultPercentage;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
    
    @AuraEnabled
    public static void executePlan(String accountType, String subCompany, String category, String targetType, String classType, String revenueType, Decimal factorMultiplier, Decimal manualIncrease, List<Decimal> monthlyDistribution, Id targetSettingsId) {
        try {
            CalculateAnnualRevenue batch = new CalculateAnnualRevenue(accountType, subCompany, category, targetType, classType, revenueType, factorMultiplier, manualIncrease, monthlyDistribution, targetSettingsId);
            if (!Test.isRunningTest()) {
                // Salesforce tests allow only one executeBatch call per test method
                Database.executeBatch(batch, 20);
            }
            System.debug('Factor Multiplier: ' + factorMultiplier);
            
            // Create or Update Target Detail record
            Target_Details__c targetDetail;
            List<Target_Details__c> existingDetails = [SELECT Id FROM Target_Details__c WHERE TargetSettings__c = :targetSettingsId AND SubCompany__c = :subCompany AND Category__c = :category AND AccountType__c = :accountType AND TargetType__c = :targetType AND Class__c = :classType AND RevenueType__c = :revenueType LIMIT 1];
            System.debug( 'Existing Target Details: ' + existingDetails);
            // If exists, update; else create new
            if (!existingDetails.isEmpty()) {
                targetDetail = existingDetails[0];
            } else {
                targetDetail = new Target_Details__c();
                targetDetail.TargetSettings__c = targetSettingsId;
                targetDetail.SubCompany__c = subCompany;
                targetDetail.Category__c = category;
                targetDetail.AccountType__c = accountType;
                targetDetail.TargetType__c = targetType;
                targetDetail.RevenueType__c = revenueType;
                targetDetail.Class__c = classType;
                
                List<String> nameParts = new List<String>();
                if (String.isNotBlank(subCompany)) nameParts.add(subCompany);
                if (String.isNotBlank(accountType)) nameParts.add(accountType);
                if (String.isNotBlank(targetType)) nameParts.add(targetType);
                if (String.isNotBlank(revenueType)) nameParts.add(revenueType);
                if (String.isNotBlank(classType)) nameParts.add(classType);
                nameParts.add(String.valueOf(Date.today().year()));
                List<String> filteredParts = new List<String>();
                for (String p : nameParts) {
                    if (String.isNotBlank(p)) filteredParts.add(p);
                }
                targetDetail.name = String.join(filteredParts, ' - ');
            }
            
            statsWrapper stats = getStats(accountType, subCompany, category, targetType, classType, revenueType, factorMultiplier * 100, manualIncrease, targetSettingsId);
            System.debug('Stats: ' + stats);
            targetDetail.Number_of_Accounts__c = stats.numberOfAccounts;
            targetDetail.Total_Last_Year_Revenue__c = stats.totalLastYearRevenue;
            targetDetail.Growth__c = stats.growth;
            targetDetail.Total_IDH_Target__c = stats.totalIDHTarget;
            targetDetail.Average_Last_Year_Revenue__c = stats.avgLastYearRevenue;
            targetDetail.Average_Target__c = stats.avgTarget;
            targetDetail.Total_Target__c = stats.totalTarget;
            
            if (!existingDetails.isEmpty()) {
                update targetDetail;
            } else {
                insert targetDetail;
            }
            
        } catch (Exception e) {
            System.debug('error: ' + e.getMessage());
            throw new AuraHandledException('Error executing plan: ' + e.getMessage());
        }
    }
    
    @AuraEnabled(cacheable=true)
    public static Boolean getIsActiveTargetSetting(Id targetSettingsId) {
        try {
            TargetSetting__c targetSettings = [SELECT Id, Active__c FROM TargetSetting__c WHERE Id = :targetSettingsId ORDER BY CreatedDate DESC LIMIT 1];
            return targetSettings.Active__c;
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching Target Setting: ' + e.getMessage());
        }
    }
    
    // update TargetSetting__c percentages
    @AuraEnabled
    public static void updatePercentages(String subCompany, String accountType, String targetType, String revenueType, Decimal factorMultiplier, Id targetSettingsId) {
        try {
            String percentageField = getPercentageField(subCompany, accountType, targetType, revenueType);
            System.debug('percentageField: ' + percentageField);
            if (percentageField == null) {
                throw new AuraHandledException('Invalid combination of Sub Company and Account Type.');
            }
            TargetSetting__c targetSettings = [SELECT Id FROM TargetSetting__c WHERE Id = :targetSettingsId ORDER BY CreatedDate DESC LIMIT 1];
            targetSettings.put(percentageField, factorMultiplier * 100);
            update targetSettings;
        } catch (Exception e) {
            throw new AuraHandledException('Error updating percentages: ' + e.getMessage());
        }
    }
    
    public static String getPercentageField(String subCompany, String accountType, String targetType, String revenueType) {
        Map<String, Map<String, Map<String, Map<String, String>>>> revenueFieldMap = new Map<String, Map<String, Map<String, Map<String, String>>>>{
            'Al Borg' => new Map<String, Map<String, Map<String, String>>>{
                'Partner Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Partners_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Partners_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Partners_corporate_Tests__c', 'Walkin' => 'Al_Borg_Partners_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Partners_corporate_Visits__c', 'Walkin' => 'Al_Borg_Partners_walkin_Visits__c' }
                },
                'Hospital lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Hospitals_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Hospitals_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Hospitals_corporate_Tests__c', 'Walkin' => 'Al_Borg_Hospitals_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Hospitals_corporate_Visits__c', 'Walkin' => 'Al_Borg_Hospitals_walkin_Visits__c' }
                },
                'Corporate Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Corporates_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Corporates_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Corporates_corporate_Tests__c', 'Walkin' => 'Al_Borg_Corporates_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Corporates_corporate_Visits__c', 'Walkin' => 'Al_Borg_Corporates_walkin_Visits__c' }
                },
                'Lab Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Labs_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Labs_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Labs_corporate_Tests__c', 'Walkin' => 'Al_Borg_Labs_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Labs_corporate_Visits__c', 'Walkin' => 'Al_Borg_Labs_walkin_Visits__c' }
                },
                'Walk-In' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Walkins_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Walkins_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Walkins_corporate_Tests__c', 'Walkin' => 'Al_Borg_Walkins_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Walkins_corporate_Visits__c', 'Walkin' => 'Al_Borg_Walkins_walkin_Visits__c' }
                },
                'Clinic Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Clinics_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Clinics_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Clinics_corporate_Tests__c', 'Walkin' => 'Al_Borg_Clinics_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Clinics_corporate_Visits__c', 'Walkin' => 'Al_Borg_Clinics_walkin_Visits__c' }
                },
                'Dr Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Doctors_corporate_Revenue__c', 'Walkin' => 'Al_Borg_Doctors_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Doctors_corporate_Tests__c', 'Walkin' => 'Al_Borg_Doctors_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Borg_Doctors_corporate_Visits__c', 'Walkin' => 'Al_Borg_Doctors_walkin_Visits__c' }
                }
            },
            'Al Mokhtabar' => new Map<String, Map<String, Map<String, String>>>{
                'Partner Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Partners_corporate_Rev__c', 'Walkin' => 'Al_Mokhtabar_Partners_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Partners_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Partners_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Partners_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Partners_walkin_Visits__c' }
                },
                'Hospital lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Hospitals_corporate_Rev__c', 'Walkin' => 'Al_Mokhtabar_Hospitals_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Hospitals_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Hospitals_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Hospitl_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Hospitals_walkin_Visits__c' }
                },
                'Corporate Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Corps_corporate_Rev__c', 'Walkin' => 'Al_Mokhtabar_Corporates_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Corps_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Corporates_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Corps_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Corporates_walkin_Visits__c' }
                },
                'Lab Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Labs_corporate_Revenue__c', 'Walkin' => 'Al_Mokhtabar_Labs_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Labs_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Labs_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Labs_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Labs_walkin_Visits__c' }
                },
                'Walk-In' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Walkins_corporate_Revenue__c', 'Walkin' => 'Al_Mokhtabar_Walkins_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Walkins_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Walkins_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Walkins_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Walkins_walkin_Visits__c' }
                },
                'Clinic Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Clinics_corporate_Revenue__c', 'Walkin' => 'Al_Mokhtabar_Clinics_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Clinics_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Clinics_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Clinics_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Clinics_walkin_Visits__c' }
                },
                'Dr Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Doctors_corporate_Revenue__c', 'Walkin' => 'Al_Mokhtabar_Doctors_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Doctors_corporate_Tests__c', 'Walkin' => 'Al_Mokhtabar_Doctors_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Al_Mokhtabar_Doctors_corporate_Visits__c', 'Walkin' => 'Al_Mokhtabar_Doctors_walkin_Visits__c' }
                }
            },
            'Borgscan' => new Map<String, Map<String, Map<String, String>>>{
                'Partner Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Partners_corporate_Revenue__c', 'Walkin' => 'Borgscan_Partners_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Partners_corporate_Tests__c', 'Walkin' => 'Borgscan_Partners_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Partners_corporate_Visits__c', 'Walkin' => 'Borgscan_Partners_walkin_Visits__c' }
                },
                'Hospital lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Hospitals_corporate_Revenue__c', 'Walkin' => 'Borgscan_Hospitals_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Hospitals_corporate_Tests__c', 'Walkin' => 'Borgscan_Hospitals_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Hospitals_corporate_Visits__c', 'Walkin' => 'Borgscan_Hospitals_walkin_Visits__c' }
                },
                'Corporate Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Corporates_corporate_Revenue__c', 'Walkin' => 'Borgscan_Corporates_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Corporates_corporate_Tests__c', 'Walkin' => 'Borgscan_Corporates_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Corporates_corporate_Visits__c', 'Walkin' => 'Borgscan_Corporates_walkin_Visits__c' }
                },
                'Lab Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Labs_corporate_Revenue__c', 'Walkin' => 'Borgscan_Labs_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Labs_corporate_Tests__c', 'Walkin' => 'Borgscan_Labs_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Labs_corporate_Visits__c', 'Walkin' => 'Borgscan_Labs_walkin_Visits__c' }
                },
                'Walk-In' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Walkins_corporate_Revenue__c', 'Walkin' => 'Borgscan_Walkins_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Walkins_corporate_Tests__c', 'Walkin' => 'Borgscan_Walkins_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Walkins_corporate_Visits__c', 'Walkin' => 'Borgscan_Walkins_walkin_Visits__c' }
                },
                'Clinic Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Clinics_corporate_Revenue__c', 'Walkin' => 'Borgscan_Clinics_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Clinics_corporate_Tests__c', 'Walkin' => 'Borgscan_Clinics_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Clinics_corporate_Visits__c', 'Walkin' => 'Borgscan_Clinics_walkin_Visits__c' }
                },
                'Dr Lead' => new Map<String, Map<String, String>>{
                    'Revenue' => new Map<String, String>{ 'Corporate' => 'Borgscan_Doctors_corporate_Revenue__c', 'Walkin' => 'Borgscan_Doctors_walkin_Revenue__c' },
                    'Tests' => new Map<String, String>{ 'Corporate' => 'Borgscan_Doctors_corporate_Tests__c', 'Walkin' => 'Borgscan_Doctors_walkin_Tests__c' },
                    'Visits' => new Map<String, String>{ 'Corporate' => 'Borgscan_Doctors_corporate_Visits__c', 'Walkin' => 'Borgscan_Doctors_walkin_Visits__c' }
                }
            }
        };
        
        if (revenueFieldMap.containsKey(subCompany)) {
            Map<String, Map<String, Map<String, String>>> acctMap = revenueFieldMap.get(subCompany);
            if (acctMap.containsKey(accountType)) {
                Map<String, Map<String, String>> targetMap = acctMap.get(accountType);
                if (targetMap.containsKey(targetType)) {
                    Map<String, String> typeMap = targetMap.get(targetType);
                    if (typeMap.containsKey(revenueType)) {
                        return typeMap.get(revenueType);
                    }
                }
            }
        }
        System.debug('No matching percentage field found for SubCompany: ' + subCompany + ', AccountType: ' + accountType + ', TargetType: ' + targetType + ', RevenueType: ' + revenueType);
        return null;
    }
    
    @AuraEnabled
    public static statsWrapper getStats(String accountType, String subCompany, String category, String targetType, String classType, String revenueType, Decimal factorIncrease, Decimal manualIncrease, Id targetSettingsId) {
        
        if (factorIncrease == null) {
            factorIncrease = 0;
        }
        
        String defaultWhereClause = '';
        if (String.isNotBlank(accountType)) {
            defaultWhereClause += ' AND AccountType__c = :accountType';
        }
        if (String.isNotBlank(subCompany)) {
            if (accountType == 'Dr Lead')
                defaultWhereClause += ' AND List_of_IDH_companies__c INCLUDES (:subCompany)';
            else
                defaultWhereClause += ' AND Sub_Company__c = :subCompany';
        }
        if (String.isNotBlank(category)) {
            defaultWhereClause += ' AND Category__c = :category';
        }
        
        if (String.isNotBlank(classType)) {
            defaultWhereClause += ' AND Class__c = :classType';
        }
        
        System.debug('defaultWhereClause: ' + defaultWhereClause);
        // Num of accounts
        String numberOfAccountsQuery = 'SELECT COUNT(Id) total FROM Account WHERE ExcludeFromTarget__c = false AND Id IN (SELECT Account__c FROM AccountTargetRevenue__c WHERE Year__c = : lastYear AND ' + getRevenueField(subCompany, targetType, revenueType) + ' > 0)' + defaultWhereClause;
        AggregateResult numberOfAccountsResults = Database.query(numberOfAccountsQuery);
        Integer numberOfAccounts = (Integer)numberOfAccountsResults.get('total');
        if (numberOfAccounts == 0 || numberOfAccounts == null) {
            System.debug('No accounts found for the selected criteria.');
            throw new AuraHandledException('No accounts found for the selected criteria.');
        }
        
        // Last Year revenue
        AggregateResult totalLastYearRevenueResult = Database.query('SELECT SUM(' + getRevenueField(subCompany, targetType, revenueType) + ') total FROM AccountTargetRevenue__c WHERE Type__c = \'Year\' AND Year__c = : lastYear AND ' + getRevenueField(subCompany, targetType, revenueType) + ' > 0 AND Account__c IN (SELECT Id FROM Account WHERE isDeleted = false AND ExcludeFromTarget__c = false' + defaultWhereClause + ')');
        Decimal totalLastYearRevenue = (Decimal)totalLastYearRevenueResult.get('total');
        if (totalLastYearRevenue == null || totalLastYearRevenue == 0) {
            totalLastYearRevenue = 1;
        }
        Decimal totalCurrentYearTarget;
        if (manualIncrease != null && manualIncrease > 0) {
            totalCurrentYearTarget = manualIncrease;
        } else {
            totalCurrentYearTarget = totalLastYearRevenue * (factorIncrease / 100);
        }
        // Average last Year Revenue
        Decimal avgLastYearRevenue = totalLastYearRevenue / numberOfAccounts;
        Decimal avgTarget = totalCurrentYearTarget / numberOfAccounts;
        
        // Total IDH Target
        TargetSetting__c targetSettings = [SELECT TotalIDHTarget__c FROM TargetSetting__c WHERE Id = :targetSettingsId LIMIT 1];
        Decimal yearChange = totalCurrentYearTarget - totalLastYearRevenue;
        Decimal totalIDHTarget = (targetSettings.TotalIDHTarget__c == null ? 0 : targetSettings.TotalIDHTarget__c) + yearChange;
        
        // growth (inclusive percentage: e.g., lastYear 100 -> current 200 yields 200%)
        Decimal growth = (totalCurrentYearTarget / totalLastYearRevenue) * 100;
        
        statsWrapper stats = new statsWrapper();
        stats.numberOfAccounts = numberOfAccounts;
        stats.growth = growth;
        stats.totalIDHTarget = totalIDHTarget;
        stats.totalLastYearRevenue = totalLastYearRevenue;
        stats.avgLastYearRevenue = avgLastYearRevenue;
        stats.avgTarget = avgTarget;
        stats.totalTarget = totalCurrentYearTarget;
        
        System.debug('Stats: ' + stats);
        return stats;
    }
    
    public class statsWrapper {
        @AuraEnabled public Decimal totalLastYearRevenue;
        @AuraEnabled public Decimal growth;
        @AuraEnabled public Decimal totalIDHTarget;
        @AuraEnabled public Decimal avgLastYearRevenue;
        @AuraEnabled public Decimal avgTarget;
        @AuraEnabled public Decimal totalTarget;
        @AuraEnabled public Integer numberOfAccounts;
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
        @AuraEnabled public Decimal revenueValue { get; set; }
        
        public AccountRevenueWrapper(Account account, Decimal revenueValue) {
            this.account = account;
            this.revenueValue = revenueValue;
        }
    }
    
    @InvocableMethod(label='Confirm Planned Targets' description='Confirms the planned targets for accounts based on the specified Target Setting Ids.')
    public static void confirmPlannedTargets(List<ConfirmTargetsRequest> requests) {
        for (ConfirmTargetsRequest req : requests) {
            if (req.targetSettingId == null || String.isBlank(req.recordTypeName)) {
                throw new AuraHandledException('Target Setting ID and Record Type Name are required.');
            }
            if (!Test.isRunningTest()) {
                ConfirmAccountPlannedTargetsBatch batch = new ConfirmAccountPlannedTargetsBatch(req.targetSettingId, req.recordTypeName);
                Database.executeBatch(batch, 50);
            }
        }
    }
    
    public class ConfirmTargetsRequest {
        @InvocableVariable(label='Target Setting ID' description='The ID of the Target Setting record' required=true)
        public Id targetSettingId;
        
        @InvocableVariable(label='Record Type Name' description='The name of the record type' required=true)
        public String recordTypeName;
    }
    
}