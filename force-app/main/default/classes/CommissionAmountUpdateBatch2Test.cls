@isTest
private class CommissionAmountUpdateBatch2Test {
    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{'Account', 'AccountTargetRevenue__c', 'TargetSetting__c','Assigned_User__c'}) {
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
    static void disableAUTRAfterUpdate() {
        Trigger_Enabler__c e = Trigger_Enabler__c.getInstance('AssignedUserTargetRevenue__c');
        if (e == null) e = new Trigger_Enabler__c(Name = 'AssignedUserTargetRevenue__c');
        e.Is_After_Update__c = false;
        upsert e;
    }
    
    @TestSetup
    static void makeData() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();
        
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];
        
        User idhUser = new User(
            Alias = 'idhU', Email='idh@test.com', LastName='IDHUser',
        ProfileId = p.Id, UserName='idh_comm@test.com.' + DateTime.now().getTime(),
        Company__c = 'IDH', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
        LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles'
            );
        
        User borgUser = new User(
            Alias = 'borgU', Email='borg@test.com', LastName='BorgUser',
        ProfileId = p.Id, UserName='borg_comm@test.com.' + DateTime.now().getTime(),
        Company__c = 'Al Borg', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US',
        LocaleSidKey='en_US', TimeZoneSidKey='America/Los_Angeles'
            );
        insert new List<User>{idhUser, borgUser};
        
        Account acc = new Account(Name = 'Commission Test Acc');
        insert acc;
        
        Assigned_User__c auIdh = new Assigned_User__c(User__c = idhUser.Id, Account__c = acc.Id);
        Assigned_User__c auSingle = new Assigned_User__c(User__c = borgUser.Id, Account__c = acc.Id);
        insert new List<Assigned_User__c>{auIdh, auSingle};
        
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        
        List<AssignedUserTargetRevenue__c> autrs = new List<AssignedUserTargetRevenue__c>();
        
        autrs.add(new AssignedUserTargetRevenue__c(
            Assigned_User__c = auIdh.Id,
        Year__c = yr, Month__c = mn,
        Total_Revenue_Calculated__c = 3000,
        Walkin_Revenue__c = 1500, Corporate_Revenue__c = 1500,
        AlBorgWalkInRevenue__c = 500, AlBorgCorporateRevenue__c = 500,
        AlMokhtabarWalkInRevenue__c = 500, AlMokhtabarCorporateRevenue__c = 500,
        AlBorgScanWalkInRevenue__c = 500, AlBorgScanCorporateRevenue__c = 500
            ));
        
        autrs.add(new AssignedUserTargetRevenue__c(
            Assigned_User__c = auSingle.Id,
        Year__c = yr, Month__c = mn,
        Total_Revenue_Calculated__c = 1000,
        Walkin_Revenue__c = 500,
        Corporate_Revenue__c = 500,
        AlBorgWalkInRevenue__c = 500,
        AlBorgCorporateRevenue__c = 500,
        AlBorgWalkInRevenueTarget__c = 400,
        AlBorgCorporateRevenueTarget__c = 500,
        AlBorgWalkInVisits__c = 80,
        AlBorgWalkInVisitsTarget__c = 100,
        AlBorgCorporateVisits__c = 3,
        AlBorgCorporateVisitsTarget__c = 5
            ));
        insert autrs;
    }
    
    @isTest
    static void testIDHAndSingleCompanyCalculations() {
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        User idhUser = [SELECT Id FROM User WHERE LastName = 'IDHUser' LIMIT 1];
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];
        
        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>();
        
        UserRatePayload idhPayload = new UserRatePayload();
        idhPayload.pmRateAlBorg = 0.01; idhPayload.amRateAlBorg = 0.02;
        idhPayload.growthAMAlBorg = 1.0; idhPayload.growthPMAlBorg = 1.0;
        idhPayload.pmRateAlMokhtabar = 0.01; idhPayload.amRateAlMokhtabar = 0.02;
        idhPayload.growthAMAlMokhtabar = 1.0; idhPayload.growthPMAlMokhtabar = 1.0;
        idhPayload.pmRateBorgscan = 0.01; idhPayload.amRateBorgscan = 0.02;
        idhPayload.growthAMBorgscan = 1.0; idhPayload.growthPMBorgscan = 1.0;
        rateMap.put(idhUser.Id, idhPayload);
        
        UserRatePayload singlePayload = new UserRatePayload();
        singlePayload.pmRateSingle = 0.05;
        singlePayload.amRateSingle = 0.05;
        singlePayload.growthAMSingle = 1.0;
        singlePayload.growthPMSingle = 1.0;
        singlePayload.achSingle = 100;
        singlePayload.visAchSingle = 100;
        rateMap.put(borgUser.Id, singlePayload);
        
        Map<String, Commission_Settings__c> settingsMap = new Map<String, Commission_Settings__c>();
        
        Test.startTest();
        CommissionAmountUpdateBatch2 batch = new CommissionAmountUpdateBatch2(yr, mn, rateMap, settingsMap);
        Database.executeBatch(batch);
        Test.stopTest();
        
        
        AssignedUserTargetRevenue__c idhResult = [SELECT CommissionAmount__c, CommissionAmount2__c, AlBorgCommission__c 
                                                  FROM AssignedUserTargetRevenue__c 
                                                  WHERE Assigned_User__r.User__c = :idhUser.Id LIMIT 1];
        System.assert(idhResult != null, 'IDH result should exist');
        System.assertEquals(idhResult.CommissionAmount__c, idhResult.CommissionAmount2__c,
            'IDH CommissionAmount2__c should mirror CommissionAmount__c');
        
        AssignedUserTargetRevenue__c singleResult = [SELECT CommissionAmount__c, PMCommissionAmount__c 
                                                     FROM AssignedUserTargetRevenue__c 
                                                     WHERE Assigned_User__r.User__c = :borgUser.Id LIMIT 1];
        
        System.assert(singleResult != null, 'Single company result should exist');
    }
    
    @isTest
    static void testAggregationUpdateExisting() {
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        
        insert new User_Commission_Amount__c(
            User__c = borgUser.Id,
        Month__c = mn,
        Year__c = yr,
        Amount__c = 999,
        Name = 'Pre-Existing Summary'
            );
        
        UserRatePayload p = new UserRatePayload();
        p.pmRateSingle = 0.1; p.amRateSingle = 0.1; p.growthAMSingle = 1.0; p.growthPMSingle = 1.0;
        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>{ borgUser.Id => p };
        
        Test.startTest();
        CommissionAmountUpdateBatch2 batch = new CommissionAmountUpdateBatch2(yr, mn, rateMap, new Map<String, Commission_Settings__c>());
        Database.executeBatch(batch);
        Test.stopTest();
        
        User_Commission_Amount__c updated = [SELECT Amount__c FROM User_Commission_Amount__c WHERE User__c = :borgUser.Id];
        System.assertNotEquals(999, updated.Amount__c, 'The existing summary record should have been updated with new values');
    }
    
    @isTest
    static void testRateGrowthAchievementWrittenAsPercent() {
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();

        UserRatePayload p = new UserRatePayload();
        p.pmRateSingle    = 0.05;   // 5%
        p.amRateSingle    = 0.10;   // 10%
        p.growthAMSingle  = 1.10;   // 110%
        p.growthPMSingle  = 1.00;   // 100%
        p.achSingle       = 0.75;   // 75%
        p.visAchSingle    = 0.50;   // 50%
        p.achWalkSingle   = 0.60;   // 60%
        p.achCorpSingle   = 0.85;   // 85%
        p.visAchWalkSingle = 0.40;  // 40%
        p.visAchCorpSingle = 0.90;  // 90%
        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>{ borgUser.Id => p };

        Test.startTest();
        Database.executeBatch(new CommissionAmountUpdateBatch2(
            yr, mn, rateMap, new Map<String, Commission_Settings__c>()
            ));
        Test.stopTest();

        AssignedUserTargetRevenue__c r = [
            SELECT WalkInTargetAchievedRate__c, CorporateTargetAchievedRate__c,
                   WalkInVisitAchievedRate__c, CorporatevisitAchievedRate__c,
                   TargetAchievedrate__c, VisitsAchievedRate__c,
                   CommissionRate__c, CommissionRate2__c, CommissionAmount__c, CommissionAmount2__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :borgUser.Id
              AND Walkin_Revenue__c > 0
            LIMIT 1
        ];

        System.assertEquals(60, r.WalkInTargetAchievedRate__c,
            'WalkIn target achieved should be written as percent (60), not fraction (0.60)');
        System.assertEquals(85, r.CorporateTargetAchievedRate__c,
            'Corporate target achieved should be written as percent (85), not fraction (0.85)');
        System.assertEquals(40, r.WalkInVisitAchievedRate__c,
            'WalkIn visit achieved should be written as percent (40), not fraction (0.40)');
        System.assertEquals(90, r.CorporatevisitAchievedRate__c,
            'Corporate visit achieved should be written as percent (90), not fraction (0.90)');

        System.assertEquals(10, r.CommissionRate__c,
            'CommissionRate__c mirrors AM rate as percent (10)');
        System.assertEquals(10, r.CommissionRate2__c,
            'CommissionRate2__c should match CommissionRate__c');
        System.assertEquals(80, r.CommissionAmount__c,
            'CommissionAmount: 500*0.05*1 + 500*0.10*1.1 = 80');
        System.assertEquals(80, r.CommissionAmount2__c,
            'CommissionAmount2__c should match CommissionAmount__c');
    }

    @isTest
    static void testIDHWalkInCorporateAchievedWrittenAsPercent() {
        User idhUser = [SELECT Id FROM User WHERE LastName = 'IDHUser' LIMIT 1];
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();

        UserRatePayload p = new UserRatePayload();
        p.pmRateAlBorg      = 0.01; p.amRateAlBorg      = 0.02;
        p.pmRateAlMokhtabar = 0.01; p.amRateAlMokhtabar = 0.02;
        p.pmRateBorgscan    = 0.01; p.amRateBorgscan    = 0.02;
        p.growthAMAlBorg      = 1.0; p.growthPMAlBorg      = 1.0;
        p.growthAMAlMokhtabar = 1.0; p.growthPMAlMokhtabar = 1.0;
        p.growthAMBorgscan    = 1.0; p.growthPMBorgscan    = 1.0;

        // Distinct values per sub-company × per side so a swapped field write fails the assertion
        p.achWalkAlBorg      = 0.10; p.achCorpAlBorg      = 0.15;
        p.achWalkAlMokhtabar = 0.20; p.achCorpAlMokhtabar = 0.25;
        p.achWalkBorgscan    = 0.30; p.achCorpBorgscan    = 0.35;

        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>{ idhUser.Id => p };

        Test.startTest();
        Database.executeBatch(new CommissionAmountUpdateBatch2(
            yr, mn, rateMap, new Map<String, Commission_Settings__c>()
            ));
        Test.stopTest();

        AssignedUserTargetRevenue__c r = [
            SELECT AlBorgWalkInTargetAchieved__c,        AlBorgCorporateTargetAchieved__c,
                   AlMokhtabarWalkInTargetAchieved__c,   AlMokhtabarCorporateTargetAchieved__c,
                   BorgscanWalkInTargetAchieved__c,      BorgscanCorporateTargetAchieved__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :idhUser.Id
              AND AlBorgWalkInRevenue__c > 0
            LIMIT 1
        ];

        System.assertEquals(10, r.AlBorgWalkInTargetAchieved__c,         'Al Borg WalkIn achieved should be 10 (0.10 × 100)');
        System.assertEquals(15, r.AlBorgCorporateTargetAchieved__c,      'Al Borg Corporate achieved should be 15 (0.15 × 100)');
        System.assertEquals(20, r.AlMokhtabarWalkInTargetAchieved__c,    'Al Mokhtabar WalkIn achieved should be 20 (0.20 × 100)');
        System.assertEquals(25, r.AlMokhtabarCorporateTargetAchieved__c, 'Al Mokhtabar Corporate achieved should be 25 (0.25 × 100)');
        System.assertEquals(30, r.BorgscanWalkInTargetAchieved__c,       'Borgscan WalkIn achieved should be 30 (0.30 × 100)');
        System.assertEquals(35, r.BorgscanCorporateTargetAchieved__c,    'Borgscan Corporate achieved should be 35 (0.35 × 100)');
    }

    @isTest
    static void testPerAccountAchievementRates2Written() {
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();

        UserRatePayload p = new UserRatePayload();
        p.pmRateSingle   = 0.05;
        p.amRateSingle   = 0.10;
        p.growthAMSingle = 1.0;
        p.growthPMSingle = 1.0;
        p.achSingle      = 0.99;
        p.visAchSingle   = 0.99;
        p.achWalkSingle  = 0.99;
        p.achCorpSingle  = 0.99;
        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>{ borgUser.Id => p };

        Test.startTest();
        Database.executeBatch(new CommissionAmountUpdateBatch2(
            yr, mn, rateMap, new Map<String, Commission_Settings__c>()
        ));
        Test.stopTest();

        AssignedUserTargetRevenue__c r = [
            SELECT TargetAchievedrate2__c, WalkInTargetAchievedRate2__c, WalkInVisitAchievedRate2__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :borgUser.Id
              AND AlBorgWalkInRevenueTarget__c = 400
            LIMIT 1
        ];

        // walkInRev=500, walkInTgt=400 → WalkInTargetAchievedRate2 = 500/400 * 100 = 125
        System.assertEquals(125, r.WalkInTargetAchievedRate2__c,
            'WalkIn per-account achievement should be 125% (500 rev / 400 tgt)');

        // totalRev=1000, totalTgt=900 (400+500) → TargetAchievedrate2 = 1000/900 * 100 ≈ 111.11
        Decimal expectedTotal = (1000.0 / 900.0) * 100;
        System.assert(
            Math.abs(r.TargetAchievedrate2__c - expectedTotal) < 0.01,
            'Overall per-account achievement should be ~111.11% (1000 / 900)'
        );

        // walkInVis=80, walkInVisTgt=100 → WalkInVisitAchievedRate2 = 80/100 * 100 = 80
        System.assertEquals(80, r.WalkInVisitAchievedRate2__c,
            'WalkIn visit per-account achievement should be 80% (80 visits / 100 target)');
    }

    @isTest
    static void testPerAccountCompanyFields2Written() {
        User borgUser = [SELECT Id FROM User WHERE LastName = 'BorgUser' LIMIT 1];
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();

        UserRatePayload p = new UserRatePayload();
        p.pmRateSingle   = 0.05;
        p.amRateSingle   = 0.10;
        p.growthAMSingle = 1.0;
        p.growthPMSingle = 1.0;
        p.achSingle      = 0.99;
        p.visAchSingle   = 0.99;
        p.achWalkSingle  = 0.99;
        p.achCorpSingle  = 0.99;
        Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>{ borgUser.Id => p };

        Test.startTest();
        Database.executeBatch(new CommissionAmountUpdateBatch2(
            yr, mn, rateMap, new Map<String, Commission_Settings__c>()
        ));
        Test.stopTest();

        // makeData: AlBorgWalkInRevenue__c=500, AlBorgCorporateRevenue__c=500
        //           AlBorgWalkInRevenueTarget__c=400, AlBorgCorporateRevenueTarget__c=500
        //           AlBorgWalkInVisits__c=80, AlBorgWalkInVisitsTarget__c=100
        //           AlBorgCorporateVisits__c=3, AlBorgCorporateVisitsTarget__c=5
        AssignedUserTargetRevenue__c autr = [
            SELECT AlBorgTargetAchieved2__c,
                   AlBorgWalkInTargetAchieved2__c,
                   AlBorgCorporateTargetAchieved2__c,
                   AlBorgVisitAchieved2__c,
                   CorporateTargetAchievedRate2__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__c = :borgUser.Id
              AND AlBorgWalkInRevenueTarget__c = 400
            LIMIT 1
        ];

        System.assertNotEquals(null, autr.AlBorgTargetAchieved2__c,
            'AlBorgTargetAchieved2__c should be populated');
        System.assertNotEquals(null, autr.AlBorgWalkInTargetAchieved2__c,
            'AlBorgWalkInTargetAchieved2__c should be populated');
        System.assertNotEquals(null, autr.AlBorgCorporateTargetAchieved2__c,
            'AlBorgCorporateTargetAchieved2__c should be populated');
        System.assertNotEquals(null, autr.AlBorgVisitAchieved2__c,
            'AlBorgVisitAchieved2__c should be populated');
        System.assertNotEquals(null, autr.CorporateTargetAchievedRate2__c,
            'CorporateTargetAchievedRate2__c should be populated');
    }
}