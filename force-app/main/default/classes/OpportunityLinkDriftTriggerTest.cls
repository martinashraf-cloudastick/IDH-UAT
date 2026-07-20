@isTest
private class OpportunityLinkDriftTriggerTest {

    @testSetup
    static void setup() { TestDataFactory.createCustomSettings(true); }

    @isTest
    static void codeChange_setsFlag() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'880001','Doctor__c'=>d.Id});
        Test.startTest();
        update new Opportunity(Id = o.Id, doctorId__c = '296970'); // re-stamp the code
        Test.stopTest();
        Opportunity after = [SELECT TF_Needs_Relink__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(true, after.TF_Needs_Relink__c, 'code change must flag for relink');
    }

    @isTest
    static void noCodeChange_doesNotSetFlag() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'880001','Doctor__c'=>d.Id});
        Test.startTest();
        update new Opportunity(Id = o.Id, finalValue__c = 250); // amount only
        Test.stopTest();
        Opportunity after = [SELECT TF_Needs_Relink__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(false, after.TF_Needs_Relink__c, 'amount-only change must not flag');
    }

    @isTest
    static void codeChange_onAllocated_flipsToNotAllocated() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'880001','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated'});
        Test.startTest();
        update new Opportunity(Id = o.Id, doctorId__c = '296970'); // code change while Allocated
        Test.stopTest();
        Opportunity after = [SELECT TF_Needs_Relink__c, Revenue_Allocated__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(true, after.TF_Needs_Relink__c, 'flagged');
        System.assertEquals('Not Allocated', after.Revenue_Allocated__c, 'trigger enforces the de-allocate flip');
    }

    @isTest
    static void customerTypeChange_setsFlag() {
        // Company key suffix derives from Customer_Account_Type__c, so a type-only change must flag.
        Account co = TestDataFactory.createCompanyAccount('56414_Corporate Lead_Cairo_Branch');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'customerId__c'=>'56414','Customer_Account_Type__c'=>'Corporate','Company__c'=>co.Id});
        Test.startTest();
        update new Opportunity(Id = o.Id, Customer_Account_Type__c = 'Hospitals');
        Test.stopTest();
        Opportunity after = [SELECT TF_Needs_Relink__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(true, after.TF_Needs_Relink__c, 'customer type change must flag for relink');
    }

    @isTest
    static void disabledTrigger_doesNotSetFlag() {
        Trigger_Enabler__c te = Trigger_Enabler__c.getValues('Opportunity');
        te.Is_Before_Update__c = false;
        update te;
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'880001','Doctor__c'=>d.Id});
        Test.startTest();
        update new Opportunity(Id = o.Id, doctorId__c = '296970');
        Test.stopTest();
        Opportunity after = [SELECT TF_Needs_Relink__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(false, after.TF_Needs_Relink__c, 'disabled before-update must not flag');
    }
}