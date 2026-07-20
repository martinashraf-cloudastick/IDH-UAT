@isTest
private class DriftResetBatchTest {

    @testSetup
    static void setup() { TestDataFactory.createCustomSettings(true); }

    @isTest
    static void drifted_nullsLookupAndUnmaps() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id,'TF_Needs_Relink__c'=>true}); // drifted + flagged
        Test.startTest();
        Database.executeBatch(new DriftResetBatch(), 100);
        Test.stopTest();
        Opportunity after = [SELECT Doctor__c, Accounts_Mapped__c, TF_Needs_Relink__c, Revenue_Allocated__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(null, after.Doctor__c, 'drifted Doctor__c must be nulled');
        System.assertEquals('No', after.Accounts_Mapped__c, 'must be marked unmapped for relink');
        System.assertEquals(false, after.TF_Needs_Relink__c, 'flag must be cleared');
        System.assertEquals('Not Allocated', after.Revenue_Allocated__c, 'batch must NOT change allocation');
    }

    @isTest
    static void notDrifted_leavesLookupIntact() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'880001','Doctor__c'=>d.Id,'TF_Needs_Relink__c'=>true}); // matches, but flagged
        Test.startTest();
        Database.executeBatch(new DriftResetBatch(), 100);
        Test.stopTest();
        Opportunity after = [SELECT Doctor__c, Accounts_Mapped__c, TF_Needs_Relink__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(d.Id, after.Doctor__c, 'valid lookup must be preserved');
        System.assertEquals('Yes', after.Accounts_Mapped__c, 'no null => stays mapped');
        System.assertEquals(false, after.TF_Needs_Relink__c, 'flag still cleared');
    }

    @isTest
    static void unflagged_isIgnored() {
        Account d = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>d.Id}); // drifted but NOT flagged
        Test.startTest();
        Database.executeBatch(new DriftResetBatch(), 100);
        Test.stopTest();
        Opportunity after = [SELECT Doctor__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(d.Id, after.Doctor__c, 'unflagged opp must be untouched');
    }

    // Codex #8: prove REVENUE MOVES. An Allocated, drifted opp must flip and de-allocate from the
    // OLD account. NOTE: if AccountTargetRevenue__c has extra required fields in the org, add them to
    // the seed insert. If the ATR rollup is gated by AccountTargetRevenueBypass rather than
    // Trigger_Enabler__c, set AccountTargetRevenueBypass.skipRollup = true instead of disabling here.
    @isTest
    static void allocatedDrifted_deAllocatesOldAccount() {
        // Isolate from the ATR rollup trigger so a standalone Month ATR can be seeded/updated.
        Trigger_Enabler__c atrTe = Trigger_Enabler__c.getValues('AccountTargetRevenue__c');
        atrTe.Is_After_Insert__c = false; atrTe.Is_After_Update__c = false;
        atrTe.Is_Before_Insert__c = false; atrTe.Is_Before_Update__c = false;
        update atrTe;

        Account oldDoc = TestDataFactory.createDoctorAccount('880001');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'296970','Doctor__c'=>oldDoc.Id,
            'Revenue_Allocated__c'=>'Allocated','TF_Needs_Relink__c'=>true});

        insert new AccountTargetRevenue__c(
            Account__c = oldDoc.Id, Type__c = 'Month',
            Year__c = Date.today().year(), Month__c = Date.today().month(),
            Total_Revenue__c = 100, Number_of_Visits__c = 1, Number_of_Tests__c = 0);

        Test.startTest();
        Database.executeBatch(new DriftResetBatch(), 100);
        Test.stopTest();

        Opportunity after = [SELECT Doctor__c, Revenue_Allocated__c, Accounts_Mapped__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(null, after.Doctor__c, 'stale lookup nulled');
        System.assertEquals('Not Allocated', after.Revenue_Allocated__c, 'flipped so the de-allocate fires');
        System.assertEquals('No', after.Accounts_Mapped__c, 'queued for relink');

        // Assert on the SUM of the old account's Month ATR revenue rather than a single row:
        // de-allocation correctness is about the account's monthly total returning to 0, and an
        // aggregate is robust to org automation that may maintain more than one ATR row per period.
        AggregateResult ar = [
            SELECT SUM(Total_Revenue__c) total FROM AccountTargetRevenue__c
            WHERE Account__c = :oldDoc.Id AND Type__c = 'Month'
              AND Year__c = :Date.today().year() AND Month__c = :Date.today().month()];
        Decimal oldAcctMonthRevenue = (Decimal) ar.get('total');
        System.assertEquals(0, oldAcctMonthRevenue, 'old account Month ATR revenue decremented to 0 by the de-allocation');
    }

    @isTest
    static void branchDrift_forcesCompanyNull_preservesDoctor() {
        // Multi-role opp: the BRANCH code is re-stamped (branch drift) while the customer code is
        // unchanged (company prefix still matches). The non-Lab company key embeds branch detail, so
        // the company link is stale too and must be nulled. Doctor is unchanged and must be preserved.
        // Regression guard: execute() must evaluate all three drift verdicts BEFORE nulling any
        // lookup, otherwise nulling Branch__c first hides the branch-driven company drift.
        Account doc = TestDataFactory.createDoctorAccount('880001');
        Account br  = TestDataFactory.createBranchAccount('B1_Branch');
        Account co  = TestDataFactory.createCompanyAccount('56414_Corporate Lead_Cairo_Branch');
        Opportunity o = TestDataFactory.buildLmsVisit(new Map<String,Object>{
            'doctorId__c'=>'880001','Doctor__c'=>doc.Id,
            'branchId__c'=>'B2','Branch__c'=>br.Id,                       // branch drifts (B2 != B1)
            'customerId__c'=>'56414','Customer_Account_Type__c'=>'Corporate','Company__c'=>co.Id,
            'TF_Needs_Relink__c'=>true});
        Test.startTest();
        Database.executeBatch(new DriftResetBatch(), 100);
        Test.stopTest();
        Opportunity after = [SELECT Doctor__c, Branch__c, Company__c, Accounts_Mapped__c FROM Opportunity WHERE Id = :o.Id];
        System.assertEquals(doc.Id, after.Doctor__c, 'matching doctor must be preserved');
        System.assertEquals(null, after.Branch__c, 'drifted branch must be nulled');
        System.assertEquals(null, after.Company__c, 'branch-driven company drift must null the company too');
        System.assertEquals('No', after.Accounts_Mapped__c, 'unmapped for relink');
    }
}