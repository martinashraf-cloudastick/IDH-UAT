@isTest
private class BranchPlanningControllerTest {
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
        
        Id BranchRt = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        
        Account branch1 = new Account(Name='branch 1', Sub_Company__c='Al Borg', RecordTypeId = BranchRt);
        insert branch1;
        
        AccountTargetRevenue__c atr1 = new AccountTargetRevenue__c(Account__c=branch1.Id, Type__c = 'Year', Year__c=Date.today().year()-1, AlBorg_Revenue__c=50000);
        AccountTargetRevenue__c atr1CurrentYear = new AccountTargetRevenue__c(Account__c=branch1.Id, Type__c = 'Year', Year__c=Date.today().year(), AlBorg_Revenue__c=60000);
        insert atr1;
        insert atr1CurrentYear;
    }
    
    @isTest
    static void getFilteredBranchesTest() {
        Test.startTest();
        BranchPlanningController.getFilteredBranches('Al Borg', 'Revenue');
        BranchPlanningController.getFilteredBranches('Al Mokhtabar', 'Revenue');
        BranchPlanningController.getFilteredBranches('Borgscan', 'Revenue');
        BranchPlanningController.getSubCompanyOptions();
        Test.stopTest();
    }
}