@IsTest
private class CK_WalkInAchievedRateBatchTest {

    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{ 'Account', 'AccountTargetRevenue__c', 'TargetSetting__c', 'Assigned_User__c' }) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c  = false;
            enablers.add(enabler);
        }
        upsert enablers;
    }

    static void disableAUTRAfterUpdate() {
        Trigger_Enabler__c e = Trigger_Enabler__c.getInstance('AssignedUserTargetRevenue__c');
        if (e == null) {
            e = new Trigger_Enabler__c(Name = 'AssignedUserTargetRevenue__c');
        }
        e.Is_After_Update__c = false;
        upsert e;
    }

    static Assigned_User__c createWalkInTestData() {
        CK_BatchJobSettingService.clearTestScope();
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User testUser = new User(
            Alias             = 'walkU',
            Email             = 'walktest@test.com',
            LastName          = 'WalkInUser',
            ProfileId         = p.Id,
            UserName          = 'walkin_rate@test.com.' + DateTime.now().getTime(),
            Company__c        = 'IDH',
            EmailEncodingKey  = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            TimeZoneSidKey    = 'America/Los_Angeles'
        );
        insert testUser;

        Account acc = new Account(Name = 'WalkIn Test Account');
        insert acc;

        Assigned_User__c au = new Assigned_User__c(
            User__c    = testUser.Id,
            Account__c = acc.Id
        );
        insert au;

        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c             = au.Id,
                Year__c                      = yr,
                Month__c                     = mn,
                Total_Revenue_Calculated__c  = 600,
                Walkin_Revenue__c            = 600,
                Corporate_Revenue__c         = 0,
                AlBorgWalkInRevenueTarget__c = 1000
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c                  = au.Id,
                Year__c                           = yr,
                Month__c                          = mn,
                Total_Revenue_Calculated__c       = 400,
                Walkin_Revenue__c                 = 400,
                Corporate_Revenue__c              = 0,
                AlMokhtabarWalkInRevenueTarget__c = 500
            )
        };
        return au;
    }

    @IsTest(SeeAllData=true)
    static void testBatchJobSettingService_ReadsDeployedMetadata() {
        CK_BatchJobSettingService.clearTestScope();
        CK_BatchJobSettingService.AssignedUserScope scope =
            CK_BatchJobSettingService.resolveAssignedUserScope(
                CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH
            );
        System.assertEquals(true, scope.active);
        System.assertEquals(true, scope.processAll);
        System.assertEquals(true, scope.runnable);
        System.assertEquals(
            200,
            CK_BatchJobSettingService.getBatchSize(CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH)
        );
    }

    @IsTest
    static void testBatchJobSettingService_AllScopeBranches() {
        Assigned_User__c au = createWalkInTestData();
        String settingName = CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH;

        System.assertEquals(
            true,
            CK_BatchJobSettingService.buildScope(true, true, true, null, settingName).runnable
        );
        System.assertEquals(
            au.User__c,
            CK_BatchJobSettingService.buildScope(true, true, false, au.User__c, settingName).userId
        );
        System.assertEquals(
            false,
            CK_BatchJobSettingService.buildScope(true, false, true, null, settingName).runnable
        );
        System.assertEquals(
            false,
            CK_BatchJobSettingService.buildScope(true, true, false, null, settingName).runnable
        );
    }

    @IsTest
    static void testWalkInRateCalculated() {
        Assigned_User__c au = createWalkInTestData();

        Test.startTest();
        Integer batchSize = CK_BatchJobSettingService.getBatchSize(
            CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH
        );
        Database.executeBatch(
            new CK_WalkInAchievedRateBatch(Date.today().year(), Date.today().month()),
            batchSize
        );
        Test.stopTest();

        Assigned_User__c result = [
            SELECT WalkInRevenue_Total__c, WalkInTarget_Total__c, UserWalkInAchievedRate__c
            FROM Assigned_User__c
            WHERE Id = :au.Id
        ];
        System.assertEquals(1000, result.WalkInRevenue_Total__c);
        System.assertEquals(1500, result.WalkInTarget_Total__c);
        System.assert(result.UserWalkInAchievedRate__c > 66 && result.UserWalkInAchievedRate__c < 67);
    }

    @IsTest
    static void testZeroTargetReturnsZeroRate() {
        Assigned_User__c au = createWalkInTestData();
        List<AssignedUserTargetRevenue__c> autrs = [
            SELECT Id, AlBorgWalkInRevenueTarget__c, AlMokhtabarWalkInRevenueTarget__c, AlBorgScanWalkInRevenueTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c = :au.Id
        ];
        for (AssignedUserTargetRevenue__c a : autrs) {
            a.AlBorgWalkInRevenueTarget__c      = 0;
            a.AlMokhtabarWalkInRevenueTarget__c = 0;
            a.AlBorgScanWalkInRevenueTarget__c  = 0;
        }
        update autrs;

        Test.startTest();
        Database.executeBatch(new CK_WalkInAchievedRateBatch(Date.today().year(), Date.today().month()), 200);
        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT UserWalkInAchievedRate__c FROM Assigned_User__c WHERE Id = :au.Id].UserWalkInAchievedRate__c
        );
    }

    @IsTest
    static void testSingleAssignedUserFilterViaConstructor() {
        Assigned_User__c au1 = createWalkInTestData();
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();

        Account acc2 = new Account(Name = 'WalkIn Test Account 2');
        insert acc2;
        Assigned_User__c au2 = new Assigned_User__c(User__c = au1.User__c, Account__c = acc2.Id);
        insert au2;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au2.Id, Year__c = yr, Month__c = mn,
            Walkin_Revenue__c = 200, AlBorgWalkInRevenueTarget__c = 400
        );

        Test.startTest();
        Database.executeBatch(new CK_WalkInAchievedRateBatch(yr, mn, au1.User__c), 200);
        Test.stopTest();

        System.assertEquals(1000, [SELECT WalkInRevenue_Total__c FROM Assigned_User__c WHERE Id = :au1.Id].WalkInRevenue_Total__c);
        System.assertEquals(200, [SELECT WalkInRevenue_Total__c FROM Assigned_User__c WHERE Id = :au2.Id].WalkInRevenue_Total__c);
    }

    @IsTest
    static void testAssignedUserWithNoAutrDoesNotUpdate() {
        Assigned_User__c au = createWalkInTestData();
        Account acc = new Account(Name = 'WalkIn Empty AUTR Account');
        insert acc;
        Assigned_User__c auNoAutr = new Assigned_User__c(User__c = au.User__c, Account__c = acc.Id);
        insert auNoAutr;

        Test.startTest();
        Database.executeBatch(
            new CK_WalkInAchievedRateBatch(Date.today().year(), Date.today().month(), auNoAutr.User__c),
            200
        );
        Test.stopTest();

        Assigned_User__c result = [
            SELECT WalkInRevenue_Total__c, UserWalkInAchievedRate__c
            FROM Assigned_User__c WHERE Id = :auNoAutr.Id
        ];
        System.assert(result.WalkInRevenue_Total__c == null || result.WalkInRevenue_Total__c == 0);
        System.assert(result.UserWalkInAchievedRate__c == null || result.UserWalkInAchievedRate__c == 0);
    }
}