@isTest
private class RemediateLinkDriftBatchTest {

    @testSetup
    static void setup() { TestDataFactory.createCustomSettings(true); }

    @isTest
    static void allocatedDrifted_isFlippedAndUnlinked() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated'});

        Test.startTest();
        Database.executeBatch(new RemediateLinkDriftBatch(), 50);
        Test.stopTest();

        Opportunity after = [SELECT Doctor__c, Accounts_Mapped__c, Revenue_Allocated__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(null, after.Doctor__c, 'drifted lookup nulled');
        System.assertEquals('No', after.Accounts_Mapped__c, 'unmapped for relink');
        System.assertEquals('Not Allocated', after.Revenue_Allocated__c, 'flipped so revenue de-allocates from old account');
    }

    @isTest
    static void notDrifted_isUntouched() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'880001','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated'});

        Test.startTest();
        Database.executeBatch(new RemediateLinkDriftBatch(), 50);
        Test.stopTest();

        Opportunity after = [SELECT Doctor__c, Revenue_Allocated__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(d.Id, after.Doctor__c, 'matching link preserved');
        System.assertEquals('Allocated', after.Revenue_Allocated__c, 'non-drifted opp not flipped');
    }

    @isTest
    static void notAllocatedDrifted_isUnlinkedNotReFlipped() {
        // Already 'Not Allocated' (the steady state after CreateUpdateVisitApiHelper): remediation
        // must still null the drifted lookup + unmap, but must NOT re-flip (no double de-allocation).
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Not Allocated'});

        Test.startTest();
        Database.executeBatch(new RemediateLinkDriftBatch(), 50);
        Test.stopTest();

        Opportunity after = [SELECT Doctor__c, Accounts_Mapped__c, Revenue_Allocated__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(null, after.Doctor__c, 'drifted lookup nulled');
        System.assertEquals('No', after.Accounts_Mapped__c, 'unmapped for relink');
        System.assertEquals('Not Allocated', after.Revenue_Allocated__c, 'already Not Allocated — not re-flipped');
    }

    @isTest
    static void dateRangeConstructor_remediatesOnlyInRange() {
        // (Date start, Date end) is an INCLUSIVE window that may span multiple months: every drifted
        // opp whose VisitDate__c falls within [start, end] is remediated; opps on either side are not.
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity inApr = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 4, 10)});
        Opportunity inJun = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 6, 20)});
        Opportunity outMar = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 3, 31)}); // day before range start
        Opportunity outJul = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 7, 1)});  // day after range end

        Test.startTest();
        Database.executeBatch(
            new RemediateLinkDriftBatch(Date.newInstance(2026, 4, 1), Date.newInstance(2026, 6, 30)), 50);
        Test.stopTest();

        System.assertEquals(null, [SELECT Doctor__c FROM Opportunity WHERE Id = :inApr.Id].Doctor__c, 'in-range Apr drifted opp remediated');
        System.assertEquals(null, [SELECT Doctor__c FROM Opportunity WHERE Id = :inJun.Id].Doctor__c, 'in-range Jun drifted opp remediated');
        System.assertEquals(d.Id, [SELECT Doctor__c FROM Opportunity WHERE Id = :outMar.Id].Doctor__c, 'pre-range opp untouched');
        System.assertEquals(d.Id, [SELECT Doctor__c FROM Opportunity WHERE Id = :outJul.Id].Doctor__c, 'post-range opp untouched');
    }

    @isTest
    static void boundedConstructor_remediatesOnlyInWindow() {
        // Bounded (year, month) constructor must scope by VisitDate__c: the in-window drifted opp is
        // remediated; the out-of-window drifted opp is left untouched.
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity inWindow = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 5, 15)});
        Opportunity outWindow = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'Revenue_Allocated__c'=>'Allocated',
            'VisitDate__c'=>Date.newInstance(2026, 4, 15)});

        Test.startTest();
        Database.executeBatch(new RemediateLinkDriftBatch(2026, 5), 50);
        Test.stopTest();

        Opportunity inAfter  = [SELECT Doctor__c FROM Opportunity WHERE Id = :inWindow.Id];
        Opportunity outAfter = [SELECT Doctor__c FROM Opportunity WHERE Id = :outWindow.Id];
        System.assertEquals(null, inAfter.Doctor__c, 'in-window drifted opp remediated');
        System.assertEquals(d.Id, outAfter.Doctor__c, 'out-of-window opp untouched by bounded run');
    }
}