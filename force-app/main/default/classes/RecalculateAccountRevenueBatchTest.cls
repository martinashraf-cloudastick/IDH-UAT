/**
 * Tests RecalculateAccountRevenueBatch — the authoritative ATR recompute that heals drift in
 * AccountTargetRevenue__c by re-deriving each monthly bucket from the currently-Allocated,
 * exclusion-aware opportunities for that account / year / month.
 */
@isTest
private class RecalculateAccountRevenueBatchTest {

    private static Id lmsRecordTypeId =
        Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
    private static Id branchRecordTypeId =
        Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();

    @TestSetup
    static void setup() {
        // AccountTrigger NPEs if Trigger_Enabler__c.getValues('Account') is null
        TestDataFactory.createCustomSettings(false);
    }

    /**
     * Builds a Doctor/Branch/Company trio plus an ALREADY-ALLOCATED LMS Visit opportunity
     * (2 Type-1 @ 100 + 1 Type-3 @ 300, finalValue 500) so the recompute has live data to read.
     * @param allocationStatus value for Revenue_Allocated__c
     * @return the inserted Opportunity (Doctor__c/Branch__c/Company__c/VisitDate__c populated)
     */
    private static Opportunity buildOpp(String allocationStatus) {
        Account doctor  = new Account(Name = 'Doc', Accounttype__c = 'Dr Lead');
        Account branch  = new Account(Name = 'Br',  RecordtypeId = branchRecordTypeId);
        Account company = new Account(Name = 'Co',  Accounttype__c = 'Corporate lead');
        insert new List<Account>{ doctor, branch, company };

        Opportunity opp = new Opportunity(
            RecordTypeId = lmsRecordTypeId,
            Name = 'Test Visit',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            visitDate__c = Date.today(),
            Visit_Id__c = 'VT-RC-001',
            finalValue__c = 500,
            Revenue_Allocated__c = allocationStatus,
            Accounts_Mapped__c = 'Yes',
            Revenue_Type__c = 'Walk-in',
            companyId__c = '10',
            AccountId = doctor.Id,
            Doctor__c = doctor.Id,
            Branch__c = branch.Id,
            Company__c = company.Id
        );
        insert opp;

        Id standardPBId = Test.getStandardPricebookId();
        update new Pricebook2(Id = standardPBId, IsActive = true);

        List<OpportunityLineItem> olis = new List<OpportunityLineItem>();
        List<Product2> type1Products = TestDataFactory.createProductsWithType(2, '1');
        List<Product2> type3Products = TestDataFactory.createProductsWithType(1, '3');
        List<PricebookEntry> pbes = new List<PricebookEntry>();
        for (Product2 p : type1Products) {
            pbes.add(new PricebookEntry(Pricebook2Id = standardPBId, Product2Id = p.Id, UnitPrice = 100, IsActive = true));
        }
        for (Product2 p : type3Products) {
            pbes.add(new PricebookEntry(Pricebook2Id = standardPBId, Product2Id = p.Id, UnitPrice = 300, IsActive = true));
        }
        insert pbes;
        for (Integer i = 0; i < 2; i++) {
            olis.add(new OpportunityLineItem(
                OpportunityId = opp.Id, PricebookEntryId = pbes[i].Id,
                Quantity = 1, UnitPrice = 100, final_Value__c = 100, Allocation_Status__c = 'Allocated'
            ));
        }
        olis.add(new OpportunityLineItem(
            OpportunityId = opp.Id, PricebookEntryId = pbes[2].Id,
            Quantity = 1, UnitPrice = 300, final_Value__c = 300, Allocation_Status__c = 'Excluded'
        ));
        insert olis;
        return opp;
    }

    /**
     * Inserts a Type='Month' ATR record pre-loaded with INFLATED (drifted) values so the test
     * can prove the recompute resets and re-derives them.
     * @param accountId account the ATR belongs to
     * @param visitDate drives Year__c / Month__c
     * @return the inserted ATR record id
     */
    private static Id inflatedMonthlyAtr(Id accountId, Date visitDate) {
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Name = 'Drifted',
            Account__c = accountId,
            Type__c = 'Month',
            Year__c = visitDate.year(),
            Month__c = visitDate.month(),
            Total_Revenue__c = 9999,
            Walkin_Revenue__c = 9999,
            Number_of_Visits__c = 50,
            Number_of_Tests__c = 50,
            TotalWalkInVisits__c = 50,
            TotalWalkInTests__c = 50,
            AlMokhtabar_Revenue__c = 9999,
            AlMokhtabarNumberofvisits__c = 50,
            AlMokhtabarNumberofTests__c = 50,
            AlMokhtabarWalkInRevenue__c = 9999,
            AlMokhtabarWalkInVisits__c = 50,
            AlMokhtabarWalkInTests__c = 50
        );
        insert atr;
        return atr.Id;
    }

    private static AccountTargetRevenue__c reloadAtr(Id atrId) {
        return [
            SELECT Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c,
                   Walkin_Revenue__c, TotalWalkInVisits__c, TotalWalkInTests__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarNumberofvisits__c, AlMokhtabarNumberofTests__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c
            FROM AccountTargetRevenue__c WHERE Id = :atrId
        ];
    }

    @isTest
    static void shouldHealDriftedBuckets_WhenAllocatedOppsExist() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        Opportunity opp = buildOpp('Allocated');
        Id doctorAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());

        Test.startTest();
        Database.executeBatch(new RecalculateAccountRevenueBatch(), 200);
        Test.stopTest();

        // finalValue 500 minus one Type-3 @ 300 = 200 revenue; 2 non-excluded tests; 1 visit.
        AccountTargetRevenue__c atr = reloadAtr(doctorAtrId);
        Assert.areEqual(200, atr.Total_Revenue__c,           'Total revenue must be re-derived, not the inflated 9999');
        Assert.areEqual(200, atr.Walkin_Revenue__c,          'Walk-in revenue re-derived');
        Assert.areEqual(200, atr.AlMokhtabarWalkInRevenue__c,'Al Mokhtabar walk-in bucket re-derived (the drifted bucket)');
        Assert.areEqual(1,   atr.Number_of_Visits__c,        'Visit count reset to live value');
        Assert.areEqual(2,   atr.Number_of_Tests__c,         'Tests = sum of Quantity for non-excluded OLIs');
        Assert.areEqual(1,   atr.AlMokhtabarWalkInVisits__c, 'Company walk-in visit count reset to live value');
    }

    @isTest
    static void shouldZeroBuckets_WhenNoAllocatedOpps() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        // Opp exists but is NOT allocated — recompute must ignore it entirely.
        Opportunity opp = buildOpp('Not Allocated');
        Id doctorAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());

        Test.startTest();
        Database.executeBatch(new RecalculateAccountRevenueBatch(), 200);
        Test.stopTest();

        AccountTargetRevenue__c atr = reloadAtr(doctorAtrId);
        Assert.areEqual(0, atr.Total_Revenue__c,            'Unallocated opps must not contribute');
        Assert.areEqual(0, atr.AlMokhtabarWalkInRevenue__c, 'Drifted bucket must be zeroed when no allocated opps');
        Assert.areEqual(0, atr.Number_of_Visits__c,         'Visit count zeroed');
    }

    @isTest
    static void shouldRecompute_WhenYearFilterConstructorUsed() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        Opportunity opp = buildOpp('Allocated');
        Id doctorAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());

        Test.startTest();
        Database.executeBatch(new RecalculateAccountRevenueBatch(Date.today().year()), 200);
        Test.stopTest();

        Assert.areEqual(200, reloadAtr(doctorAtrId).Total_Revenue__c,
            'Year-filtered recompute must heal the current-year ATR record');
    }

    @isTest
    static void shouldRecompute_WhenYearMonthFilterConstructorUsed() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        Opportunity opp = buildOpp('Allocated');
        Id doctorAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());

        Test.startTest();
        Database.executeBatch(
            new RecalculateAccountRevenueBatch(Date.today().year(), Date.today().month()), 200);
        Test.stopTest();

        Assert.areEqual(200, reloadAtr(doctorAtrId).Total_Revenue__c,
            'Year+month-filtered recompute must heal the targeted ATR record');
    }

    @isTest
    static void shouldRecomputeYearParent_WhenMonthHealed() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        Opportunity opp = buildOpp('Allocated');

        // Year parent + linked month, both seeded with inflated/garbage values
        AccountTargetRevenue__c yearRec = new AccountTargetRevenue__c(
            Name = '2099', Account__c = opp.Doctor__c, Type__c = 'Year',
            Year__c = Date.today().year(),
            Total_Revenue__c = 7777, Walkin_Revenue__c = 7777, AlMokhtabarWalkInRevenue__c = 7777
        );
        insert yearRec;
        Id monthAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());
        update new AccountTargetRevenue__c(Id = monthAtrId, Yearly_Account_Revenue__c = yearRec.Id);

        Test.startTest();
        Database.executeBatch(new RecalculateAccountRevenueBatch(), 200);
        Test.stopTest();

        // Month healed to the live 200, and the Year parent re-summed to its children (also 200).
        Assert.areEqual(200, reloadAtr(monthAtrId).Total_Revenue__c,
            'month record healed to live opp value');
        AccountTargetRevenue__c yr = [
            SELECT Total_Revenue__c, Walkin_Revenue__c, AlMokhtabarWalkInRevenue__c
            FROM AccountTargetRevenue__c WHERE Id = :yearRec.Id
        ];
        Assert.areEqual(200, yr.Total_Revenue__c,            'Year parent re-summed from child months, not the inflated 7777');
        Assert.areEqual(200, yr.AlMokhtabarWalkInRevenue__c, 'Year company bucket re-summed from months');
    }

    @isTest
    static void shouldSkipOversizedAccount_LeavingStoredValueUntouched() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(AllocationExclusionService.Flow.ACCOUNT, new Set<String>{'3'});

        // One allocated opp; force the guard to treat the account as oversized by setting the
        // threshold to 0 so any positive opp count trips it.
        Opportunity opp = buildOpp('Allocated');
        Id doctorAtrId = inflatedMonthlyAtr(opp.Doctor__c, Date.today());
        RecalculateAccountRevenueBatch.maxOppsPerAccountMonth = 0;

        Test.startTest();
        Database.executeBatch(new RecalculateAccountRevenueBatch(), 200);
        Test.stopTest();

        // Skipped — the inflated 9999 must remain untouched (not reset, not recomputed).
        AccountTargetRevenue__c atr = reloadAtr(doctorAtrId);
        Assert.areEqual(9999, atr.Total_Revenue__c,
            'oversized account must be skipped, leaving its stored ATR untouched');
        Assert.areEqual(9999, atr.AlMokhtabarWalkInRevenue__c,
            'oversized account bucket left as-is');
    }

    @isTest
    static void shouldThrow_WhenMonthFilterOutOfRange() {
        Test.startTest();
        try {
            new RecalculateAccountRevenueBatch(2026, 13);
            Assert.fail('Expected BatchFilterException for month 13');
        } catch (RecalculateAccountRevenueBatch.BatchFilterException e) {
            Assert.isTrue(e.getMessage().contains('Month must be between 1 and 12'),
                'Exception message should explain the valid month range');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrow_WhenYearNullWithMonthFilter() {
        Test.startTest();
        try {
            new RecalculateAccountRevenueBatch(null, 5);
            Assert.fail('Expected BatchFilterException when year is null');
        } catch (RecalculateAccountRevenueBatch.BatchFilterException e) {
            Assert.isTrue(e.getMessage().contains('Year is required'),
                'Exception message should require a year alongside the month');
        }
        Test.stopTest();
    }
}