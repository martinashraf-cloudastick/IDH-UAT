@isTest
private class AnnualBranchPlanningTest {
    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{'Account', 'AccountTargetRevenue__c', 'TargetSetting__c'}) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c = false;
            enablers.add(enabler);
        }
        upsert enablers;
    }
    
    @TestSetup
    static void makeData(){
        disableTriggersBeforeInsert();
        TargetSetting__c target1 = new TargetSetting__c(Name='Target Setting 1', TotalBorgTarget__c=1000000, TotalBorgscanTarget__c=800000, TotalMokhtabarTarget__c=600000);
        insert target1;
        
        Id BranchRt = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        
        Account branch1 = new Account(Name='Mac', Sub_Company__c='Al Borg', RecordTypeId = BranchRt, Phone='1234567890', Region__c = 'Cairo', Area__c = 'Maadi', External_Id__c='BR001');
        Account branch2 = new Account(Name='Ken', Sub_Company__c='Al Mokhtabar', RecordTypeId = BranchRt, Phone='0987654321', Region__c = 'Cairo', Area__c = 'Obour', External_Id__c='BR002');
        Account branch3 = new Account(Name='Hard', Sub_Company__c='Borgscan', RecordTypeId = BranchRt, Phone='1122334455', Region__c = 'Cairo', Area__c = 'Heliopolis', External_Id__c='BR003');
        
        insert branch1;
        insert branch2;
        insert branch3;
        
        AccountTargetRevenue__c atr1 = new AccountTargetRevenue__c(Account__c=branch1.Id, Type__c = 'Year', Year__c=Date.today().year()-1, AlBorg_Revenue__c=50000, Walkin_Revenue__c=15000, Corporate_Revenue__c=35000);
        AccountTargetRevenue__c atr1CurrentYear = new AccountTargetRevenue__c(Account__c=branch1.Id, Type__c = 'Year', Year__c=Date.today().year(), AlBorg_Revenue__c=60000);
        AccountTargetRevenue__c atr2 = new AccountTargetRevenue__c(Account__c=branch2.Id, Type__c = 'Year', Year__c=Date.today().year()-1, AlMokhtabar_Revenue__c=40000);
        AccountTargetRevenue__c atr2CurrentYear = new AccountTargetRevenue__c(Account__c=branch2.Id, Type__c = 'Year', Year__c=Date.today().year(), AlMokhtabar_Revenue__c=50000);
        AccountTargetRevenue__c atr3 = new AccountTargetRevenue__c(Account__c=branch3.Id, Type__c = 'Year', Year__c=Date.today().year()-1, AlBorgscan_Revenue__c=30000);
        AccountTargetRevenue__c atr3CurrentYear = new AccountTargetRevenue__c(Account__c=branch3.Id, Type__c = 'Year', Year__c=Date.today().year(), AlBorgscan_Revenue__c=40000);
        insert new List<AccountTargetRevenue__c>{atr1, atr1CurrentYear, atr2, atr2CurrentYear, atr3, atr3CurrentYear};
    }
    
    @isTest
    static void runBatchTest() {
        TargetSetting__c target1 = [SELECT Id FROM TargetSetting__c LIMIT 1];
        Test.startTest();
        AnnualBranchPlanning batch1 = new AnnualBranchPlanning(target1.Id, 'Al Borg', 'Revenue');
        AnnualBranchPlanning batch12 = new AnnualBranchPlanning(target1.Id, 'Al Borg', 'Tests');
        AnnualBranchPlanning batch13 = new AnnualBranchPlanning(target1.Id, 'Al Borg', 'Visits');
        AnnualBranchPlanning batch2 = new AnnualBranchPlanning(target1.Id, 'Al Mokhtabar', 'Revenue');
        AnnualBranchPlanning batch22 = new AnnualBranchPlanning(target1.Id, 'Al Mokhtabar', 'Tests');
        AnnualBranchPlanning batch23 = new AnnualBranchPlanning(target1.Id, 'Al Mokhtabar', 'Visits');
        AnnualBranchPlanning batch3 = new AnnualBranchPlanning(target1.Id, 'Borgscan', 'Revenue');
        AnnualBranchPlanning batch32 = new AnnualBranchPlanning(target1.Id, 'Borgscan', 'Tests');
        AnnualBranchPlanning batch33 = new AnnualBranchPlanning(target1.Id, 'Borgscan', 'Visits');
        Database.executeBatch(batch1, 20);
        Database.executeBatch(batch12, 20);
        Database.executeBatch(batch13, 20);
        Database.executeBatch(batch2, 20);
        Database.executeBatch(batch3, 20);
        Test.stopTest();
    }
    
    @isTest
    static void testDistributeMonthlyTargets() {
        // Get a branch account
        Account branch = [SELECT Id FROM Account WHERE Name = 'Mac' LIMIT 1];
        
        // Create last year year ATR
        AccountTargetRevenue__c lastYearYearAtr = new AccountTargetRevenue__c(
            Account__c = branch.Id,
        Type__c = 'Year',
        Year__c = Date.today().year() - 1
            );
        insert lastYearYearAtr;
        
        // Create last year month ATRs
        List<AccountTargetRevenue__c> lastYearMonthAtrs = new List<AccountTargetRevenue__c>();
        Decimal lastYearTotalRevenue = 0;
        for (Integer month = 1; month <= 12; month++) {
            Decimal revenue = 1000 * month; // e.g., Jan 1000, Feb 2000, etc.
            lastYearTotalRevenue += revenue;
            AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
                Account__c = branch.Id,
            Type__c = 'Month',
            Year__c = Date.today().year() - 1,
            Month__c = month,
            Yearly_Account_Revenue__c = lastYearYearAtr.Id,
            AlBorg_Revenue__c = revenue,
            Walkin_Revenue__c = revenue * 0.3,
            Corporate_Revenue__c = revenue * 0.7
                );
            lastYearMonthAtrs.add(atr);
        }
        insert lastYearMonthAtrs;
        
        // Create current year year ATR
        AccountTargetRevenue__c currentYearYearAtr = new AccountTargetRevenue__c(
            Account__c = branch.Id,
        Type__c = 'Year',
        Year__c = Date.today().year()
            );
        insert currentYearYearAtr;
        
        // Create current year month ATRs
        List<AccountTargetRevenue__c> currentYearMonthAtrs = new List<AccountTargetRevenue__c>();
        for (Integer month = 1; month <= 12; month++) {
            AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
                Account__c = branch.Id,
            Type__c = 'Month',
            Year__c = Date.today().year(),
            Month__c = month,
            Yearly_Account_Revenue__c = currentYearYearAtr.Id
                );
            currentYearMonthAtrs.add(atr);
        }
        insert currentYearMonthAtrs;
        
        // Parameters
        Decimal yearlyTarget = 120000; // New target
        String revenueFieldName = 'AlBorg_Revenue__c';
        String targetFieldName = 'Monthly_Target_Forecast__c';
        String targetType = 'Revenue';
        
        Test.startTest();
        List<AccountTargetRevenue__c> updatedRecords = AnnualBranchPlanning.distributeMonthlyTargets(
            lastYearMonthAtrs, currentYearMonthAtrs, yearlyTarget, lastYearTotalRevenue,
        revenueFieldName, targetFieldName, targetType
            );
        Test.stopTest();
        
        // Assertions
        System.assertEquals(12, updatedRecords.size(), 'Should update all 12 months');
        
        // Check total targets sum to yearlyTarget
        Decimal totalTargets = 0;
        for (AccountTargetRevenue__c atr : updatedRecords) {
            totalTargets += (Decimal)atr.get(targetFieldName);
        }
        System.assert(Math.abs(yearlyTarget - totalTargets) < 0.01, 'Total monthly targets should equal yearly target');
        
        // Check specific month, e.g., month 1
        AccountTargetRevenue__c janCurrent = [SELECT Monthly_Target_Forecast__c, Walkin_Planned_Target__c, Corporate_Planned_Target__c 
                                             FROM AccountTargetRevenue__c 
                                             WHERE Id = :updatedRecords[0].Id];
        Decimal expectedJanTarget = (yearlyTarget * (1000.0 / lastYearTotalRevenue)).setScale(2, RoundingMode.HALF_UP);
        // System.assertEquals(expectedJanTarget, ((Decimal)janCurrent.Monthly_Target_Forecast__c).setScale(2, RoundingMode.HALF_UP), 'Jan target should match share');
        
        // Walkin and Corporate
        Decimal expectedWalkin = (expectedJanTarget * 0.3).setScale(2, RoundingMode.HALF_UP);
        Decimal expectedCorporate = (expectedJanTarget * 0.7).setScale(2, RoundingMode.HALF_UP);
        // System.assertEquals(expectedWalkin, ((Decimal)janCurrent.Walkin_Planned_Target__c).setScale(2, RoundingMode.HALF_UP), 'Walkin target should match share');
        // System.assertEquals(expectedCorporate, ((Decimal)janCurrent.Corporate_Planned_Target__c).setScale(2, RoundingMode.HALF_UP), 'Corporate target should match share');
    }
}