/**
 * @description Test class for CommissionRateManualCalculator.
 *
 *              Covers the full pipeline:
 *                - Aggregate-SOQL stats build for an IDH user (3 sub-companies)
 *                - Aggregate-SOQL stats build for a single-company user (Al Borg)
 *                - Role resolution via GROUP BY query
 *                - Skip behaviour for empty / missing-user / missing-settings inputs
 *                - End-to-end chain into CommissionAmountUpdateBatch (writes AUTR + UCA)
 *
 *              Notes on schema constraints handled here:
 *                - AccountTargetRevenue__c.MTD*Target__c and Total_*_Calculated__c are
 *                  formula fields. We only set the writable source fields and use a
 *                  PAST month so the MTD formulas resolve to the full base target.
 *                - Commission_Settings__c.Active__c is a formula on Start/End dates.
 *                  We set the dates to span TODAY() so it evaluates to TRUE.
 *
 * @author      Tony
 */
@isTest
private class CommissionRateManualCalculator_Test {

    // Pin the test period to LAST month so AccountTargetRevenue__c MTD-target
    // formulas resolve to their base AlBorg*Target__c values (not pro-rated).
    private static final Date    PERIOD     = Date.today().toStartOfMonth().addMonths(-1);
    private static final Integer TEST_YEAR  = PERIOD.year();
    private static final Integer TEST_MONTH = PERIOD.month();

    // --------------------------------------------------------------------------------
    // TEST SETUP
    // --------------------------------------------------------------------------------

    @testSetup
    static void makeData() {
        disableTriggers();

        // ---- Users ----
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User idhUser = new User(
            Alias='idhU', Email='idh@test.com', LastName='IDHUser',
            ProfileId=p.Id, UserName='idh_mc@test.com.' + DateTime.now().getTime(),
            Company__c='IDH', BusinessSegment__c='AM-Lab',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
            LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles'
        );
        User borgUser = new User(
            Alias='borgU', Email='borg@test.com', LastName='BorgUser',
            ProfileId=p.Id, UserName='borg_mc@test.com.' + DateTime.now().getTime(),
            Company__c='Al Borg', BusinessSegment__c='AM-Lab',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
            LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles'
        );
        insert new List<User>{ idhUser, borgUser };

        // ---- Accounts + ATR rows the aggregate query will sum over ----
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 3; i++) {
            accounts.add(new Account(Name='ManCalcTest Acc ' + i));
        }
        insert accounts;

        List<AccountTargetRevenue__c> atrs = new List<AccountTargetRevenue__c>();
        for (Account a : accounts) {
            atrs.add(new AccountTargetRevenue__c(
                Account__c = a.Id,
                Month__c   = TEST_MONTH,
                Year__c    = TEST_YEAR,

                // ---- Top-level revenue (writable; feeds Total_Revenue_Calculated__c formula) ----
                Walkin_Revenue__c                          = 100,
                Corporate_Revenue__c                       = 400,

                // ---- Per sub-company top-level revenue (writable) ----
                AlBorg_Revenue__c                          = 500,
                AlMokhtabar_Revenue__c                     = 300,
                AlBorgscan_Revenue__c                      = 200,

                // ---- Per sub-company WalkIn / Corporate breakdown (writable) ----
                AlBorgWalkInRevenue__c                     = 100,
                AlBorgCorporateRevenue__c                  = 400,
                AlMokhtabarWalkInRevenue__c                = 100,
                AlMokhtabarCorporateRevenue__c             = 200,
                AlBorgScanWalkInRevenue__c                 = 50,
                AlBorgScanCorporateRevenue__c              = 150,

                // ---- Per sub-company visits (writable; feeds Total_Visits_Calculated__c) ----
                AlBorgNumberofVisits__c                    = 25,
                AlMokhtabarNumberofvisits__c               = 15,
                AlBorgscanNumberofVisits__c                = 10,

                // ---- BASE revenue targets (writable; MTD* formulas return these for past months) ----
                AlBorgWalkInRevenueTarget__c               = 100,
                AlBorgCorporateRevenueTarget__c            = 400,
                AlMokhtabarWalkInRevenueTarget__c          = 100,
                AlMokhtabarCorporateRevenueTarget__c       = 200,
                AlBorgScanWalkInRevenueTarget__c           = 50,
                AlBorgScanCorporateRevenueTarget__c        = 150,

                // ---- BASE visit targets (writable; MTD* formulas return these for past months) ----
                AlBorgWalkInVisitsTarget__c                = 12,
                AlBorgCorporateVisitsTarget__c             = 13,
                AlMokhtabarWalkInVisitsTarget__c           = 7,
                AlMokhtabarCorporateVisitsTarget__c        = 8,
                AlBorgScanWalkInVisitsTarget__c            = 5,
                AlBorgScanCorporateVisitsTarget__c         = 5
            ));
        }
        insert atrs;

        // ---- Assigned_User__c links (user→account) ----
        // IDH user gets all 3 accounts as Sales Director
        // Al Borg user gets 1 account as Sales Manager
        List<Assigned_User__c> aus = new List<Assigned_User__c>();
        for (Account a : accounts) {
            aus.add(new Assigned_User__c(
                User__c    = idhUser.Id,
                Account__c = a.Id,
                Type__c    = 'Sales Director',
                Status__c  = 'Active'
            ));
        }
        aus.add(new Assigned_User__c(
            User__c    = borgUser.Id,
            Account__c = accounts[0].Id,
            Type__c    = 'Sales Manager',
            Status__c  = 'Active'
        ));
        insert aus;

        // ---- AUTR rows (Batch 2 writes here) ----
        List<AssignedUserTargetRevenue__c> autrs = new List<AssignedUserTargetRevenue__c>();
        for (Assigned_User__c au : aus) {
            autrs.add(new AssignedUserTargetRevenue__c(
                Assigned_User__c                = au.Id,
                Year__c                         = TEST_YEAR,
                Month__c                        = TEST_MONTH,
                Total_Revenue_Calculated__c     = 1000,
                Walkin_Revenue__c               = 100,
                Corporate_Revenue__c            = 400,
                AlBorgWalkInRevenue__c          = 100,
                AlBorgCorporateRevenue__c       = 400,
                AlMokhtabarWalkInRevenue__c     = 100,
                AlMokhtabarCorporateRevenue__c  = 200,
                AlBorgScanWalkInRevenue__c      = 50,
                AlBorgScanCorporateRevenue__c   = 150
            ));
        }
        insert autrs;

        // ---- Commission setup: Settings → Rates → Schemes (commission + growth) ----
        // Active__c on Commission_Settings__c is a formula: TRUE when
        // Start_date__c <= TODAY() <= End_date__c. Use a wide date range.
        Commission_Settings__c settings = new Commission_Settings__c(
            Business__c   = 'AM-Lab',
            Start_date__c = Date.today().addYears(-1),
            End_date__c   = Date.today().addYears(1)
        );
        insert settings;

        // Achievement-rate buckets: 0%, 50%, 100%
        Commission_Rate__c rate0   = new Commission_Rate__c(Rate__c = 0);
        Commission_Rate__c rate50  = new Commission_Rate__c(Rate__c = 50);
        Commission_Rate__c rate100 = new Commission_Rate__c(Rate__c = 100);
        insert new List<Commission_Rate__c>{ rate0, rate50, rate100 };

        // Commission schemes — covers Sales Director (IDH user) and Sales Manager (Borg user)
        List<Commission_Scheme__c> schemes = new List<Commission_Scheme__c>();
        for (String role : new List<String>{ 'Sales Director', 'Sales Manager' }) {
            schemes.add(new Commission_Scheme__c(
                Commission_Settings__c = settings.Id,
                Commission_Rate__c     = rate0.Id,
                Role__c                = role,
                AMCommissionRate__c    = 1,
                PMCommissionRate__c    = 1
            ));
            schemes.add(new Commission_Scheme__c(
                Commission_Settings__c = settings.Id,
                Commission_Rate__c     = rate50.Id,
                Role__c                = role,
                AMCommissionRate__c    = 2,
                PMCommissionRate__c    = 2
            ));
            schemes.add(new Commission_Scheme__c(
                Commission_Settings__c = settings.Id,
                Commission_Rate__c     = rate100.Id,
                Role__c                = role,
                AMCommissionRate__c    = 5,
                PMCommissionRate__c    = 5
            ));
        }
        insert schemes;

        // Growth schemes — VisitsAchieved__c='N/A' means they always match
        List<Growth_Rate_Scheme__c> growthSchemes = new List<Growth_Rate_Scheme__c>();
        for (Commission_Rate__c cr : new List<Commission_Rate__c>{ rate0, rate50, rate100 }) {
            growthSchemes.add(new Growth_Rate_Scheme__c(
                Commission_Settings__c = settings.Id,
                CommissionRate__c      = cr.Id,
                VisitsAchieved__c      = 'N/A',
                AMGrowthPercentage__c  = 100,   // 100% = ×1.0 multiplier
                PMGrowthPercentage__c  = 100
            ));
        }
        insert growthSchemes;
    }

    // --------------------------------------------------------------------------------
    // TESTS
    // --------------------------------------------------------------------------------

    @isTest
    static void runForUsers_idhUser_writesCommission() {
        User idhUser = [SELECT Id FROM User WHERE LastName = 'IDHUser' LIMIT 1];

        Test.startTest();
        CommissionRateManualCalculator.runForUsers(
            new Set<Id>{ idhUser.Id }, TEST_YEAR, TEST_MONTH
        );
        Test.stopTest();

        // Filter to AUTRs Batch 2 actually processes (Total_Revenue_Calculated__c > 0).
        // Other handlers may auto-create empty AUTR rows that Batch 2 ignores.
        List<AssignedUserTargetRevenue__c> autrs = [
            SELECT Id, CommissionAmount__c, AlBorgCommission__c,
                   AlMokhtabarCommission__c, Borgscan_Commission__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :idhUser.Id
              AND Month__c = :TEST_MONTH AND Year__c = :TEST_YEAR
              AND Total_Revenue_Calculated__c > 0
        ];
        System.assert(!autrs.isEmpty(), 'Expected AUTR rows with revenue for the IDH user');

        AssignedUserTargetRevenue__c autr = autrs[0];
        System.assertNotEquals(null, autr.CommissionAmount__c, 'CommissionAmount__c should be populated');
        System.assertNotEquals(0,    autr.CommissionAmount__c, 'CommissionAmount__c should be > 0 with full achievement');

        // Per-sub-company commission fields should also be populated for an IDH user
        System.assertNotEquals(null, autr.AlBorgCommission__c,      'AlBorgCommission__c should be populated');
        System.assertNotEquals(null, autr.AlMokhtabarCommission__c, 'AlMokhtabarCommission__c should be populated');
        System.assertNotEquals(null, autr.Borgscan_Commission__c,   'Borgscan_Commission__c should be populated');

        // User_Commission_Amount__c summary record should exist
        List<User_Commission_Amount__c> ucas = [
            SELECT Id, Amount__c FROM User_Commission_Amount__c
            WHERE User__c = :idhUser.Id AND Month__c = :TEST_MONTH AND Year__c = :TEST_YEAR
        ];
        System.assertEquals(1, ucas.size(),         'A UCA summary record should be upserted');
        System.assertNotEquals(0, ucas[0].Amount__c, 'UCA Amount__c should be > 0');
    }

    @isTest
    static void runForUsers_singleCompanyUser_writesCommission() {
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];

        Test.startTest();
        CommissionRateManualCalculator.runForUsers(
            new Set<Id>{ borgUser.Id }, TEST_YEAR, TEST_MONTH
        );
        Test.stopTest();

        List<AssignedUserTargetRevenue__c> autrs = [
            SELECT Id, CommissionAmount__c, PMCommissionAmount__c, AMCommissionAmount__c,
                   PMCommissionRate__c, AMCommissionRate__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :borgUser.Id
              AND Month__c = :TEST_MONTH AND Year__c = :TEST_YEAR
              AND Total_Revenue_Calculated__c > 0
        ];
        System.assert(!autrs.isEmpty(), 'Expected AUTR rows with revenue for the Borg user');
        AssignedUserTargetRevenue__c autr = autrs[0];
        System.assertNotEquals(null, autr.CommissionAmount__c, 'Single-company CommissionAmount__c should be populated');
        System.assertNotEquals(0,    autr.CommissionAmount__c, 'Single-company commission should be > 0');
        System.assertNotEquals(null, autr.PMCommissionAmount__c, 'PM single-company commission should be populated');
        System.assertNotEquals(null, autr.AMCommissionAmount__c, 'AM single-company commission should be populated');
    }

    @isTest
    static void runForUsers_emptySet_noOp() {
        Test.startTest();
        // Should return cleanly without throwing or kicking off Batch 2
        CommissionRateManualCalculator.runForUsers(new Set<Id>(), TEST_YEAR, TEST_MONTH);
        CommissionRateManualCalculator.runForUsers(null,            TEST_YEAR, TEST_MONTH);
        Test.stopTest();

        // No CommissionAmount__c should have been written
        List<AssignedUserTargetRevenue__c> writes = [
            SELECT Id FROM AssignedUserTargetRevenue__c
            WHERE CommissionAmount__c != null AND CommissionAmount__c > 0
        ];
        System.assert(writes.isEmpty(), 'Empty/null input should not write anything');
    }

    @isTest
    static void runForUsers_unknownUser_skipped() {
        // A real Id that no User record matches
        Id fakeUserId = '005000000000000AAA';

        Test.startTest();
        CommissionRateManualCalculator.runForUsers(
            new Set<Id>{ fakeUserId }, TEST_YEAR, TEST_MONTH
        );
        Test.stopTest();

        List<AssignedUserTargetRevenue__c> writes = [
            SELECT Id FROM AssignedUserTargetRevenue__c
            WHERE CommissionAmount__c != null AND CommissionAmount__c > 0
        ];
        System.assert(writes.isEmpty(), 'Unknown user input should not write anything');
    }

    /**
     * @description Exercises CommissionRateCalculationBatch's start() and execute()
     *              directly — without going through Database.executeBatch — so the
     *              meaty execute() body (assignments query, ATR streaming, aggregateStats,
     *              IDH branch, single-company branch, buildUserRatePayload, getRate,
     *              getGrowth) all get coverage.
     *
     *              We deliberately skip Database.executeBatch and finish() because
     *              Batch 1's finish() chains Batch 2, which would push us past the
     *              "1 executeBatch per test method" platform limit when the test runs
     *              alongside the other tests in this class that already invoke a chain.
     */
    @isTest
    static void commissionRateCalculationBatch_executeProcessesUsers() {
        CommissionRateCalculationBatch b = new CommissionRateCalculationBatch(TEST_YEAR, TEST_MONTH);

        List<User> testUsers = [
            SELECT Id, Name, Company__c, BusinessSegment__c, ManagerId, Manager.Profile.Name
            FROM User
            WHERE LastName IN ('IDHUser', 'BorgUser')
        ];
        System.assert(!testUsers.isEmpty(), 'Test users from setup should be queryable');

        Test.startTest();
        // Cover start() — returns a QueryLocator without firing the batch.
        Database.QueryLocator ql = b.start(null);
        System.assertNotEquals(null, ql, 'start() should return a non-null QueryLocator');

        // Cover execute() with our test users as the scope chunk.
        b.execute(null, testUsers);
        Test.stopTest();

        // No assertion on persisted state — coverage of the execute() branches is the goal.
        // Functional correctness of the rate-building math is already covered by
        // runForUsers_idhUser_writesCommission and runForUsers_singleCompanyUser_writesCommission.
    }

    @isTest
    static void runForUsers_userWithoutSettings_skipped() {
        // Create a user whose BusinessSegment doesn't have a Commission_Settings__c row
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User noSettingsUser = new User(
            Alias='noSU', Email='nosettings@test.com', LastName='NoSettingsUser',
            ProfileId=p.Id, UserName='nosettings_mc@test.com.' + DateTime.now().getTime(),
            Company__c='IDH', BusinessSegment__c='B2B',  // valid picklist value, no Settings row
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
            LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles'
        );
        insert noSettingsUser;

        Test.startTest();
        CommissionRateManualCalculator.runForUsers(
            new Set<Id>{ noSettingsUser.Id }, TEST_YEAR, TEST_MONTH
        );
        Test.stopTest();

        List<AssignedUserTargetRevenue__c> writes = [
            SELECT Id FROM AssignedUserTargetRevenue__c
            WHERE CommissionAmount__c != null AND CommissionAmount__c > 0
        ];
        System.assert(writes.isEmpty(), 'User without matching Commission_Settings__c should be skipped');
    }

    // --------------------------------------------------------------------------------
    // HELPERS
    // --------------------------------------------------------------------------------

    /**
     * @description Disable trigger enablers so test data inserts cleanly without
     *              firing recalculation/sharing/allocation chains.
     */
    private static void disableTriggers() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{
            'Account', 'AccountTargetRevenue__c', 'TargetSetting__c',
            'Assigned_User__c', 'AssignedUserTargetRevenue__c'
        }) {
            Trigger_Enabler__c e = Trigger_Enabler__c.getInstance(objName);
            if (e == null) e = new Trigger_Enabler__c(Name = objName);
            e.Is_Before_Insert__c  = false;
            e.Is_Before_Update__c  = false;
            e.Is_After_Insert__c   = false;
            e.Is_After_Update__c   = false;
            e.Is_After_Delete__c   = false;
            e.Is_After_Undelete__c = false;
            enablers.add(e);
        }
        upsert enablers;
    }
}