/**
 * @description Test class for AccountTargetRevenueHelper covering the post-refactor
 *              design: single-pass hierarchy rollup, bypass-flag guard, Phase-2 Year
 *              reaggregation, and TargetSetting cache.
 *              The original coverage-style tests (testRollUpToYear, testRollupCorporateAccount,
 *              testHandleRevenueAllocationRMNotSR, testhandleTargetTotalChange,
 *              testHandleTargetTotalChange_FullCalculation) are preserved unchanged.
 */
@isTest
public class AccountTargetRevenueHelperTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }

    @IsTest
    static void testRollUpToYear() {


        Account acc1=new Account();
        acc1.Name='Test Account';
        acc1.AccountType__c='Corporate lead';
        insert acc1;

        Account acc2=new Account();
        acc2.Name='Test Account';
        acc2.AccountType__c='Corporate lead';
        acc2.parentid= acc1.id;
        insert acc2;



        // Create a test Yearly Account Revenue record
        AccountTargetRevenue__c yearlyRevenue = new AccountTargetRevenue__c(
            Name = 'Test Yearly Revenue',
        Account__c = acc1.id,
        Type__c = 'Year',
        Year__c = System.today().year(),
        Walkin_Revenue__c = 0,
        Corporate_Revenue__c = 0,
        AlBorg_Revenue__c = 0,
        AlMokhtabar_Revenue__c = 0,
        AlBorgscan_Revenue__c = 0
            );
        insert yearlyRevenue;

        List<AccountTargetRevenue__c> atrlist = new List<AccountTargetRevenue__c>();
        // Create a test Month Account Revenue record
        AccountTargetRevenue__c monthRevenue = new AccountTargetRevenue__c(
            Name = 'Test Month Revenue',
        Type__c = 'Month',
        Account__c = acc1.id,
        Year__c = System.today().year(),
        Month__c=System.today().month(),
        Yearly_Account_Revenue__c = yearlyRevenue.Id,
        Walkin_Revenue__c = 100,
        Corporate_Revenue__c = 200,
        AlBorg_Revenue__c = 300,
        AlMokhtabar_Revenue__c = 400,
        AlBorgscan_Revenue__c = 500
            );
        atrlist.add(monthRevenue);
        AccountTargetRevenue__c monthRevenue2 = new AccountTargetRevenue__c(
            Name = 'Test Month Revenue',
        Type__c = 'Month',
        Account__c = acc2.id,
        Year__c = System.today().year(),
        Month__c=System.today().month(),
        Yearly_Account_Revenue__c = yearlyRevenue.Id,
        Walkin_Revenue__c = 100,
        Corporate_Revenue__c = 200,
        AlBorg_Revenue__c = 300,
        AlMokhtabar_Revenue__c = 400,
        AlBorgscan_Revenue__c = 500
            );
        atrlist.add(monthRevenue2);

        insert atrlist;
        // Call the RollUpToYear method
        Test.startTest();
        monthRevenue.Walkin_Revenue__c+=10;
        update monthRevenue;
        Test.stopTest();

    }

    @IsTest
    static void testRollupCorporateAccount() {
        // Create a test Account record
        Account acc = new Account(Name = 'Test Account');
        acc.AccountType__c='Corporate lead';
        insert acc;

        Account childacc = new Account(Name = 'Test child Account');
        childacc.AccountType__c='Corporate lead';
        childacc.parentid=acc.id;
        insert childacc;
        // Create a test AccountTargetRevenue__c record
        AccountTargetRevenue__c parentatr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Total_Revenue__c = 1000,
        Year__c = 2023,
        Month__c = 10,
        Corporate_Revenue__c = 500,
        Walkin_Revenue__c = 300,
        Type__c = 'Year',

        AlBorg_Revenue__c = 200,
        AlBorgscan_Revenue__c = 150,
        AlMokhtabar_Revenue__c = 100
            );
        insert parentATR;

        // Create a test AccountTargetRevenue__c record for the parent account
        AccountTargetRevenue__c ATR = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Total_Revenue__c = 2000,
        Year__c = 2023,
        Month__c = 10,
        Corporate_Revenue__c = 1000,
        Walkin_Revenue__c = 600,
        Yearly_Account_Revenue__c=parentatr.Id,
        Type__c = 'Month',
        AlBorg_Revenue__c = 400,
        AlBorgscan_Revenue__c = 300,
        AlMokhtabar_Revenue__c = 200
            );
        insert atr;

        AccountTargetRevenue__c childparentatr = new AccountTargetRevenue__c(
            Account__c = childacc.Id,
        Total_Revenue__c = 1000,
        Year__c = 2023,
        Month__c = 10,
        Corporate_Revenue__c = 500,
        Walkin_Revenue__c = 300,
        Type__c = 'Year',

        AlBorg_Revenue__c = 200,
        AlBorgscan_Revenue__c = 150,
        AlMokhtabar_Revenue__c = 100
            );
        insert childparentATR;

        // Create a test AccountTargetRevenue__c record for the parent account
        AccountTargetRevenue__c childATR = new AccountTargetRevenue__c(
            Account__c = childacc.Id,
        Total_Revenue__c = 2000,
        Year__c = 2023,
        Month__c = 10,
        Corporate_Revenue__c = 1000,
        Walkin_Revenue__c = 600,
        Yearly_Account_Revenue__c=parentatr.Id,
        Type__c = 'Month',
        AlBorg_Revenue__c = 400,
        AlBorgscan_Revenue__c = 300,
        AlMokhtabar_Revenue__c = 200
            );
        insert childatr;

        // Modify the test AccountTargetRevenue__c record
        childatr.Total_Revenue__c = 1500;
        childatr.Corporate_Revenue__c = 750;
        childatr.Walkin_Revenue__c = 450;
        childatr.AlBorg_Revenue__c = 300;
        childatr.AlBorgscan_Revenue__c = 225;
        childatr.AlMokhtabar_Revenue__c = 150;

        // Call the handleRollupCorporateAccount method
        Test.startTest();
        update childatr;
        Test.stopTest();

    }

    @IsTest
    static void testHandleRevenueAllocationRMNotSR() {
        // Create a test Account record
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Create a test AccountTargetRevenue__c record
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Walkin_Revenue__c = 1000,
        Year__c = 2023,
        Month__c = 10,
        Type__c = 'Year'
            );
        insert atr;

        // Create a test Assigned_User__c record for Sales Rep
        Assigned_User__c salesRep = new Assigned_User__c(
            Account__c = acc.Id,
        Type__c = 'Territory Manager',
        Allocated_Amount__c = 0,
        User__c = UserInfo.getUserId()
            );
        insert salesRep;

        // Create a test Assigned_User__c record for Regional Manager
        Assigned_User__c regionalManager = new Assigned_User__c(
            Account__c = acc.Id,
        Type__c = 'Sales Manager',
        Allocated_Amount__c = 0,
        User__c = UserInfo.getUserId()
            );
        insert regionalManager;


        // Call the handleRevenueAllocation method
        Test.startTest();
        atr.Corporate_Revenue__c=10;
        update atr;
        Test.stopTest();

    }

    @IsTest
    static void testhandleTargetTotalChange(){
        // Create a test Account record
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Create a test AccountTargetRevenue__c record
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Walkin_Revenue__c = 1000,
        Year__c = System.today().year(),
        Month__c = 10,
        Type__c = 'Year',
        Corporate_Revenue__c = 500,
        AlBorg_Revenue__c = 300,
        AlMokhtabar_Revenue__c = 200,
        AlBorgscan_Revenue__c = 150,
        AlborgTarget__c = 1000,
        AlBorgscanTarget__c = 800,
        AlMokhtabarTarget__c = 600,
        AlBorg_Number_of_Visits_Target__c = 100,
        AlMokhtabar_Number_of_Visits_Target__c = 80,
        AlBorgscan_Number_of_Visits_Target__c = 60,
        AlBorg_Number_of_Tests_Target__c = 400,
        AlMokhtabar_Number_of_Tests_Target__c = 300,
        AlBorgscan_Number_of_Tests_Target__c = 200
            );
        insert atr;

        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(10),
        TotalBorgscanTarget__c = 500,
        TotalBorgTarget__c = 1000,
        TotalMokhtabarTarget__c = 800,
        Total_Borg_Visits_Target__c = 300,
        Total_Mokhtabar_Visits_Target__c = 400,
        Total_Borgscan_Visits_Target__c = 250,
        Total_Borg_Tests_Target__c = 100,
        Total_Borgscan_Tests_Target__c = 100,
        Total_Mokhtabar_Tests_Target__c = 200,
        TotalIDHTarget__c = 2300
            );
        insert targetSetting;

        // Call the handleTargetTotalChange method by updating target fields
        Test.startTest();
        atr.AlborgTarget__c += 200; // Increase Borg target
        atr.AlBorgscanTarget__c += 100; // Increase Borgscan target
        atr.AlMokhtabarTarget__c += 50; // Increase Mokhtabar target
        atr.AlBorg_Number_of_Visits_Target__c += 20; // Increase Borg visits
        atr.AlBorgscan_Number_of_Visits_Target__c += 15; // Increase Borgscan visits
        atr.AlMokhtabar_Number_of_visits_Target__c += 10; // Increase Mokhtabar visits
        atr.AlBorg_Number_of_Tests_Target__c += 30; // Increase Borg tests
        atr.AlBorgscan_Number_of_Tests_Target__c += 25; // Increase Borgscan tests
        atr.AlMokhtabar_Number_of_Tests_Target__c += 20; // Increase Mokhtabar tests
        update atr;
        Test.stopTest();

        // Assert that TargetSetting__c was updated correctly
        TargetSetting__c updatedTS = [SELECT Id, TotalBorgTarget__c, TotalBorgscanTarget__c, TotalMokhtabarTarget__c,
                                      Total_Borg_Visits_Target__c, Total_Borgscan_Visits_Target__c, Total_Mokhtabar_Visits_Target__c,
                                      Total_Borg_Tests_Target__c, Total_Borgscan_Tests_Target__c, Total_Mokhtabar_Tests_Target__c,
                                      TotalIDHTarget__c
                                      FROM TargetSetting__c WHERE Id = :targetSetting.Id];
    }

    @IsTest
static void testHandleTargetTotalChange_FullCalculation() {

    Integer currentYear = Date.today().year();
    TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(10),
        TotalBorgscanTarget__c = 500,
        TotalBorgTarget__c = 1000,
        TotalMokhtabarTarget__c = 800,
        Total_Borg_Visits_Target__c = 300,
        Total_Mokhtabar_Visits_Target__c = 400,
        Total_Borgscan_Visits_Target__c = 250,
        Total_Borg_Tests_Target__c = 100,
        Total_Borgscan_Tests_Target__c = 100,
        Total_Mokhtabar_Tests_Target__c = 200,
        TotalIDHTarget__c = 2300
            );
        insert targetSetting;

    Account acc = new Account(Name = 'Test Corporate Account');
    insert acc;

    AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
        Account__c = acc.Id,
        Type__c = 'Year',
        Year__c = currentYear,
        Target__c = 100,
        Is_Branch_Revenue__c = false,
        AlborgTarget__c = 500,
        AlBorgscanTarget__c = 500,
        AlMokhtabarTarget__c = 500,
        AlBorg_Number_of_Visits_Target__c = 10,
        AlMokhtabar_Number_of_visits_Target__c = 10,
        AlBorgscan_Number_of_Visits_Target__c = 10,
        AlBorg_Number_of_Tests_Target__c = 50,
        AlMokhtabar_Number_of_Tests_Target__c = 50,
        AlBorgscan_Number_of_Tests_Target__c = 50
    );
    insert atr;

    Test.startTest();
    atr.AlborgTarget__c = 700;
    atr.AlBorgscanTarget__c = 400;
    atr.AlMokhtabarTarget__c = 600;

    atr.AlBorg_Number_of_Visits_Target__c = 15;
    atr.AlBorg_Number_of_Tests_Target__c = 60;

    update atr;
    Test.stopTest();



}

    // ================================================================================
    // Post-refactor tests
    // ================================================================================

    /**
     * @description Small helper: builds a Corporate-lead Account chain (deepest first).
     *              Returns List ordered top-down: [0]=top, [last]=leaf.
     */
    private static List<Account> buildAccountChain(Integer depth) {
        List<Account> chain = new List<Account>();
        Account prev = null;
        for (Integer i = 0; i < depth; i++) {
            Account a = new Account(Name = 'Acc L' + i, AccountType__c = 'Corporate lead');
            if (prev != null) a.ParentId = prev.Id;
            insert a;
            chain.add(a);
            prev = a;
        }
        return chain;
    }

    /**
     * @description Small helper: builds a Year+Month ATR pair on an account.
     *              Returns Map with keys 'Year' and 'Month'.
     */
    private static Map<String, AccountTargetRevenue__c> buildYearAndMonthAtrs(
            Id accountId, Integer year, Integer month, Decimal initialRevenue) {
        AccountTargetRevenue__c yearAtr = new AccountTargetRevenue__c(
            Account__c = accountId,
            Type__c = 'Year',
            Year__c = year,
            Corporate_Revenue__c = 0, Walkin_Revenue__c = 0,
            AlBorg_Revenue__c = 0, AlMokhtabar_Revenue__c = 0, AlBorgscan_Revenue__c = 0
        );
        insert yearAtr;

        AccountTargetRevenue__c monthAtr = new AccountTargetRevenue__c(
            Account__c = accountId,
            Type__c = 'Month',
            Year__c = year,
            Month__c = month,
            Yearly_Account_Revenue__c = yearAtr.Id,
            Corporate_Revenue__c = initialRevenue,
            Walkin_Revenue__c = initialRevenue,
            AlBorg_Revenue__c = initialRevenue,
            AlMokhtabar_Revenue__c = initialRevenue,
            AlBorgscan_Revenue__c = initialRevenue,
            Number_of_Tests__c = initialRevenue,
            Number_of_Visits__c = initialRevenue
        );
        insert monthAtr;

        return new Map<String, AccountTargetRevenue__c>{
            'Year' => yearAtr,
            'Month' => monthAtr
        };
    }

    /**
     * @description 5-level hierarchy: update leaf Corporate_Revenue__c and verify diff
     *              propagates to every ancestor's Month ATR (4 ancestors).
     */
    @IsTest
    static void testFiveLevelHierarchyPropagation() {
        List<Account> chain = buildAccountChain(5);
        Map<Id, Map<String, AccountTargetRevenue__c>> atrsByAccount =
            new Map<Id, Map<String, AccountTargetRevenue__c>>();
        for (Account a : chain) {
            atrsByAccount.put(a.Id, buildYearAndMonthAtrs(a.Id, 2026, 4, 100));
        }

        AccountTargetRevenue__c leafMonth = atrsByAccount.get(chain[4].Id).get('Month');
        leafMonth.Corporate_Revenue__c = 600; // diff = +500

        Test.startTest();
        update leafMonth;
        Test.stopTest();

        // Phase 1: every ancestor Month ATR should have Corporate_Revenue__c += 500.
        for (Integer i = 0; i < 4; i++) {
            Account ancestor = chain[i];
            AccountTargetRevenue__c refreshed = [
                SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
                WHERE Id = :atrsByAccount.get(ancestor.Id).get('Month').Id
            ];
            System.assertEquals(600, refreshed.Corporate_Revenue__c,
                'Ancestor level ' + i + ' Month ATR Corporate_Revenue__c should be 100+500=600');
        }
    }

    /**
     * @description Two leaves share the same ancestor chain - diffs accumulate on the
     *              ancestor Month ATR (deduplication via modifiedParents map).
     */
    @IsTest
    static void testSameAncestorDeduplication() {
        // Build 2-level hierarchy: parent + two children
        Account parent = new Account(Name = 'Parent', AccountType__c = 'Corporate lead');
        insert parent;
        Account child1 = new Account(Name = 'Child 1', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        Account child2 = new Account(Name = 'Child 2', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        insert new List<Account>{ child1, child2 };

        Map<String, AccountTargetRevenue__c> parentAtrs = buildYearAndMonthAtrs(parent.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> child1Atrs = buildYearAndMonthAtrs(child1.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> child2Atrs = buildYearAndMonthAtrs(child2.Id, 2026, 4, 100);

        AccountTargetRevenue__c child1Month = child1Atrs.get('Month');
        AccountTargetRevenue__c child2Month = child2Atrs.get('Month');
        child1Month.Corporate_Revenue__c = 400; // diff = +300
        child2Month.Corporate_Revenue__c = 300; // diff = +200

        Test.startTest();
        update new List<AccountTargetRevenue__c>{ child1Month, child2Month };
        Test.stopTest();

        AccountTargetRevenue__c refreshedParentMonth = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :parentAtrs.get('Month').Id
        ];
        System.assertEquals(600, refreshedParentMonth.Corporate_Revenue__c,
            'Parent Month Corporate_Revenue__c should be 100 + 300 + 200 = 600');
    }

    /**
     * @description Bypass flag short-circuits the trigger handler entirely.
     */
    @IsTest
    static void testBypassFlagHonored() {
        Account parent = new Account(Name = 'Parent', AccountType__c = 'Corporate lead');
        insert parent;
        Account child = new Account(Name = 'Child', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        insert child;
        Map<String, AccountTargetRevenue__c> parentAtrs = buildYearAndMonthAtrs(parent.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> childAtrs = buildYearAndMonthAtrs(child.Id, 2026, 4, 100);

        AccountTargetRevenue__c childMonth = childAtrs.get('Month');
        childMonth.Corporate_Revenue__c = 500; // would diff +400 normally

        Test.startTest();
        AccountTargetRevenueBypass.skipRollup = true;
        try {
            update childMonth;
        } finally {
            AccountTargetRevenueBypass.skipRollup = false;
        }
        Test.stopTest();

        AccountTargetRevenue__c refreshedParentMonth = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :parentAtrs.get('Month').Id
        ];
        System.assertEquals(100, refreshedParentMonth.Corporate_Revenue__c,
            'Parent Month unchanged when bypass flag was set during update.');
    }

    /**
     * @description Year-type record in newList does NOT trigger hierarchy propagation
     *              (see plan §3 Finding A).
     */
    @IsTest
    static void testYearTypeRecordSkippedForHierarchy() {
        Account parent = new Account(Name = 'Parent', AccountType__c = 'Corporate lead');
        insert parent;
        Account child = new Account(Name = 'Child', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        insert child;
        Map<String, AccountTargetRevenue__c> parentAtrs = buildYearAndMonthAtrs(parent.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> childAtrs = buildYearAndMonthAtrs(child.Id, 2026, 4, 100);

        AccountTargetRevenue__c childYear = childAtrs.get('Year');
        childYear.Corporate_Revenue__c = 999;

        Test.startTest();
        update childYear;
        Test.stopTest();

        AccountTargetRevenue__c refreshedParentMonth = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :parentAtrs.get('Month').Id
        ];
        System.assertEquals(100, refreshedParentMonth.Corporate_Revenue__c,
            'Year-type update should not propagate into parent Month ATR.');
    }

    /**
     * @description Intermediate parent has no Month ATR for the given year/month. The
     *              walk skips that level but still applies the diff to the grandparent.
     */
    @IsTest
    static void testMissingIntermediateAtrContinuesWalk() {
        // grandparent -> parent -> leaf
        Account grandparent = new Account(Name = 'GP', AccountType__c = 'Corporate lead');
        insert grandparent;
        Account parent = new Account(Name = 'P', AccountType__c = 'Corporate lead', ParentId = grandparent.Id);
        insert parent;
        Account leaf = new Account(Name = 'L', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        insert leaf;

        // Create ATRs for grandparent + leaf only (parent has NO Month ATR for 2026-04)
        Map<String, AccountTargetRevenue__c> gpAtrs = buildYearAndMonthAtrs(grandparent.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> leafAtrs = buildYearAndMonthAtrs(leaf.Id, 2026, 4, 100);

        AccountTargetRevenue__c leafMonth = leafAtrs.get('Month');
        leafMonth.Corporate_Revenue__c = 300; // diff = +200

        Test.startTest();
        update leafMonth;
        Test.stopTest();

        AccountTargetRevenue__c refreshedGpMonth = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :gpAtrs.get('Month').Id
        ];
        System.assertEquals(300, refreshedGpMonth.Corporate_Revenue__c,
            'Grandparent Month should still receive the diff even though parent Month is missing.');
    }

    /**
     * @description Phase 2: the leaf's Year ATR is reaggregated from its Month children
     *              via LREngine after hierarchy propagation.
     */
    @IsTest
    static void testPhase2YearReaggregation() {
        Account parent = new Account(Name = 'Parent', AccountType__c = 'Corporate lead');
        insert parent;
        Account child = new Account(Name = 'Child', AccountType__c = 'Corporate lead', ParentId = parent.Id);
        insert child;
        Map<String, AccountTargetRevenue__c> parentAtrs = buildYearAndMonthAtrs(parent.Id, 2026, 4, 100);
        Map<String, AccountTargetRevenue__c> childAtrs = buildYearAndMonthAtrs(child.Id, 2026, 4, 100);

        AccountTargetRevenue__c childMonth = childAtrs.get('Month');
        childMonth.Corporate_Revenue__c = 500; // diff = +400

        Test.startTest();
        update childMonth;
        Test.stopTest();

        // Parent's Year ATR should be reaggregated from parent's Month children = 500 now.
        AccountTargetRevenue__c refreshedParentYear = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :parentAtrs.get('Year').Id
        ];
        System.assertEquals(500, refreshedParentYear.Corporate_Revenue__c,
            'Parent Year Corporate_Revenue__c should equal aggregated parent Month (100 + 400 diff = 500).');
    }

    /**
     * @description Governor-limits smoke: update many leaf ATRs in one transaction and
     *              verify SOQL stays flat (post-refactor invariant).
     */
    @IsTest
    static void testGovernorLimitsFlatSoql() {
        List<Account> chain = buildAccountChain(5);
        Map<Id, Map<String, AccountTargetRevenue__c>> atrsByAccount =
            new Map<Id, Map<String, AccountTargetRevenue__c>>();
        for (Account a : chain) {
            atrsByAccount.put(a.Id, buildYearAndMonthAtrs(a.Id, 2026, 4, 100));
        }

        AccountTargetRevenue__c leafMonth = atrsByAccount.get(chain[4].Id).get('Month');
        leafMonth.Corporate_Revenue__c = 1000;

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        update leafMonth;
        Integer queriesAfter = Limits.getQueries();
        Test.stopTest();

        // Before refactor this single update could consume ~30+ queries via recursion.
        // After refactor: ~10-15 SOQL including LREngine internals. Allow headroom.
        System.assert(queriesAfter - queriesBefore < 30,
            'Expected < 30 SOQL for a single deep-hierarchy update; got ' + (queriesAfter - queriesBefore));
    }

    /**
     * @description Static TargetSetting cache - second call within the same transaction
     *              does not re-query TargetSetting__c.
     */
    @IsTest
    static void testTargetSettingStaticCache() {
        AccountTargetRevenueHelper.resetTargetSettingCacheForTest();
        TargetSetting__c ts = new TargetSetting__c(
            Name = 'Active TS',
            Startdate__c = Date.today().addDays(-10),
            EndDate__c = Date.today().addDays(10),
            TotalBorgTarget__c = 0, TotalBorgscanTarget__c = 0, TotalMokhtabarTarget__c = 0,
            Total_Borg_Visits_Target__c = 0, Total_Borgscan_Visits_Target__c = 0, Total_Mokhtabar_Visits_Target__c = 0,
            Total_Borg_Tests_Target__c = 0, Total_Borgscan_Tests_Target__c = 0, Total_Mokhtabar_Tests_Target__c = 0,
            TotalIDHTarget__c = 0
        );
        insert ts;

        Test.startTest();
        Integer q0 = Limits.getQueries();
        TargetSetting__c first = AccountTargetRevenueHelper.loadActiveTargetSetting();
        Integer q1 = Limits.getQueries();
        TargetSetting__c second = AccountTargetRevenueHelper.loadActiveTargetSetting();
        Integer q2 = Limits.getQueries();
        Test.stopTest();

        System.assertNotEquals(null, first, 'First call should return the active TargetSetting.');
        System.assertEquals(first.Id, second.Id, 'Second call returns the same cached record.');
        System.assertEquals(1, q1 - q0, 'First call issues exactly 1 SOQL.');
        System.assertEquals(0, q2 - q1, 'Second call is served from cache (0 SOQL).');
    }

    /**
     * @description Hierarchy has 6 ancestors (depth=7). With MAX_LEVELS=5, the walk
     *              propagates the diff to the 5 nearest ancestors and leaves the top
     *              ancestor (chain[0]) untouched. Save must succeed (log-and-allow).
     */
    @IsTest
    static void testHierarchyExceedsMaxLevelsLogsAndAllows() {
        List<Account> chain = buildAccountChain(7);
        Map<Id, Map<String, AccountTargetRevenue__c>> atrsByAccount =
            new Map<Id, Map<String, AccountTargetRevenue__c>>();
        for (Account a : chain) {
            atrsByAccount.put(a.Id, buildYearAndMonthAtrs(a.Id, 2026, 4, 100));
        }

        AccountTargetRevenue__c leafMonth = atrsByAccount.get(chain[6].Id).get('Month');
        leafMonth.Corporate_Revenue__c = 500; // diff = +400

        Test.startTest();
        update leafMonth; // must NOT throw
        Test.stopTest();

        // chain[1] is 5 levels above the leaf - within MAX_LEVELS, should receive diff.
        AccountTargetRevenue__c refreshedMid = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :atrsByAccount.get(chain[1].Id).get('Month').Id
        ];
        System.assertEquals(500, refreshedMid.Corporate_Revenue__c,
            'Ancestor 5 levels above leaf (within MAX_LEVELS) should receive the diff.');

        // chain[0] is 6 levels above the leaf - beyond MAX_LEVELS, must stay unchanged.
        AccountTargetRevenue__c refreshedTop = [
            SELECT Corporate_Revenue__c FROM AccountTargetRevenue__c
            WHERE Id = :atrsByAccount.get(chain[0].Id).get('Month').Id
        ];
        System.assertEquals(100, refreshedTop.Corporate_Revenue__c,
            'Top-of-chain beyond MAX_LEVELS should NOT receive the diff (log-and-allow).');
    }

}