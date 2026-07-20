/**
 * Locks down the channel-aware rate selection introduced when AM rate switched
 * from total achievement to corporate achievement and PM rate switched from
 * total achievement to walk-in achievement. Calls buildUserRatePayload directly
 * (it's public) so the assertions land on the rate-selection algorithm without
 * the batch / DML overhead.
 */
@isTest
private class CommissionRateCalculationBatch2Test {
    
    private static final String ROLE = 'Sales Rep';
    
    @testSetup
    static void seed() {
        TestDataFactory.createCustomSettings(true);
        // Three commission-rate thresholds (90 / 95 / 100) and one growth threshold (100).
        Commission_Rate__c r90  = new Commission_Rate__c(Name = '90%',  Rate__c = 90);
        Commission_Rate__c r95  = new Commission_Rate__c(Name = '95%',  Rate__c = 95);
        Commission_Rate__c r100 = new Commission_Rate__c(Name = '100%', Rate__c = 100);
        insert new List<Commission_Rate__c>{ r90, r95, r100 };
        
        // Active commission settings for the AM business segment.
        // Active__c is a formula field on Commission_Settings__c
        // (AND(Start_date__c <= TODAY(), End_date__c >= TODAY())) — these dates
        // make it evaluate to true automatically.
        Commission_Settings__c cs = new Commission_Settings__c(
            Name = 'AM-2026', Business__c = 'AM',
        Start_date__c = Date.today() - 10, End_date__c = Date.today() + 365
            );
        insert cs;
        
        // Three commission schemes for role Sales Rep with distinct AM/PM rates per tier.
        insert new List<Commission_Scheme__c>{
            new Commission_Scheme__c(Commission_Settings__c = cs.Id, Role__c = ROLE,
            AMCommissionRate__c = 20, PMCommissionRate__c = 32, Commission_Rate__c = r100.Id),
            new Commission_Scheme__c(Commission_Settings__c = cs.Id, Role__c = ROLE,
            AMCommissionRate__c = 17.5, PMCommissionRate__c = 28, Commission_Rate__c = r95.Id),
            new Commission_Scheme__c(Commission_Settings__c = cs.Id, Role__c = ROLE,
            AMCommissionRate__c = 15, PMCommissionRate__c = 24, Commission_Rate__c = r90.Id)
        };
        
        // One growth scheme (visit-sensitive) with threshold 100, growth 110.
        insert new Growth_Rate_Scheme__c(
            Commission_Settings__c = cs.Id,
        CommissionRate__c      = r100.Id,
        VisitsAchieved__c      = 'Yes',
        AMGrowthPercentage__c  = 110, PMGrowthPercentage__c = 110
            );
    }
    
    @isTest
    /**create Manually by Tony */
    private static void RunBatchNormally() {
        list<user> usersToInsert = new list<user>();
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        
        User u = new User(
            Alias = 'crcv', Email = 'crcv@test.com', LastName = 'CRCVTest',
        ProfileId = p.Id,
        UserName = 'crcv_e3' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'Al Borg', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles',IsActive=true
            );
        usersToInsert.add(u);
        
        User u2 = new User(
            Alias = 'crcv', Email = 'crcv@test.com', LastName = 'CRCVTest',
        ProfileId = p.Id,
        UserName = 'crcv_2' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'IDH', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles',IsActive=true
            );
        usersToInsert.add(u2);
        
        insert usersToInsert;
        
        Account acc = new Account(Name = 'Commission Test Acc');
        insert acc;
        
        Assigned_User__c auIdh = new Assigned_User__c(User__c = u2.Id, Account__c = acc.Id);
        Assigned_User__c auSingle = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert new List<Assigned_User__c>{auIdh, auSingle};
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        Test.startTest();
        CommissionRateCalculationBatch2 b = new CommissionRateCalculationBatch2(yr, mn);
        // Scope must cover every active user in the org so the test framework
        // processes start()'s iterable in a single execute() chunk. Otherwise
        // the runtime treats each chunk as a separate executeBatch call and
        // throws "No more than one executeBatch can be called from within a
        // test method" on orgs with more than 200 active users (e.g. prod).
        Database.executeBatch(b, 2000);
        Test.stopTest();
    }
    
    /** Builds a non-IDH user (Al Borg) with explicit corp/walk-in revenue + targets. */
    private static UserRatePayload buildPayloadFor(Decimal corpRev, Decimal corpTgt,
    Decimal walkRev, Decimal walkTgt) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'crct', Email = 'crct@test.com', LastName = 'CRCTTest',
        ProfileId = p.Id,
        UserName = 'crct_' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'Al Borg', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles'
            );
        insert u;
        
        CommissionRateCalculationBatch2.UserPerformanceStats stats =
            new CommissionRateCalculationBatch2.UserPerformanceStats();
        stats.totalCorpRevenue   = corpRev;
        stats.totalCorpTarget    = corpTgt;
        stats.totalWalkinRevenue = walkRev;
        stats.totalWalkinTarget  = walkTgt;
        // Realistic non-zero totals so the empty-target guard does not fire.
        stats.totalRevenue       = corpRev + walkRev;
        stats.totalTarget        = corpTgt + walkTgt;
        stats.totalVisits        = 100;
        stats.totalVisitsTarget  = 100;
        
        Commission_Settings__c cs = [
            SELECT Id, Business__c,
                (SELECT Id, Role__c, AMCommissionRate__c, PMCommissionRate__c,
                        Commission_Rate__r.Rate__c
                 FROM Commission_Schemes__r
                 ORDER BY Commission_Rate__r.Rate__c DESC),
                (SELECT Id, AMGrowthPercentage__c, PMGrowthPercentage__c,
                        VisitsAchieved__c, CommissionRate__r.Rate__c
                 FROM Growth_Rate_Schemes__r
                 ORDER BY CommissionRate__r.Rate__c DESC)
            FROM Commission_Settings__c
            WHERE Business__c = 'AM'
            LIMIT 1
        ];
        
        CommissionRateCalculationBatch2 b = new CommissionRateCalculationBatch2(
            Date.today().year(), Date.today().month()
            );
        return b.buildUserRatePayload(u, stats, cs, ROLE);
    }
    
    private static UserRatePayload buildPayloadForWithVisits(
        Decimal corpRev, Decimal corpTgt,
    Decimal walkRev, Decimal walkTgt,
    Decimal corpVisits, Decimal corpVisitTgt,
    Decimal walkVisits, Decimal walkVisitTgt
    ) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'crcv', Email = 'crcv@test.com', LastName = 'CRCVTest',
        ProfileId = p.Id,
        UserName = 'crcv_' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'Al Borg', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles'
            );
        insert u;
        
        CommissionRateCalculationBatch2.UserPerformanceStats stats =
            new CommissionRateCalculationBatch2.UserPerformanceStats();
        stats.totalCorpRevenue   = corpRev;
        stats.totalCorpTarget    = corpTgt;
        stats.totalWalkinRevenue = walkRev;
        stats.totalWalkinTarget  = walkTgt;
        stats.totalRevenue       = corpRev + walkRev;
        stats.totalTarget        = corpTgt + walkTgt;
        stats.totalCorpVisits    = corpVisits;
        stats.totalCorpVisitsTarget = corpVisitTgt;
        stats.totalWalkinVisits  = walkVisits;
        stats.totalWalkinVisitsTarget = walkVisitTgt;
        stats.totalVisits        = corpVisits + walkVisits;
        stats.totalVisitsTarget  = corpVisitTgt + walkVisitTgt;
        
        Commission_Settings__c cs = [
            SELECT Id, Business__c,
                (SELECT Id, Role__c, AMCommissionRate__c, PMCommissionRate__c,
                        Commission_Rate__r.Rate__c
                 FROM Commission_Schemes__r
                 ORDER BY Commission_Rate__r.Rate__c DESC),
                (SELECT Id, AMGrowthPercentage__c, PMGrowthPercentage__c,
                        VisitsAchieved__c, CommissionRate__r.Rate__c
                 FROM Growth_Rate_Schemes__r
                 ORDER BY CommissionRate__r.Rate__c DESC)
            FROM Commission_Settings__c
            WHERE Business__c = 'AM'
            LIMIT 1
        ];
        
        CommissionRateCalculationBatch2 b = new CommissionRateCalculationBatch2(
            Date.today().year(), Date.today().month()
            );
        b.companySettingsMap.put('Al Borg', 0.90);
        return b.buildUserRatePayload(u, stats, cs, ROLE);
    }
    
    @isTest
    static void singleCompany_growthUsesMatchingChannelVisitAchievement() {
        UserRatePayload p = buildPayloadForWithVisits(
            110, 100,
        110, 100,
        150, 100,
        40, 100
            );
        
        System.assertEquals(1.10, p.growthAMSingle,
        'AM growth should qualify because corporate visits are 150/100 and threshold is 90%.');
        System.assertEquals(0, p.growthPMSingle,
        'PM growth should not qualify because walk-in visits are 40/100 even though total visits are above 90%.');
        System.assertEquals(1.50, p.visAchCorpSingle,
        'Corporate visit achievement should be stored on the payload as a ratio.');
        System.assertEquals(0.40, p.visAchWalkSingle,
        'Walk-in visit achievement should be stored on the payload as a ratio.');
    }
    
    @isTest
    static void singleCompany_bothChannelsAtTopTier_picksTopRateBothSides() {
        // corp ach 110%, walk-in ach 110% → both clear the 100% threshold → top scheme
        UserRatePayload p = buildPayloadFor(110, 100, 110, 100);
        
        // Stored values: 20 / 100 = 0.20 for AM, 32 / 100 = 0.32 for PM
        System.assertEquals(0.20, p.amRateSingle,
        'Corp ach 110% should pick the top AM tier (20%), stored as 0.20');
        System.assertEquals(0.32, p.pmRateSingle,
        'WalkIn ach 110% should pick the top PM tier (32%), stored as 0.32');
        System.assertEquals(1.10, p.achCorpSingle,  'achCorpSingle stamped on payload');
        System.assertEquals(1.10, p.achWalkSingle,  'achWalkSingle stamped on payload');
    }
    
    @isTest
    static void singleCompany_corpTopTier_walkInBelowLowest_amTopPmZero() {
        // corp ach 110% → top AM tier; walk-in ach 80% → no PM tier matches → 0
        UserRatePayload p = buildPayloadFor(110, 100, 80, 100);
        
        System.assertEquals(0.20, p.amRateSingle,
        'Corp ach 110% should pick top AM tier (20%)');
        System.assertEquals(0, p.pmRateSingle,
        'WalkIn ach 80% is below the lowest 90% tier — PM rate must be 0 (regression: was incorrectly inheriting corp tier)');
    }
    
    @isTest
    static void singleCompany_bothChannelsBelowLowest_bothRatesZero() {
        // corp ach 50%, walk-in ach 80% → no scheme matches either → both 0
        UserRatePayload p = buildPayloadFor(50, 100, 80, 100);
        
        System.assertEquals(0, p.amRateSingle, 'AM rate must be 0 when corp ach is below lowest tier');
        System.assertEquals(0, p.pmRateSingle, 'PM rate must be 0 when walk-in ach is below lowest tier');
    }
    
    @isTest
    static void singleCompany_corpTargetZero_walkInTargetExists_walkInPmRateStillComputed() {
        // corp target = 0 → safeDiv(corpRev, 0) = 0 → AM rate 0; walk-in target exists
        // and ach is 110% → PM rate top tier. Verifies the empty-target guard does not
        // skip the user when only one channel target is missing.
        UserRatePayload p = buildPayloadFor(50000, 0, 110, 100);
        
        System.assertEquals(0, p.amRateSingle,
        'Corp target 0 should drive AM rate to 0 via safeDiv (no scheme matches threshold > 0)');
        System.assertEquals(0.32, p.pmRateSingle,
        'WalkIn ach 110% should still pick top PM tier even when corp target is missing');
    }
    
    private static UserRatePayload buildIDHPayloadFor(
        Decimal mokhCorpRev, Decimal mokhCorpTgt,
    Decimal mokhWalkRev, Decimal mokhWalkTgt) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'crcti', Email = 'crcti@test.com', LastName = 'IDHCRCTTest',
        ProfileId = p.Id,
        UserName = 'crcti_' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'IDH', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles'
            );
        insert u;
        
        CommissionRateCalculationBatch2.UserPerformanceStats stats =
            new CommissionRateCalculationBatch2.UserPerformanceStats();
        // Populate Al Mokhtabar splits; leave Al Borg / Borgscan at zeroes.
        stats.corpRevByCompany.put('Al Mokhtabar',   mokhCorpRev);
        stats.corpTgtByCompany.put('Al Mokhtabar',   mokhCorpTgt);
        stats.walkinRevByCompany.put('Al Mokhtabar', mokhWalkRev);
        stats.walkinTgtByCompany.put('Al Mokhtabar', mokhWalkTgt);
        stats.revByCompany.put('Al Mokhtabar',       mokhCorpRev + mokhWalkRev);
        stats.tgtByCompany.put('Al Mokhtabar',       mokhCorpTgt + mokhWalkTgt);
        stats.visByCompany.put('Al Mokhtabar',       100);
        stats.visTgtByCompany.put('Al Mokhtabar',    100);
        
        Commission_Settings__c cs = [
            SELECT Id, Business__c,
                (SELECT Id, Role__c, AMCommissionRate__c, PMCommissionRate__c,
                        Commission_Rate__r.Rate__c
                 FROM Commission_Schemes__r ORDER BY Commission_Rate__r.Rate__c DESC),
                (SELECT Id, AMGrowthPercentage__c, PMGrowthPercentage__c,
                        VisitsAchieved__c, CommissionRate__r.Rate__c
                 FROM Growth_Rate_Schemes__r ORDER BY CommissionRate__r.Rate__c DESC)
            FROM Commission_Settings__c
            WHERE Business__c = 'AM'
            LIMIT 1
        ];
        
        CommissionRateCalculationBatch2 b = new CommissionRateCalculationBatch2(
            Date.today().year(), Date.today().month()
            );
        return b.buildUserRatePayload(u, stats, cs, ROLE);
    }
    
    private static UserRatePayload buildIDHPayloadForWithMokhtabarVisits(
        Decimal mokhCorpRev, Decimal mokhCorpTgt,
    Decimal mokhWalkRev, Decimal mokhWalkTgt,
    Decimal mokhCorpVisits, Decimal mokhCorpVisitTgt,
    Decimal mokhWalkVisits, Decimal mokhWalkVisitTgt
    ) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'crivt', Email = 'crivt@test.com', LastName = 'IDHCRIVTTest',
        ProfileId = p.Id,
        UserName = 'crivt_' + DateTime.now().getTime() + '@test.com.invalid',
        Company__c = 'IDH', BusinessSegment__c = 'AM',
        EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles'
            );
        insert u;
        
        CommissionRateCalculationBatch2.UserPerformanceStats stats =
            new CommissionRateCalculationBatch2.UserPerformanceStats();
        stats.corpRevByCompany.put('Al Mokhtabar',   mokhCorpRev);
        stats.corpTgtByCompany.put('Al Mokhtabar',   mokhCorpTgt);
        stats.walkinRevByCompany.put('Al Mokhtabar', mokhWalkRev);
        stats.walkinTgtByCompany.put('Al Mokhtabar', mokhWalkTgt);
        stats.revByCompany.put('Al Mokhtabar',       mokhCorpRev + mokhWalkRev);
        stats.tgtByCompany.put('Al Mokhtabar',       mokhCorpTgt + mokhWalkTgt);
        stats.corpVisByCompany.put('Al Mokhtabar',   mokhCorpVisits);
        stats.corpVisTgtByCompany.put('Al Mokhtabar', mokhCorpVisitTgt);
        stats.walkinVisByCompany.put('Al Mokhtabar', mokhWalkVisits);
        stats.walkinVisTgtByCompany.put('Al Mokhtabar', mokhWalkVisitTgt);
        stats.visByCompany.put('Al Mokhtabar',       mokhCorpVisits + mokhWalkVisits);
        stats.visTgtByCompany.put('Al Mokhtabar',    mokhCorpVisitTgt + mokhWalkVisitTgt);
        
        Commission_Settings__c cs = [
            SELECT Id, Business__c,
                (SELECT Id, Role__c, AMCommissionRate__c, PMCommissionRate__c,
                        Commission_Rate__r.Rate__c
                 FROM Commission_Schemes__r ORDER BY Commission_Rate__r.Rate__c DESC),
                (SELECT Id, AMGrowthPercentage__c, PMGrowthPercentage__c,
                        VisitsAchieved__c, CommissionRate__r.Rate__c
                 FROM Growth_Rate_Schemes__r ORDER BY CommissionRate__r.Rate__c DESC)
            FROM Commission_Settings__c
            WHERE Business__c = 'AM'
            LIMIT 1
        ];
        
        CommissionRateCalculationBatch2 b = new CommissionRateCalculationBatch2(
            Date.today().year(), Date.today().month()
            );
        b.companySettingsMap.put('Al Mokhtabar', 0.90);
        return b.buildUserRatePayload(u, stats, cs, ROLE);
    }
    
    @isTest
    static void idh_alMokhtabar_growthUsesMatchingChannelVisitAchievement() {
        UserRatePayload p = buildIDHPayloadForWithMokhtabarVisits(
            110, 100,
        110, 100,
        150, 100,
        40, 100
            );
        
        System.assertEquals(1.10, p.growthAMAlMokhtabar,
        'Al Mokhtabar AM growth should qualify from corporate visits.');
        System.assertEquals(0, p.growthPMAlMokhtabar,
        'Al Mokhtabar PM growth should not qualify when walk-in visits miss the threshold.');
        System.assertEquals(1.50, p.visAchCorpAlMokhtabar,
        'Al Mokhtabar corporate visit achievement should be stored on the payload.');
        System.assertEquals(0.40, p.visAchWalkAlMokhtabar,
        'Al Mokhtabar walk-in visit achievement should be stored on the payload.');
    }
    
    @isTest
    static void idh_alMokhtabar_bothChannelsAtTopTier_picksTopRateBothSides() {
        UserRatePayload p = buildIDHPayloadFor(110, 100, 110, 100);
        
        System.assertEquals(0.20, p.amRateAlMokhtabar,
        'Al Mokhtabar corp ach 110% should pick top AM tier');
        System.assertEquals(0.32, p.pmRateAlMokhtabar,
        'Al Mokhtabar walkIn ach 110% should pick top PM tier');
        System.assertEquals(1.10, p.achCorpAlMokhtabar, 'achCorpAlMokhtabar stamped on payload');
        System.assertEquals(1.10, p.achWalkAlMokhtabar, 'achWalkAlMokhtabar stamped on payload');
    }
    
    @isTest
    static void idh_alMokhtabar_corpTopTier_walkInBelowLowest_amTopPmZero() {
        UserRatePayload p = buildIDHPayloadFor(110, 100, 80, 100);
        
        System.assertEquals(0.20, p.amRateAlMokhtabar,
        'Al Mokhtabar corp ach 110% picks top AM tier');
        System.assertEquals(0, p.pmRateAlMokhtabar,
        'Al Mokhtabar walkIn ach 80% is below the lowest tier — PM rate must be 0');
    }
    
    @isTest
    static void idh_alMokhtabar_corpTargetZero_walkInTargetExists_walkInPmRateStillComputed() {
        UserRatePayload p = buildIDHPayloadFor(50000, 0, 110, 100);
        
        System.assertEquals(0, p.amRateAlMokhtabar,
        'Corp target 0 drives AM rate to 0 via safeDiv on the IDH branch too');
        System.assertEquals(0.32, p.pmRateAlMokhtabar,
        'WalkIn ach 110% still picks top PM tier when corp target is missing');
    }
}