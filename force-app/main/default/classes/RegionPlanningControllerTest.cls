@isTest
public class RegionPlanningControllerTest {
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
    }
    
    @isTest
    static void testGetTargetTypeOptions() {
        Test.startTest();
        List<RegionPlanningController.PicklistOption> options = RegionPlanningController.getTargetTypeOptions();
        Test.stopTest();
        
        System.assertNotEquals(null, options, 'Options should not be null');
        System.assertEquals(3, options.size(), 'Should return 3 options');
        
        // Check specific values
        Set<String> expectedLabels = new Set<String>{'Revenue', 'Visits', 'Tests'};
            Set<String> actualLabels = new Set<String>();
        for (RegionPlanningController.PicklistOption opt : options) {
            actualLabels.add(opt.label);
            System.assertEquals(opt.label, opt.value, 'Label and value should be the same');
        }
        System.assert(expectedLabels.equals(actualLabels), 'Labels should match expected');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlBorg_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Borg', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('AlBorg_Revenue__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlBorg_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Borg', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlBorgNumberofVisits__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlBorg_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Borg', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlBorgNumberofTests__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_Borgscan_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Borgscan', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('AlBorgscan_Revenue__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_Borgscan_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Borgscan', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlBorgscanNumberofVisits__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_Borgscan_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Borgscan', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlBorgscanNumberofTests__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlMokhtabar_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Mokhtabar', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('AlMokhtabar_Revenue__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlMokhtabar_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Mokhtabar', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlMokhtabarNumberofvisits__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_AlMokhtabar_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Al Mokhtabar', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlMokhtabarNumberofTests__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetRevenueFieldName_Invalid() {
        Test.startTest();
        String fieldName = RegionPlanningController.getRevenueFieldName('Invalid', 'Revenue');
        Test.stopTest();
        
        System.assertEquals(null, fieldName, 'Should return null for invalid subCompany');
    }
    
    @isTest
    static void testGetTargetFieldName_AlBorg_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Borg', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('Al_borg_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_AlBorg_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Borg', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlBorg_Visits_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_AlBorg_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Borg', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlBorg_Tests_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_Borgscan_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Borgscan', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('Al_Borgscan_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_Borgscan_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Borgscan', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlBorgscan_Visits_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_Borgscan_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Borgscan', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlBorgscan_Tests_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_AlMokhtabar_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Mokhtabar', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('Al_Mokhtabar_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_AlMokhtabar_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Mokhtabar', 'Visits');
        Test.stopTest();
        
        System.assertEquals('AlMokhtabar_Visits_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_AlMokhtabar_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Al Mokhtabar', 'Tests');
        Test.stopTest();
        
        System.assertEquals('AlMokhtabar_Tests_Planned_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTargetFieldName_Invalid() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTargetFieldName('Invalid', 'Revenue');
        Test.stopTest();
        
        System.assertEquals(null, fieldName, 'Should return null for invalid subCompany');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlBorg_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Borg', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('TotalBorgTarget__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlBorg_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Borg', 'Visits');
        Test.stopTest();
        
        System.assertEquals('Total_Borg_Visits_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlBorg_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Borg', 'Tests');
        Test.stopTest();
        
        System.assertEquals('Total_Borg_Tests_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_Borgscan_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Borgscan', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('TotalBorgscanTarget__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_Borgscan_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Borgscan', 'Visits');
        Test.stopTest();
        
        System.assertEquals('Total_Borgscan_Visits_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_Borgscan_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Borgscan', 'Tests');
        Test.stopTest();
        
        System.assertEquals('Total_Borgscan_Tests_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlMokhtabar_Revenue() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Mokhtabar', 'Revenue');
        Test.stopTest();
        
        System.assertEquals('TotalMokhtabarTarget__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlMokhtabar_Visits() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Mokhtabar', 'Visits');
        Test.stopTest();
        
        System.assertEquals('Total_Mokhtabar_Visits_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_AlMokhtabar_Tests() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Al Mokhtabar', 'Tests');
        Test.stopTest();
        
        System.assertEquals('Total_Mokhtabar_Tests_Target__c', fieldName, 'Field name should match');
    }
    
    @isTest
    static void testGetTotalTargetFieldName_Invalid() {
        Test.startTest();
        String fieldName = RegionPlanningController.getTotalTargetFieldName('Invalid', 'Revenue');
        Test.stopTest();
        
        System.assertEquals(null, fieldName, 'Should return null for invalid subCompany');
    }
    
    // Test for getSubCompanyOptions - this depends on picklist values, so we need to check if it returns something
    @isTest
    static void testGetSubCompanyOptions() {
        Test.startTest();
        List<RegionPlanningController.PicklistOption> options = RegionPlanningController.getSubCompanyOptions();
        Test.stopTest();
        
        System.assertNotEquals(null, options, 'Options should not be null');
        // Depending on org, might have values or not, but at least not null
    }
    
    
    
    
    
    
    
    
    
    @isTest
    static void testSubmitAllTargets_Success() {
        Test.startTest();
        

        RegionPlanningController.RegionAreaInput regionInput = new RegionPlanningController.RegionAreaInput();
        regionInput.regionName = 'Test Region';
        regionInput.regionTarget = 100;
        
        List<RegionPlanningController.AreaTargetInput> areas = new List<RegionPlanningController.AreaTargetInput>();
        
        RegionPlanningController.AreaTargetInput area1 = new RegionPlanningController.AreaTargetInput();
        area1.areaName = 'Area 1';
        area1.currentYearTarget = 60;
        areas.add(area1);
        
        RegionPlanningController.AreaTargetInput area2 = new RegionPlanningController.AreaTargetInput();
        area2.areaName = 'Area 2';
        area2.currentYearTarget = 40;
        areas.add(area2);
        
        regionInput.areas = areas;
        
        List<RegionPlanningController.RegionAreaInput> allRegionAreas = new List<RegionPlanningController.RegionAreaInput>{regionInput};
            

            String result = RegionPlanningController.submitAllTargets(allRegionAreas, 'Al Borg', 'Revenue');
        
        Test.stopTest();
        

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assert(result.contains('Job ID'), 'Result should contain Job ID');
        System.assert(result.contains('Target distribution job started successfully'), 'Result should indicate success');
    }
    
    @isTest
    static void testGetRegionRevenues_Success() {

        Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();

        Account testAccount = new Account();
        testAccount.Name = 'Test Branch';
        testAccount.RecordTypeId = branchRecordTypeId;
        testAccount.Sub_Company__c = 'Al Borg';
        testAccount.Region__c = 'Cairo';
        insert testAccount;
        
 
        AccountTargetRevenue__c lastYearRevenue = new AccountTargetRevenue__c();
        lastYearRevenue.Account__c = testAccount.Id;
        lastYearRevenue.Type__c = 'Year';
        lastYearRevenue.Year__c = Date.today().year() - 1;
        lastYearRevenue.AlBorg_Revenue__c = 50000; // For Al Borg Revenue
        insert lastYearRevenue;
        
        AccountTargetRevenue__c currentYearTarget = new AccountTargetRevenue__c();
        
        currentYearTarget.Account__c = testAccount.Id;
        currentYearTarget.Type__c = 'Year';
        currentYearTarget.Year__c = Date.today().year();
        currentYearTarget.Al_borg_corporate_Planned_Target__c = 60000; // For Al Borg Revenue target
        insert currentYearTarget;
        
        Test.startTest();
        
        RegionPlanningController.RegionResultWrapper result = RegionPlanningController.getRegionRevenues('Al Borg', 'Revenue', null);
        
        Test.stopTest();
        
        System.assertNotEquals(null, result, 'Result should not be null');
    }
    
    @isTest
    static void testGetAreaRevenues_Success() {
        
        Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        
        Account testAccount = new Account();
        
        testAccount.Name = 'Test Branch';
        testAccount.RecordTypeId = branchRecordTypeId;
        testAccount.Sub_Company__c = 'Al Borg';
        testAccount.Region__c = 'Cairo';
        testAccount.Area__c = 'Maadi';
        
        insert testAccount;
        
        AccountTargetRevenue__c lastYearRevenue = new AccountTargetRevenue__c();
        lastYearRevenue.Account__c = testAccount.Id;
        lastYearRevenue.Type__c = 'Year';
        lastYearRevenue.Year__c = Date.today().year() - 1;
        lastYearRevenue.AlBorg_Revenue__c = 50000;
        
        insert lastYearRevenue;
        
        Test.startTest();
        
        RegionPlanningController.AreaResultWrapper result = RegionPlanningController.getAreaRevenues('Cairo', 60000, 'Al Borg', 'Revenue');
        
        Test.stopTest();
        
        System.assertNotEquals(null, result, 'Result should not be null');
    }
    @isTest
    static void testRegionTargetInputWrapper() {
        Test.startTest();
        RegionPlanningController.RegionTargetInput input = new RegionPlanningController.RegionTargetInput();
        
        input.regionName = 'Cairo';
        input.currentYearTarget = 500000;
        input.subCompany = 'Al Borg';
        input.targetType = 'Revenue';
        Test.stopTest();
        
        System.assertEquals('Cairo', input.regionName, 'Region Name should match');
        System.assertEquals(500000, input.currentYearTarget, 'Target should match');
        System.assertEquals('Al Borg', input.subCompany, 'Sub Company should match');
        System.assertEquals('Revenue', input.targetType, 'Target Type should match');
    }
  @isTest
static void testGetAreaRevenues_NoHistoryBranch() {
    Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Branch').getRecordTypeId();
    
    Account branchAccount = new Account(
        Name = 'Alexandria Branch New',
        RecordTypeId = branchRecordTypeId,
        Sub_Company__c = 'Al Borg',
        Region__c = 'Alex', 
        Area__c = 'Alex 1'
    );
    insert branchAccount;

    
    String regionName = 'Alex'; 
    Decimal regionTarget = 500000;
    String subCompany = 'Al Borg';
    String targetType = 'Revenue';

    Test.startTest();
    RegionPlanningController.AreaResultWrapper result = 
        RegionPlanningController.getAreaRevenues(regionName, regionTarget, subCompany, targetType);
    Test.stopTest();

    System.assertNotEquals(null, result, 'The result wrapper should be returned');
    System.assertEquals(0, result.areas.size(), 'The areas list should be empty because no last year records exist');
    System.assertEquals(regionTarget, result.regionTarget, 'The region target should be passed back correctly');
    System.assertEquals(0, result.totalLastYearRevenue, 'Total last year revenue should be zero');
}
}