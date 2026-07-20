public with sharing class CalculateAnnualRevenue implements Database.Batchable<sObject>{
    
    private static final Integer currentYear = Date.today().year();
    private static final Integer lastYear = Date.today().year() - 1;
    
    private Id targetSettingsId;
    private String accountType;
    private String subCompany;
    private String category;
    private String targetType;
    private String classType;
    
    private Decimal factorMultiplier = 1;
    private Decimal manualIncrease = 0;
    private String revenueField;
    private String targetField;
    private String revenueType;
    // monthlyDistribution expects 12 values (percentages that sum to 100)
    private List<Decimal> monthlyDistribution;
    private Decimal totalLastYearRevenue;
    
    
    
    public CalculateAnnualRevenue(String accountType, String subCompany, String category, String targetType, String classType, String revenueType, Decimal factorMultiplier, Decimal manualIncrease, List<Decimal> monthlyDistribution, Id targetSettingsId){
        this.accountType = accountType;
        this.subCompany = subCompany;
        this.category = category;
        this.targetType = targetType;
        this.classType = classType;
        this.revenueType = revenueType;
        this.factorMultiplier = factorMultiplier;
        this.manualIncrease = manualIncrease;
        this.monthlyDistribution = monthlyDistribution;
        this.targetSettingsId = targetSettingsId;
        
        List<String> fields = getRevenueAndTargetFields(subCompany, targetType, revenueType);
        this.revenueField = fields[0];
        this.targetField = fields[1];
        
        if (this.targetSettingsId == null){
            throw new IllegalArgumentException('Invalid Target Settings Id.');
        }
        
        if (this.revenueField == null || this.targetField == null) {
            throw new IllegalArgumentException('Invalid subCompany or targetType provided.');
        }
        
        if (monthlyDistribution == null || monthlyDistribution.size() != 12) {
            throw new IllegalArgumentException('monthlyDistribution must contain exactly 12 values.');
        }
        
        if (factorMultiplier == null || factorMultiplier <= 0) {
            throw new IllegalArgumentException('factorMultiplier must be greater than 0.');
        }
        
        if (!String.isNotBlank(subCompany) ){
            throw new IllegalArgumentException('subCompany cannot be blank.');
        }
        
        if (!String.isNotBlank(accountType) ){
            throw new IllegalArgumentException('accountType cannot be blank.');
        }
        
        if (!String.isNotBlank(targetType) ){
            throw new IllegalArgumentException('targetType cannot be blank.');
        }
        
        if (!String.isNotBlank(revenueType)) {
            throw new IllegalArgumentException('revenueType (Walkin or Corporate) must be specified.');
        }
        
        Decimal total = 0;
        for (Decimal d : monthlyDistribution) {
            total += d;
        }
        if (total != 1) {
            throw new IllegalArgumentException('monthlyDistribution values must sum to 1 (100%). Current sum: ' + total);
        }

        // Calculate total last year revenue across all matching accounts for contribution-based manual increase distribution
        String aggQuery = 'SELECT SUM(' + this.revenueField + ') total '
            + 'FROM AccountTargetRevenue__c '
            + 'WHERE Type__c = \'Year\' AND Year__c = :lastYear '
            + 'AND ' + this.revenueField + ' > 0 '
            + 'AND Account__c IN (SELECT Id FROM Account WHERE IsDeleted = false AND ExcludeFromTarget__c = false';

        List<String> aggConditions = new List<String>();
        if (String.isNotBlank(accountType)) {
            aggConditions.add('AccountType__c = :accountType');
        }
        if (String.isNotBlank(subCompany)) {
            if (accountType == 'Dr Lead')
                aggConditions.add('List_of_IDH_companies__c INCLUDES (:subCompany)');
            else
                aggConditions.add('Sub_Company__c = :subCompany');
        }
        if (String.isNotBlank(category)) {
            aggConditions.add('Category__c = :category');
        }
        if (String.isNotBlank(classType)) {
            aggConditions.add('Class__c = :classType');
        }

        if (!aggConditions.isEmpty()) {
            aggQuery += ' AND ' + String.join(aggConditions, ' AND ');
        }
        aggQuery += ')';

        System.debug('CalculateAnnualRevenue aggregate query: ' + aggQuery);
        AggregateResult aggResult = Database.query(aggQuery);
        Decimal aggTotal = (Decimal)aggResult.get('total');
        this.totalLastYearRevenue = (aggTotal != null && aggTotal > 0) ? aggTotal : 1;
        System.debug('CalculateAnnualRevenue totalLastYearRevenue: ' + this.totalLastYearRevenue);
    }
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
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
            + 'FROM AccountTargetRevenues__r WHERE Type__c = \'Year\' AND (Year__c = :lastYear OR Year__c = :currentYear)) '
            + 'FROM Account WHERE IsDeleted = false AND ExcludeFromTarget__c = false ';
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
        
        if (String.isNotBlank(classType)) {
            conditions.add('Class__c = :classType');
        }
        
        if (!conditions.isEmpty()) {
            query += ' AND ' + String.join(conditions, ' AND ');
        }
        System.debug('query; ' + query);
        
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext BC, List<SObject> scope) {
        List<Account> accounts = (List<Account>)scope;
        List<AccountTargetRevenue__c> atrsToUpdate = new List<AccountTargetRevenue__c>();
        
        Set<Id> yearAtrIds = new Set<Id>();
        for (Account acc : accounts) {
            for (AccountTargetRevenue__c atr : acc.AccountTargetRevenues__r) {
                yearAtrIds.add(atr.Id);
            }
        }
        
        System.debug('yearAtrIds: ' + yearAtrIds);
        // build subquery to get months records of a yearly AccountTargetRevenue__c
        List<AccountTargetRevenue__c> monthAtrs = [SELECT Id, Month__c, Year__c, Yearly_Account_Revenue__c FROM AccountTargetRevenue__c WHERE Yearly_Account_Revenue__c IN :yearAtrIds AND Month__c != null];
        
        Map<Id, List<AccountTargetRevenue__c>> yearAtrToMonthAtrs = new Map<Id, List<AccountTargetRevenue__c>>();
        for (AccountTargetRevenue__c atr : monthAtrs) {
            if (!yearAtrToMonthAtrs.containsKey(atr.Yearly_Account_Revenue__c)) {
                yearAtrToMonthAtrs.put(atr.Yearly_Account_Revenue__c, new List<AccountTargetRevenue__c>());
            }
            yearAtrToMonthAtrs.get(atr.Yearly_Account_Revenue__c).add(atr);
        }
        
        System.debug('yearAtrToMonthAtrs: ' + yearAtrToMonthAtrs);
        // Process each account
        for (Account acc : accounts) {
            AccountTargetRevenue__c currentYearAtr = null;
            AccountTargetRevenue__c lastYearAtr = null;
            
            // find current and last year child records
            for (AccountTargetRevenue__c atr : acc.AccountTargetRevenues__r) {
                if (atr.Year__c == currentYear) currentYearAtr = atr;
                else if (atr.Year__c == lastYear) lastYearAtr = atr;
            }
            if (currentYearAtr == null || lastYearAtr == null) {
                continue;
            }
            
            Decimal lastYearRevenue = (Decimal)lastYearAtr.get(revenueField);
            if (lastYearRevenue == null || lastYearRevenue == 0) {
                continue;
            }
            System.debug('current Year ATR Id: ' + currentYearAtr.Id + ', last Year ATR Id: ' + lastYearAtr.Id + ', lastYearRevenue: ' + lastYearRevenue);
            
            // Yearly target calculation — either manual (by contribution) or factor, not both
            Decimal currentYearTarget;
            if (this.manualIncrease != null && this.manualIncrease > 0) {
                // Manual mode: distribute total manual increase by contribution, ignore factor
                Decimal accountContribution = lastYearRevenue / this.totalLastYearRevenue;
                currentYearTarget = this.manualIncrease * accountContribution;
                System.debug('Manual mode - accountContribution: ' + accountContribution + ', currentYearTarget: ' + currentYearTarget);
            } else {
                // Factor mode: apply factor multiplier to last year revenue
                currentYearTarget = lastYearRevenue * this.factorMultiplier;
            }
            currentYearAtr.put(targetField, currentYearTarget);
            System.debug('Updating AccountTargetRevenue__c Id: ' + currentYearAtr.Id + ' with target ' + targetField + ' = ' + currentYearTarget);
            atrsToUpdate.add(currentYearAtr);
            
            if (!yearAtrToMonthAtrs.containsKey(currentYearAtr.Id)) {
                continue;
            }
            // Monthly target distribution calculation
            for (AccountTargetRevenue__c monthAtr : yearAtrToMonthAtrs.get(currentYearAtr.Id)) {
                Integer monthIndex = monthAtr.Month__c.intValue() - 1; // Month__c is 1-based
                Decimal monthlyTarget = currentYearTarget * this.monthlyDistribution[monthIndex];
                monthAtr.put(targetField, monthlyTarget);
                System.debug('Updating Monthly AccountTargetRevenue__c Id: ' + monthAtr.Id + ' for month ' + monthAtr.Month__c + ' with target ' + targetField + ' = ' + monthlyTarget);
                atrsToUpdate.add(monthAtr);
            }
        }
        // Partial update
        if (!atrsToUpdate.isEmpty()) {
            System.debug('Updating ' + atrsToUpdate.size() + ' AccountTargetRevenue__c records.');
            Database.SaveResult[] results = Database.update(atrsToUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('Failed to update AccountTargetRevenue__c Id: ' + atrsToUpdate[i].Id + ', Error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public void finish(Database.BatchableContext BC) {
        
    }
    public static List<String> getRevenueAndTargetFields(String subCompany, String targetType, String revenueType) {
        String revenueField;
        String targetField;
        System.debug('subCompany: ' + subCompany + ', targetType: ' + targetType + ', revenueType: ' + revenueType);
        if (targetType == 'Revenue') {
            // general revenue fields for Doctors (no specific sub-company)
            if (String.isBlank(subCompany)) {
                if (revenueType == 'Walkin') {
                    revenueField = 'Walkin_Revenue__c';
                    targetField = 'Walkin_Planned_Target__c';
                } else if (revenueType == 'Corporate') {
                    revenueField = 'Corporate_Revenue__c';
                    targetField = 'Corporate_Planned_Target__c';
                }
            }
            // company-specific + walkin/corporate revenue fields
            else if (subCompany == 'Al Borg') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgCorporateRevenue__c';
                    targetField = 'Al_borg_corporate_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgWalkInRevenue__c';
                    targetField = 'Al_borg_walkin_Planned_Target__c';
                }
            }
            else if (subCompany == 'Borgscan') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgScanCorporateRevenue__c';
                    targetField = 'Al_Borgscan_corporate_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgScanWalkInRevenue__c';
                    targetField = 'Al_Borgscan_walkin_Planned_Target__c';
                }
            }
            else if (subCompany == 'Al Mokhtabar') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlMokhtabarCorporateRevenue__c';
                    targetField = 'Al_Mokhtabar_corporate_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlMokhtabarWalkInRevenue__c';
                    targetField = 'Al_Mokhtabar_walkin_Planned_Target__c';
                }
            }
        }
        if (targetType == 'Tests') {
            if (subCompany == 'Al Borg') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgCorporateTests__c';
                    targetField = 'Al_borg_corporate_Tests_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgWalkInTests__c';
                    targetField = 'Al_borg_walkin_Tests_Planned_Target__c';
                }
            }
            else if (subCompany == 'Borgscan') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgScanCorporateTests__c';
                    targetField = 'Al_Borgscan_corp_Tests_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgScanWalkInTests__c';
                    targetField = 'Al_Borgscan_walkin_Tests_Planned_Target__c';
                }
            }
            else if (subCompany == 'Al Mokhtabar') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlMokhtabarCorporateTests__c';
                    targetField = 'Al_Mokhtabar_corp_Test_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlMokhtabarWalkInTests__c';
                    targetField = 'Al_Mokhtabar_walkin_Tests_Planned_Target__c';
                }
            }
        }
        if (targetType == 'Visits') {
            if (subCompany == 'Al Borg') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgCorporateVisits__c';
                    targetField = 'Al_borg_corporate_Visits_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgWalkInVisits__c';
                    targetField = 'Al_borg_walkin_Visits_Planned_Target__c';
                }
            }
            else if (subCompany == 'Borgscan') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlBorgScanCorporateVisits__c';
                    targetField = 'Al_Borgscan_corp_Visit_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlBorgScanWalkInVisits__c';
                    targetField = 'Al_Borgscan_walkin_Visits_Planned_Target__c';
                }
            }
            else if (subCompany == 'Al Mokhtabar') {
                if (revenueType == 'Corporate') {
                    revenueField = 'AlMokhtabarCorporateVisits__c';
                    targetField = 'Mokhtabar_corp_Visits_Planned_Target__c';
                } else if (revenueType == 'Walkin') {
                    revenueField = 'AlMokhtabarWalkInVisits__c';
                    targetField = 'Mokhtabar_walkin_Visit_Planned_Target__c';
                }
            }
        }
        return new List<String>{revenueField, targetField};
    }
}