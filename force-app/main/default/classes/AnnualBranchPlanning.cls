public class AnnualBranchPlanning implements Database.Batchable<sObject>{
    
    private static final Integer currentYear = Date.today().year();
    private static final Integer lastYear = Date.today().year() - 1;
    
    private Decimal totalLastYearRevenue = 0.0;
    private Decimal totalCurrentYearTarget = 0.0;
    private String revenueFieldName;
    private String targetFieldName;
    
    private TargetSetting__c targetSettings;
    private String subCompany;
    private String targetType;
    
    public AnnualBranchPlanning(Id targetSettingsRecordId, String subCompany, String targetType) {
        this.subCompany = subCompany;
        this.targetType = targetType;
        
        if (String.isBlank(this.subCompany)) {
            throw new AuraHandledException('Sub Company parameter is required for Annual Branch Planning Batch.');
        }
        
        if (String.isBlank(this.targetType)) {
            throw new AuraHandledException('Target Type parameter is required for Annual Branch Planning Batch.');
        }
        this.revenueFieldName = BranchPlanningController.getRevenueFieldName(this.subCompany, this.targetType);
        this.targetFieldName = getTargetFieldName(this.subCompany, this.targetType);
        
        if (String.isBlank(this.revenueFieldName)) {
            throw new AuraHandledException('Invalid combination of Sub Company and Target Type.');
        }
        
        if (String.isBlank(this.targetFieldName)) {
            throw new AuraHandledException('Invalid combination of Sub Company and Target Type.');
        }
        
        // Get the total subCompany revenue for the selected target type
        this.totalLastYearRevenue = BranchPlanningController.getBranchesLastYearRevenues(subCompany, targetType);
        
        String totalTargetFieldName = getTotalTargetFieldName(this.subCompany, this.targetType);
        
        if (String.isBlank(totalTargetFieldName)) {
            throw new AuraHandledException('Invalid combination of Sub Company and Target Type for total target.');
        }
        
        // targetSettings = [SELECT Id, TotalBorgTarget__c, TotalMokhtabarTarget__c, TotalBorgscanTarget__c FROM TargetSetting__c WHERE Id = :targetSettingsRecordId LIMIT 1];
        String targetSettingsQuery = 'SELECT Id, ' + totalTargetFieldName + ' FROM TargetSetting__c WHERE Id = :targetSettingsRecordId LIMIT 1';
        targetSettings = Database.query(targetSettingsQuery);
        if (targetSettings == null) {
            throw new AuraHandledException('Target Settings record not found.');
        }
        
        totalCurrentYearTarget = (Decimal)targetSettings.get(totalTargetFieldName);
    }
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        // Build dynamic field list for the query
        String query = 'SELECT Id, Sub_Company__c, Name, (SELECT Id, Year__c, ' + revenueFieldName + ', Walkin_Revenue__c, Corporate_Revenue__c FROM AccountTargetRevenues__r WHERE Type__c = \'Year\' AND (Year__c = :lastYear OR Year__c = :currentYear)) FROM Account where Record_Type_Name__c = \'Branch\' AND Sub_Company__c = :subCompany';
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext BC, List<SObject> scope) {
        List<Account> branches = (List<Account>)scope;
        List<AccountTargetRevenue__c> atrsToUpdate = new List<AccountTargetRevenue__c>();
        
        Set<Id> yearAtrIds = new Set<Id>();
        for (Account branch : branches) {
            for (AccountTargetRevenue__c atr : branch.AccountTargetRevenues__r) {
                yearAtrIds.add(atr.Id);
            }
        }
        
        System.debug('yearAtrIds: ' + yearAtrIds);
        // build subquery to get months records of a yearly AccountTargetRevenue__c
        String monthAtrsQuery = 'SELECT Id, Month__c, Year__c, ' + revenueFieldName + ', Walkin_Revenue__c, Corporate_Revenue__c, Yearly_Account_Revenue__c FROM AccountTargetRevenue__c WHERE Yearly_Account_Revenue__c IN :yearAtrIds AND Month__c != null';
        List<AccountTargetRevenue__c> monthAtrs = Database.query(monthAtrsQuery);
        
        Map<Id, List<AccountTargetRevenue__c>> yearAtrToMonthAtrs = new Map<Id, List<AccountTargetRevenue__c>>();
        for (AccountTargetRevenue__c atr : monthAtrs) {
            if (!yearAtrToMonthAtrs.containsKey(atr.Yearly_Account_Revenue__c)) {
                yearAtrToMonthAtrs.put(atr.Yearly_Account_Revenue__c, new List<AccountTargetRevenue__c>());
            }
            yearAtrToMonthAtrs.get(atr.Yearly_Account_Revenue__c).add(atr);
        }
        
        System.debug('yearAtrToMonthAtrs: ' + yearAtrToMonthAtrs);
        
        for (Account branch : branches) {
            AccountTargetRevenue__c lastYearAtr;
            AccountTargetRevenue__c currentYearAtr;
            for (AccountTargetRevenue__c atr : branch.AccountTargetRevenues__r) {
                if (atr.Year__c == lastYear) {
                    lastYearAtr = atr;
                } else if (atr.Year__c == currentYear) {
                    currentYearAtr = atr;
                }
            }
            
            if (lastYearAtr == null || currentYearAtr == null ) {
                continue;
            }
            Decimal branchLastYearRevenue = (Decimal)lastYearAtr.get(revenueFieldName);
            
            if (totalLastYearRevenue == null || totalLastYearRevenue == 0 || branchLastYearRevenue == null || branchLastYearRevenue == 0 || totalCurrentYearTarget == null || totalCurrentYearTarget == 0) {
                continue;
            }
            
            Decimal branchLastYearRevenueShare = (branchLastYearRevenue / totalLastYearRevenue) * 100;
            if (targetType == 'Revenue')
                currentYearAtr.Last_Year_Revenue_Share_Percentage__c = branchLastYearRevenueShare;
            
            // Branch next year target = branch revenue contribution of last year * sub company current year target
            Decimal branchCurrentYearTarget = (branchLastYearRevenue / totalLastYearRevenue) * totalCurrentYearTarget;
            currentYearAtr.put(targetFieldName, branchCurrentYearTarget);
            
            // Calculate Walkin and corporate target shares
            applyWalkinCorporateSplit(
                currentYearAtr,
            branchCurrentYearTarget,
            branchLastYearRevenue,
            lastYearAtr.Walkin_Revenue__c,
            lastYearAtr.Corporate_Revenue__c,
            targetType
                );
            
            atrsToUpdate.add(currentYearAtr);
            
            // Update monthly targets based on the last year monthly revenues
            if (!yearAtrToMonthAtrs.containsKey(lastYearAtr.Id) || !yearAtrToMonthAtrs.containsKey(currentYearAtr.Id)) {
                continue;
            }
            List<AccountTargetRevenue__c> lastYearMonthAtrs = yearAtrToMonthAtrs.get(lastYearAtr.Id);
            List <AccountTargetRevenue__c> currentYearMonthAtrs = yearAtrToMonthAtrs.get(currentYearAtr.Id);
            
            if (lastYearMonthAtrs.isEmpty() || currentYearMonthAtrs.isEmpty()) {
                continue;
            }
            
            // Distribute targets to monthly records
            List<AccountTargetRevenue__c> updatedMonthlyRecords = distributeMonthlyTargets(
                lastYearMonthAtrs,
            currentYearMonthAtrs,
            branchCurrentYearTarget,
            branchLastYearRevenue,
            revenueFieldName,
            targetFieldName,
            targetType
                );
            atrsToUpdate.addAll(updatedMonthlyRecords);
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
        System.debug('Annual Branch Planning Batch Job Completed.');
    }
    
    public static List<AccountTargetRevenue__c> distributeMonthlyTargets(
        List<AccountTargetRevenue__c> lastYearMonthAtrs,
    List<AccountTargetRevenue__c> currentYearMonthAtrs,
    Decimal yearlyTarget,
    Decimal lastYearTotalRevenue,
    String revenueFieldName,
    String targetFieldName,
    String targetType
    ) {
        List<AccountTargetRevenue__c> updatedRecords = new List<AccountTargetRevenue__c>();
        
        if (lastYearMonthAtrs == null || lastYearMonthAtrs.isEmpty() ||
            currentYearMonthAtrs == null || currentYearMonthAtrs.isEmpty() ||
            yearlyTarget == null || yearlyTarget <= 0 ||
        lastYearTotalRevenue == null || lastYearTotalRevenue <= 0) {
            return updatedRecords;
        }
        
        // Build a map of month -> current year ATR for quick lookup
        Map<Decimal, AccountTargetRevenue__c> monthToCurrentYearAtr = new Map<Decimal, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c atr : currentYearMonthAtrs) {
            if (atr.Month__c != null) {
                monthToCurrentYearAtr.put(atr.Month__c, atr);
            }
        }
        
        // Process each last year month and find corresponding current year month
        for (AccountTargetRevenue__c lastYearMonthAtr : lastYearMonthAtrs) {
            if (lastYearMonthAtr.Month__c == null) {
                continue;
            }
            
            AccountTargetRevenue__c currentMonthAtr = monthToCurrentYearAtr.get(lastYearMonthAtr.Month__c);
            if (currentMonthAtr == null) {
                continue;
            }
            
            // Get last year month revenue
            Decimal lastYearMonthRevenue = (Decimal)lastYearMonthAtr.get(revenueFieldName);
            if (lastYearMonthRevenue == null || lastYearMonthRevenue <= 0) {
                continue;
            }
            
            // Calculate month target based on last year month revenue share
            Decimal monthRevenueShare = lastYearMonthRevenue / lastYearTotalRevenue;
            Decimal monthTarget = yearlyTarget * monthRevenueShare;
            currentMonthAtr.put(targetFieldName, monthTarget);
            
            // Calculate Walkin and Corporate monthly targets (only for Revenue type)
            if (targetType == 'Revenue') {
                if (lastYearMonthAtr.Walkin_Revenue__c != null && lastYearMonthAtr.Walkin_Revenue__c > 0) {
                    Decimal walkinRevenueShare = lastYearMonthAtr.Walkin_Revenue__c / lastYearMonthRevenue;
                    currentMonthAtr.Walkin_Planned_Target__c = monthTarget * walkinRevenueShare;
                }
                if (lastYearMonthAtr.Corporate_Revenue__c != null && lastYearMonthAtr.Corporate_Revenue__c > 0) {
                    Decimal corporateRevenueShare = lastYearMonthAtr.Corporate_Revenue__c / lastYearMonthRevenue;
                    currentMonthAtr.Corporate_Planned_Target__c = monthTarget * corporateRevenueShare;
                }
            }
            
            updatedRecords.add(currentMonthAtr);
        }
        
        return updatedRecords;
    }
    
    public static void applyWalkinCorporateSplit(
        AccountTargetRevenue__c record,
    Decimal target,
    Decimal lastYearTotalRevenue,
    Decimal lastYearWalkinRevenue,
    Decimal lastYearCorporateRevenue,
    String targetType
    ) {
        if (record == null || targetType != 'Revenue' ||
            target == null || target <= 0 ||
        lastYearTotalRevenue == null || lastYearTotalRevenue <= 0) {
            return;
        }
        
        if (lastYearWalkinRevenue != null && lastYearWalkinRevenue > 0) {
            Decimal walkinRevenueShare = lastYearWalkinRevenue / lastYearTotalRevenue;
            record.Walkin_Planned_Target__c = target * walkinRevenueShare;
        }
        
        if (lastYearCorporateRevenue != null && lastYearCorporateRevenue > 0) {
            Decimal corporateRevenueShare = lastYearCorporateRevenue / lastYearTotalRevenue;
            record.Corporate_Planned_Target__c = target * corporateRevenueShare;
        }
    }
    
    public static String getTargetFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue'){
                return 'Al_borg_Planned_Target__c';
            } else if (targetType == 'Visits'){
                return 'AlBorg_Visits_Planned_Target__c';
            } else if (targetType == 'Tests'){
                return 'AlBorg_Tests_Planned_Target__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue'){
                return 'Al_Borgscan_Planned_Target__c';
            } else if (targetType == 'Visits'){
                return 'AlBorgscan_Visits_Planned_Target__c';
            } else if (targetType == 'Tests'){
                return 'AlBorgscan_Tests_Planned_Target__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue'){
                return 'Al_Mokhtabar_Planned_Target__c';
            } else if (targetType == 'Visits'){
                return 'AlMokhtabar_Visits_Planned_Target__c';
            } else if (targetType == 'Tests'){
                return 'AlMokhtabar_Tests_Planned_Target__c';
            }
        }
        return null;
    }
    
    public static String getTotalTargetFieldName(String subCompany, String targetType) {
        if (subCompany == 'Al Borg') {
            if (targetType == 'Revenue'){
                return 'TotalBorgTarget__c';
            } else if (targetType == 'Visits'){
                return 'Total_Borg_Visits_Target__c';
            } else if (targetType == 'Tests'){
                return 'Total_Borg_Tests_Target__c';
            }
        } else if (subCompany == 'Borgscan') {
            if (targetType == 'Revenue'){
                return 'TotalBorgscanTarget__c';
            } else if (targetType == 'Visits'){
                return 'Total_Borgscan_Visits_Target__c';
            } else if (targetType == 'Tests'){
                return 'Total_Borgscan_Tests_Target__c';
            }
        } else if (subCompany == 'Al Mokhtabar') {
            if (targetType == 'Revenue'){
                return 'TotalMokhtabarTarget__c';
            } else if (targetType == 'Visits'){
                return 'Total_Mokhtabar_Visits_Target__c';
            } else if (targetType == 'Tests'){
                return 'Total_Mokhtabar_Tests_Target__c';
            }
        }
        return null;
    }
    
}