@isTest
private class LinkDriftEvaluatorTest {

    @testSetup
    static void setup() { TestDataFactory.createCustomSettings(true); }

    @isTest
    static void doctorMatch_isNotDrifted() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'880001','Doctor__c'=>d.Id});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(false, LinkDriftEvaluator.isDoctorDrifted(q), 'matching code is not drift');
    }

    @isTest
    static void doctorMismatch_isDrifted() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'296970','Doctor__c'=>d.Id});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(true, LinkDriftEvaluator.isDoctorDrifted(q), 'mismatched code is drift');
    }

    @isTest
    static void doctorNullLookup_isNotDrifted() {
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'296970'});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(false, LinkDriftEvaluator.isDoctorDrifted(q), 'null lookup = nothing to null');
    }

    @isTest
    static void companyPrefixMatch_isNotDrifted() {
        Account c = TestDataFactory.createCompanyAccount('56414_Corporate Lead_Cairo_Branch');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'customerId__c'=>'56414','Customer_Account_Type__c'=>'Corporate','Company__c'=>c.Id});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(false, LinkDriftEvaluator.isCompanyDrifted(q), 'prefix customer+suffix matches');
    }

    @isTest
    static void companyPrefixMismatch_isDrifted() {
        Account c = TestDataFactory.createCompanyAccount('56414_Corporate Lead_Cairo_Branch');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'customerId__c'=>'99999','Customer_Account_Type__c'=>'Corporate','Company__c'=>c.Id});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(true, LinkDriftEvaluator.isCompanyDrifted(q), 'changed customer code is drift');
    }

    @isTest
    static void blankDoctorCode_withLookup_isDrifted() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        // doctorId__c cleared but Doctor__c still set => stale link must be dropped
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{'doctorId__c'=>null,'Doctor__c'=>d.Id});
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(true, LinkDriftEvaluator.isDoctorDrifted(q), 'cleared code with live lookup is drift');
    }

    @isTest
    static void companyDriftsWhenBranchDrifts() {
        // customerId/type still match the company, but branchId no longer matches Branch__c =>
        // company key embeds branch detail, so the company link is stale too.
        Account br = TestDataFactory.createBranchAccount('B1_Branch'); // Branch record type (validation rule)
        Account c  = TestDataFactory.createCompanyAccount('56414_Corporate Lead_Cairo_Branch');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'customerId__c'=>'56414','Customer_Account_Type__c'=>'Corporate','Company__c'=>c.Id,
            'branchId__c'=>'B2','Branch__c'=>br.Id}); // branchId B2 != linked B1
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(true, LinkDriftEvaluator.isBranchDrifted(q), 'branch code mismatch is branch drift');
        System.assertEquals(true, LinkDriftEvaluator.isCompanyDrifted(q), 'branch drift forces company drift');
    }

    @isTest
    static void labCompany_ignoresBranchDrift() {
        // Lab company keys carry NO branch detail, so a branch mismatch must NOT null the company.
        Account br = TestDataFactory.createBranchAccount('B1_Branch');
        Account c  = TestDataFactory.createCompanyAccount('77777_Lab Lead');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'customerId__c'=>'77777','Customer_Account_Type__c'=>'Lab','Company__c'=>c.Id,
            'branchId__c'=>'B2','Branch__c'=>br.Id}); // branch drifts (B2 != B1)
        Opportunity q = TestDataFactory.requeryVisitForDrift(o.Id);
        System.assertEquals(true, LinkDriftEvaluator.isBranchDrifted(q), 'branch still drifts');
        System.assertEquals(false, LinkDriftEvaluator.isCompanyDrifted(q), 'Lab company ignores branch drift');
    }
}