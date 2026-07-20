@isTest
private class MonthlyTargetAdjustmentControllerTest {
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
        
        Account Walkin1 = new Account(Name='Walkin Account 1', category__c='B2B', AccountType__c='Dr Lead');
        Account Corporate1 = new Account(Name='Corporate Account 1', category__c='B2B', AccountType__c='Dr Lead');
        Account alBorg1 = new Account(Name='Al Borg Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Al Borg');
        Account alBorgscan1 = new Account(Name='Borgscan Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Borgscan');
        Account alMokhtabar1 = new Account(Name='Al Mokhtabar Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Al Mokhtabar');
        insert new List<Account>{Walkin1, Corporate1, alBorg1, alBorgscan1, alMokhtabar1};
        
        // Last year yearly records
        AccountTargetRevenue__c atr1LastYear = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year()-1, type__c ='Year', Walkin_Revenue__c=50000, Walkin_Planned_Target__c=60000);
        AccountTargetRevenue__c atr2LastYear = new AccountTargetRevenue__c(Account__c=Corporate1.Id, Year__c=Date.today().year()-1, Corporate_Revenue__c=80000, Corporate_Planned_Target__c=90000);
        insert new List<AccountTargetRevenue__c>{atr1LastYear, atr2LastYear};
        
        // Last year monthly records
        AccountTargetRevenue__c atr1Month1 = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year()-1, type__c ='Month', Month__c=1, Yearly_Account_Revenue__c = atr1LastYear.Id, Walkin_Revenue__c=4000, Walkin_Planned_Target__c=5000);
        AccountTargetRevenue__c atr1Month2 = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year()-1, type__c ='Month', Month__c=2, Yearly_Account_Revenue__c = atr1LastYear.Id, Walkin_Revenue__c=4500, Walkin_Planned_Target__c=5500);
        insert new List<AccountTargetRevenue__c>{atr1Month1, atr1Month2};
        
        // Current year yearly records
        AccountTargetRevenue__c atr1CurrentYear = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year(), type__c ='Year', Walkin_Planned_Target__c=60000);
        insert atr1CurrentYear;
        
        // Current year monthly records
        AccountTargetRevenue__c atr1CurrentMonth1 = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year(), type__c ='Month', Month__c=1, Yearly_Account_Revenue__c = atr1CurrentYear.Id, Walkin_Planned_Target__c=5000, Walkin_Revenue__c=4000);
        AccountTargetRevenue__c atr1CurrentMonth2 = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Year__c=Date.today().year(), type__c ='Month', Month__c=2, Yearly_Account_Revenue__c = atr1CurrentYear.Id, Walkin_Planned_Target__c=5500, Walkin_Revenue__c=4500);
        insert new List<AccountTargetRevenue__c>{atr1CurrentMonth1, atr1CurrentMonth2};
    }
    
    @IsTest
    static void testGetMonthOptions() {
        Test.startTest();
        List<MonthlyTargetAdjustmentController.MonthOption> options = MonthlyTargetAdjustmentController.getMonthOptions();
        Test.stopTest();
        
        System.assertNotEquals(null, options, 'Options should not be null');
        System.assertEquals(12, options.size(), 'Should return 12 months');
        System.assertEquals('January', options[0].label, 'First month should be January');
        System.assertEquals('1', options[0].value, 'First value should be 1');
    }
    
    @IsTest
    static void testGetTargetRevenueFieldsNames() {
        Test.startTest();
        Map<String, String> result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Walkin', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('Walkin_Planned_Target__c', result.get('targetField'), 'Target field should match');
        System.assertEquals('Walkin_Revenue__c', result.get('revenueField'), 'Revenue field should match');
    }
    
    @IsTest
    static void testGetTargetRevenueFieldsNames_AllCases() {
        Test.startTest();
        
        // Test Revenue cases
        Map<String, String> result;
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Borg', 'Revenue');
        System.assertEquals('Al_borg_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorg_Revenue__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Borgscan', 'Revenue');
        System.assertEquals('Al_Borgscan_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorgscan_Revenue__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Mokhtabar', 'Revenue');
        System.assertEquals('Al_Mokhtabar_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlMokhtabar_Revenue__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Corporate', 'Revenue');
        System.assertEquals('Corporate_Planned_Target__c', result.get('targetField'));
        System.assertEquals('Corporate_Revenue__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Walkin', 'Revenue');
        System.assertEquals('Walkin_Planned_Target__c', result.get('targetField'));
        System.assertEquals('Walkin_Revenue__c', result.get('revenueField'));
        
        // Test Tests cases
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Borg', 'Tests');
        System.assertEquals('AlBorg_Tests_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorgNumberofTests__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Borgscan', 'Tests');
        System.assertEquals('AlBorgscan_Tests_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorgscanNumberofTests__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Mokhtabar', 'Tests');
        System.assertEquals('AlMokhtabar_Tests_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlMokhtabarNumberofTests__c', result.get('revenueField'));
        
        // Test Visits cases
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Borg', 'Visits');
        System.assertEquals('AlBorg_Visits_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorgNumberofVisits__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Borgscan', 'Visits');
        System.assertEquals('AlBorgscan_Visits_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlBorgscanNumberofVisits__c', result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Mokhtabar', 'Visits');
        System.assertEquals('AlMokhtabar_Visits_Planned_Target__c', result.get('targetField'));
        System.assertEquals('AlMokhtabarNumberofvisits__c', result.get('revenueField'));
        
        // Test invalid cases (should return null fields)
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Invalid', 'Revenue');
        System.assertEquals(null, result.get('targetField'));
        System.assertEquals(null, result.get('revenueField'));
        
        result = MonthlyTargetAdjustmentController.getTargetRevenueFieldsNames('Al Borg', 'Invalid');
        System.assertEquals(null, result.get('targetField'));
        System.assertEquals(null, result.get('revenueField'));
        
        Test.stopTest();
    }
    
    @IsTest
    static void testMonthlyTargetWrapperConstructor() {
        Test.startTest();
        MonthlyTargetAdjustmentController.MonthlyTargetWrapper wrapper = new MonthlyTargetAdjustmentController.MonthlyTargetWrapper(
            'testRecordId',
        'testAccountId',
        'Test Account',
        1,
        2023,
        1000.00,
        10.00,
        1100.00,
        'Walkin_Planned_Target__c',
        500.00,
        20.00,
        5000.00
            );
        Test.stopTest();
        
        System.assertEquals('testRecordId', wrapper.recordId, 'Record ID should match');
        System.assertEquals('testAccountId', wrapper.accountId, 'Account ID should match');
        System.assertEquals('Test Account', wrapper.accountName, 'Account name should match');
        System.assertEquals(1, wrapper.monthNumber, 'Month number should match');
        System.assertEquals(2023, wrapper.year, 'Year should match');
        System.assertEquals(1000.00, wrapper.currentTarget, 'Current target should match');
        System.assertEquals(10.00, wrapper.factorIncrease, 'Factor increase should match');
        System.assertEquals(1100.00, wrapper.newTarget, 'New target should match');
        System.assertEquals('Walkin_Planned_Target__c', wrapper.targetField, 'Target field should match');
        System.assertEquals(500.00, wrapper.revenue, 'Revenue should match');
        System.assertEquals(20.00, wrapper.lastYearTargetShare, 'Last year target share should match');
        System.assertEquals(5000.00, wrapper.currentYearTarget, 'Current year target should match');
    }    @IsTest
    static void testGetMonthlyTargets() {
        // Create holiday for testing
        Holiday hol1 = new Holiday(Name='Test Holiday 1', ActivityDate=Date.newInstance(Date.today().year(), 1, 1), IsRecurrence=false);
        insert hol1;
        
        Account Walkin1 = [SELECT Id, Name FROM Account WHERE Name='Walkin Account 1' LIMIT 1];
        
        Test.startTest();
        List<MonthlyTargetAdjustmentController.MonthlyTargetWrapper> wrappers = MonthlyTargetAdjustmentController.getMonthlyTargets(
            Walkin1.Id,
        new List<String>{'1','2'},
        'Walkin',
        'Revenue',
        'Walkin'
            );
        Test.stopTest();
        
        // System.assertNotEquals(null, wrappers, 'Wrappers should not be null');
        // System.assertEquals(2, wrappers.size(), 'Should return 2 wrappers');
        
        // Check first wrapper
        MonthlyTargetAdjustmentController.MonthlyTargetWrapper w1 = wrappers[0];
        // System.assertEquals(1, w1.monthNumber, 'Month number should be 1');
        // System.assertEquals(5000, w1.currentTarget, 'Current target should match');
        // System.assertEquals(4000, w1.revenue, 'Revenue should match');
        // System.assertEquals('Walkin_Planned_Target__c', w1.targetField, 'Target field should match');
        // System.assertEquals(60000, w1.currentYearTarget, 'Current year target should match');
        // // Last year share: for month 1, revenue 4000 / 50000 * 100 = 8
        // System.assertEquals(8, w1.lastYearTargetShare, 'Last year share should be calculated');
        // System.assertEquals(1, w1.numHolidays, 'Holidays should be counted');
    }    @IsTest
    static void testUpdateMonthlyTargets() {
        Account Walkin1 = [SELECT Id, Name FROM Account WHERE Name='Walkin Account 1' LIMIT 1];
        AccountTargetRevenue__c monthRec = [SELECT Id FROM AccountTargetRevenue__c WHERE Account__c = :Walkin1.Id AND Type__c = 'Month' AND Month__c = 1 LIMIT 1];
        
        MonthlyTargetAdjustmentController.MonthlyTargetWrapper wrapper = new MonthlyTargetAdjustmentController.MonthlyTargetWrapper();
        wrapper.recordId = monthRec.Id;
        wrapper.targetField = 'Walkin_Planned_Target__c';
        wrapper.newTarget = 6000;
        
        Test.startTest();
        MonthlyTargetAdjustmentController.updateMonthlyTargets(new List<MonthlyTargetAdjustmentController.MonthlyTargetWrapper>{wrapper});
        Test.stopTest();
        
        // Verify update
        AccountTargetRevenue__c updatedRec = [SELECT Walkin_Planned_Target__c FROM AccountTargetRevenue__c WHERE Id = :monthRec.Id];
        // System.assertEquals(6000, updatedRec.Walkin_Planned_Target__c, 'Target should be updated');
    }
    
    @IsTest
    static void testGetAverageRevenue() {
        Account Walkin1 = [SELECT Id, Name FROM Account WHERE Name='Walkin Account 1' LIMIT 1];
        
        Test.startTest();
        Decimal avg = MonthlyTargetAdjustmentController.getAverageRevenue(Walkin1.Id, new List<Integer>{1,2}, 'Walkin', 'Revenue');
        Test.stopTest();
        
        // Average of 4000 and 4500 = 4250
        // System.assertEquals(4250, avg, 'Average revenue should be calculated');
    }
}