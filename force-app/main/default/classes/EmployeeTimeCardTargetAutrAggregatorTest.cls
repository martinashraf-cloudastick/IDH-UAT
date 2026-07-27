@IsTest
private class EmployeeTimeCardTargetAutrAggregatorTest {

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

    static User createUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias             = 'etcTgt',
            Email             = 'etctgt@test.com',
            LastName          = 'EtcTargetUser',
            ProfileId         = p.Id,
            UserName          = 'etc_target@test.com.' + uniqueToken,
            External_Id__c    = 'AUTR_' + uniqueToken,
            Company__c        = 'IDH',
            EmailEncodingKey  = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            TimeZoneSidKey    = 'America/Los_Angeles'
        );
        insert u;
        return u;
    }

    static Assigned_User__c createAssignedUser(User u) {
        return createAssignedUser(u, 'Dr Lead');
    }

    static Assigned_User__c createAssignedUser(User u, String accountType) {
        Account acc = new Account(
            Name = 'ETC Target Test Account ' + String.valueOf(Crypto.getRandomLong()),
            AccountType__c = accountType
        );
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        return au;
    }

    static void insertAutrRows(Assigned_User__c au, Integer yr, Integer mn) {
        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c                    = au.Id,
                Year__c                             = yr,
                Month__c                            = mn,
                Type__c                             = 'Month',
                AlMokhtabarWalkInRevenue__c         = 100,
                AlBorgWalkInRevenue__c              = 50,
                AlBorgScanWalkInRevenue__c          = 25,
                AlMokhtabarWalkInRevenueTarget__c   = 200,
                AlBorgWalkInRevenueTarget__c        = 80,
                AlBorgScanWalkInRevenueTarget__c    = 20,
                AlMokhtabarWalkInVisits__c          = 10,
                AlBorgWalkInVisits__c               = 5,
                AlBorgScanWalkInVisits__c           = 2,
                AlMokhtabarWalkInVisitsTarget__c    = 20,
                AlBorgWalkInVisitsTarget__c         = 8,
                AlBorgScanWalkInVisitsTarget__c     = 4,
                AlMokhtabarCorporateRevenue__c      = 300,
                AlMokhtabarCorporateRevenueTarget__c = 600,
                AlBorgCorporateRevenue__c           = 40,
                AlBorgCorporateRevenueTarget__c     = 100,
                AlBorgScanCorporateRevenue__c       = 15,
                AlBorgScanCorporateRevenueTarget__c = 30,
                AlMokhtabarCorporateVisits__c       = 7,
                AlMokhtabarCorporateVisitsTarget__c = 14,
                AlBorgCorporateVisits__c            = 3,
                AlBorgCorporateVisitsTarget__c      = 6,
                AlBorgScanCorporateVisits__c        = 1,
                AlBorgScanCorporateVisitsTarget__c  = 2
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c                    = au.Id,
                Year__c                             = yr,
                Month__c                            = mn,
                Type__c                             = 'Month',
                AlMokhtabarWalkInRevenue__c         = 10,
                AlBorgWalkInRevenue__c              = 20,
                AlBorgScanWalkInRevenue__c          = 5,
                AlMokhtabarWalkInRevenueTarget__c   = 50,
                AlBorgWalkInRevenueTarget__c        = 40,
                AlBorgScanWalkInRevenueTarget__c    = 10,
                AlMokhtabarWalkInVisits__c          = 1,
                AlBorgWalkInVisits__c               = 2,
                AlBorgScanWalkInVisits__c           = 1,
                AlMokhtabarWalkInVisitsTarget__c    = 5,
                AlBorgWalkInVisitsTarget__c         = 4,
                AlBorgScanWalkInVisitsTarget__c     = 1,
                AlMokhtabarCorporateRevenue__c      = 50,
                AlMokhtabarCorporateRevenueTarget__c = 100,
                AlBorgCorporateRevenue__c           = 10,
                AlBorgCorporateRevenueTarget__c     = 20,
                AlBorgScanCorporateRevenue__c       = 5,
                AlBorgScanCorporateRevenueTarget__c = 10,
                AlMokhtabarCorporateVisits__c       = 2,
                AlMokhtabarCorporateVisitsTarget__c = 4,
                AlBorgCorporateVisits__c            = 1,
                AlBorgCorporateVisitsTarget__c      = 2,
                AlBorgScanCorporateVisits__c        = 1,
                AlBorgScanCorporateVisitsTarget__c  = 1
            )
        };
    }

    static Integer expectedAutrCount(Id userId, Integer month, Integer year) {
        return [
            SELECT COUNT()
            FROM AssignedUserTargetRevenue__c
            WHERE UserId__c = :String.valueOf(userId)
              AND Month__c = :month
              AND Year__c = :year
              AND Type__c = 'Month'
        ];
    }

    @IsTest
    static void sumAutrMetrics_filtersWalkInToDrLeadAndCorporateToNonDrLead() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c drLeadAu = createAssignedUser(u, 'DR Lead');
        Assigned_User__c nonDrLeadAu = createAssignedUser(u, 'Corporate Lead');
        Integer yr = 2026;
        Integer mn = 5;
        insertAutrRows(drLeadAu, yr, mn);
        insertAutrRows(nonDrLeadAu, yr, mn);

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        Test.startTest();
        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );
        Test.stopTest();

        System.assertEquals(1, out.size());
        EmployeeTimeCardTargetAutrAggregator.Result r = out[0];

        System.assertEquals(EmployeeTimeCardTargetAutrAggregator.STATUS_COMPLETE, r.completionStatus);
        System.assertEquals(expectedAutrCount(u.Id, mn, yr), r.autrRecordsProcessed);
        System.assertEquals(210, r.ACTWalkinRevenue);
        System.assertEquals(400, r.TRGWalkinRevenue);
        System.assertEquals(21, r.ACTWalkinVisits);
        System.assertEquals(42, r.TRGWalkInVisits);
        System.assertEquals(110, r.ACT_AlMokhtabarWalkInRev);
        System.assertEquals(250, r.TRG_AlMokhtabarWalkInRev);
        System.assertEquals(70, r.ACT_AlBorgWalkInRev);
        System.assertEquals(120, r.TRG_AlBorgWalkInRev);
        System.assertEquals(30, r.ACT_AlBorgScanWalkInRev);
        System.assertEquals(30, r.TRG_AlBorgScanWalkInRev);
        System.assertEquals(11, r.ACT_AlMokhtabarWalkInVis);
        System.assertEquals(25, r.TRG_AlMokhtabarWalkInVis);
        System.assertEquals(7, r.ACT_AlBorgWalkInVis);
        System.assertEquals(12, r.TRG_AlBorgWalkInVis);
        System.assertEquals(3, r.ACT_AlBorgScanWalkInVis);
        System.assertEquals(5, r.TRG_AlBorgScanWalkInVis);
        System.assertEquals(350, r.ACT_AlMokhtabarCorpRev);
        System.assertEquals(700, r.TRG_AlMokhtabarCorpRev);
        System.assertEquals(50, r.ACT_AlBorgCorpRev);
        System.assertEquals(120, r.TRG_AlBorgCorpRev);
        System.assertEquals(20, r.ACT_AlBorgScanCorpRev);
        System.assertEquals(40, r.TRG_AlBorgScanCorpRev);
        System.assertEquals(9, r.ACT_AlMokhtabarCorpVis);
        System.assertEquals(18, r.TRG_AlMokhtabarCorpVis);
        System.assertEquals(4, r.ACT_AlBorgCorpVis);
        System.assertEquals(8, r.TRG_AlBorgCorpVis);
        System.assertEquals(2, r.ACT_AlBorgScanCorpVis);
        System.assertEquals(3, r.TRG_AlBorgScanCorpVis);
    }

    @IsTest
    static void sumAutrMetrics_excludesDrLeadCorporateFromCorpRevenueTotals() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c drLeadAu = createAssignedUser(u, 'Dr Lead');
        Integer yr = 2026;
        Integer mn = 3;

        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = drLeadAu.Id,
            Year__c = yr,
            Month__c = mn,
            Type__c = 'Month',
            AlMokhtabarWalkInRevenue__c = 100,
            AlMokhtabarWalkInRevenueTarget__c = 200,
            AlMokhtabarCorporateRevenue__c = 9999,
            AlMokhtabarCorporateRevenueTarget__c = 8888,
            AlBorgCorporateRevenue__c = 7777,
            AlBorgCorporateRevenueTarget__c = 6666
        );

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );

        System.assertEquals(100, out[0].ACTWalkinRevenue);
        System.assertEquals(0, out[0].ACT_AlMokhtabarCorpRev);
        System.assertEquals(0, out[0].ACT_AlBorgCorpRev);
    }

    @IsTest
    static void sumAutrMetrics_walkInAccountTypeCountsTowardWalkInNotCorporate() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c walkInAu = createAssignedUser(u, 'Walk-In');
        Integer yr = 2026;
        Integer mn = 2;

        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = walkInAu.Id,
            Year__c = yr,
            Month__c = mn,
            Type__c = 'Month',
            AlMokhtabarWalkInRevenue__c = 50,
            AlMokhtabarCorporateRevenue__c = 500,
            AlBorgCorporateRevenue__c = 400
        );

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );

        System.assertEquals(50, out[0].ACTWalkinRevenue);
        System.assertEquals(50, out[0].ACT_AlMokhtabarWalkInRev);
        System.assertEquals(0, out[0].ACT_AlMokhtabarCorpRev);
        System.assertEquals(0, out[0].ACT_AlBorgCorpRev);
    }

    @IsTest
    static void sumAutrMetrics_treatsBlankAccountTypeAsNonDrLead() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c drLeadAu = createAssignedUser(u, 'Dr Lead');
        Assigned_User__c blankTypeAu = createAssignedUser(u, null);
        Integer yr = 2026;
        Integer mn = 4;
        insertAutrRows(drLeadAu, yr, mn);
        insertAutrRows(blankTypeAu, yr, mn);

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );

        System.assertEquals(210, out[0].ACTWalkinRevenue);
        System.assertEquals(350, out[0].ACT_AlMokhtabarCorpRev);
    }

    @IsTest
    static void sumAutrMetrics_noRowsReturnsZeros() {
        User u = createUser();
        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = 1;
        req.year = 2099;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );

        System.assertEquals(1, out.size());
        System.assertEquals(0, out[0].ACTWalkinRevenue);
        System.assertEquals(0, out[0].TRGWalkinRevenue);
        System.assertEquals(0, out[0].autrRecordsProcessed);
    }

    @IsTest
    static void sumAutrMetrics_batchesAcrossManyAssignedUsers() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Integer yr = 2026;
        Integer mn = 6;
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 5; i++) {
            accounts.add(new Account(Name = 'Batch AU Account ' + i, AccountType__c = 'Dr Lead'));
        }
        insert accounts;
        List<Assigned_User__c> aus = new List<Assigned_User__c>();
        for (Account acc : accounts) {
            aus.add(new Assigned_User__c(User__c = u.Id, Account__c = acc.Id));
        }
        insert aus;

        List<AssignedUserTargetRevenue__c> autrs = new List<AssignedUserTargetRevenue__c>();
        for (Assigned_User__c au : aus) {
            autrs.add(new AssignedUserTargetRevenue__c(
                Assigned_User__c = au.Id,
                Year__c = yr,
                Month__c = mn,
                Type__c = 'Month',
                AlBorgWalkInRevenue__c = 10,
                AlBorgWalkInRevenueTarget__c = 20
            ));
        }
        insert autrs;

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
            );

        System.assertEquals(50, out[0].ACTWalkinRevenue);
        System.assertEquals(100, out[0].TRGWalkinRevenue);
    }

    @IsTest
    static void sumAutrMetrics_idBatchPathWhenForced() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        insertAutrRows(au, 2026, 10);

        EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = true;
        try {
            EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
            req.employeeUserId = u.Id;
            req.month = 10;
            req.year = 2026;

            List<EmployeeTimeCardTargetAutrAggregator.Result> out =
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );

            System.assertEquals(EmployeeTimeCardTargetAutrAggregator.STATUS_COMPLETE, out[0].completionStatus);
            System.assertEquals(210, out[0].ACTWalkinRevenue);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = false;
        }
    }

    @IsTest
    static void sumAutrMetrics_idBatchPaginatesById() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        Integer yr = 2026;
        Integer mn = 9;
        insertAutrRows(au, yr, mn);
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = yr,
            Month__c = mn,
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 5,
            AlBorgWalkInRevenueTarget__c = 10
        );

        EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = 1;
        EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = true;
        try {
            EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
            req.employeeUserId = u.Id;
            req.month = mn;
            req.year = yr;

            List<EmployeeTimeCardTargetAutrAggregator.Result> out =
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );

            System.assertEquals(215, out[0].ACTWalkinRevenue);
            System.assertEquals(410, out[0].TRGWalkinRevenue);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = false;
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
        }
    }

    @IsTest
    static void sumAutrMetrics_idBatchPath() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        insertAutrRows(au, 2026, 7);

        EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = true;
        try {
            EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
            req.employeeUserId = u.Id;
            req.month = 7;
            req.year = 2026;

            List<EmployeeTimeCardTargetAutrAggregator.Result> out =
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );

            System.assertEquals(1, out.size());
            System.assertEquals(210, out[0].ACTWalkinRevenue);
            System.assertEquals(400, out[0].TRGWalkinRevenue);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = false;
        }
    }

    @IsTest
    static void sumAutrMetrics_bulkSameScope() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        Integer yr = Date.today().year();
        Integer mn = Date.today().month();
        insertAutrRows(au, yr, mn);

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        List<EmployeeTimeCardTargetAutrAggregator.Result> out =
            EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req, req }
            );

        System.assertEquals(2, out.size());
        System.assertEquals(out[0].ACTWalkinRevenue, out[1].ACTWalkinRevenue);
    }

    @IsTest
    static void sumAutrMetrics_defersToQueueWhenCountExceedsThreshold() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        insertAutrRows(au, 2026, 5);

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.autrCountOverride = 6000;
        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
            req.employeeUserId = u.Id;
            req.month = 5;
            req.year = 2026;
            req.employeeTimeCardId = etc.Id;

            List<EmployeeTimeCardTargetAutrAggregator.Result> out =
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );

            System.assertEquals(EmployeeTimeCardTargetAutrAggregator.STATUS_QUEUED, out[0].completionStatus);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrCountOverride = null;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }
    }

    @IsTest
    static void sumAutrMetrics_throwsWhenDeferredWithoutTimeCardId() {
        disableTriggersBeforeInsert();

        User u = createUser();
        EmployeeTimeCardTargetAutrAggregator.autrCountOverride = 6000;
        try {
            EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
            req.employeeUserId = u.Id;
            req.month = 3;
            req.year = 2026;

            Boolean threw = false;
            try {
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );
            } catch (Exception ex) {
                threw = true;
            }
            System.assert(threw, 'Expected AuraHandledException when deferring without time card id');
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrCountOverride = null;
        }
    }

    @IsTest
    static void sumAutrMetrics_syncCompleteUpdatesTimeCard() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        Integer yr = 2026;
        Integer mn = 6;
        insertAutrRows(au, yr, mn);

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(yr, mn, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(yr, mn, 30)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;
        req.employeeTimeCardId = etc.Id;

        EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
            new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
        );

        Employee_Time_Card__c updated = [
            SELECT Walk_in_Revenue_Ach__c, Targets_Last_Updated__c, Target_Agg_AUTR_Count__c,
                   Target_Calculation_Status__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(53, updated.Walk_in_Revenue_Ach__c);
        System.assertNotEquals(null, updated.Targets_Last_Updated__c);
        System.assertEquals(expectedAutrCount(u.Id, mn, yr), updated.Target_Agg_AUTR_Count__c);
        System.assertEquals(
            EmployeeTimeCardTargetCalculationService.STATUS_COMPLETE,
            updated.Target_Calculation_Status__c
        );
    }

    @IsTest
    static void sumAutrMetrics_resolvesTimeCardWhenIdOmitted() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        Integer yr = 2026;
        Integer mn = 11;
        insertAutrRows(au, yr, mn);

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(yr, mn, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(yr, mn, 30)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Request req = new EmployeeTimeCardTargetAutrAggregator.Request();
        req.employeeUserId = u.Id;
        req.month = mn;
        req.year = yr;

        EmployeeTimeCardTargetAutrAggregator.autrCountOverride = 6000;
        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            List<EmployeeTimeCardTargetAutrAggregator.Result> out =
                EmployeeTimeCardTargetAutrAggregator.sumAutrMetrics(
                    new List<EmployeeTimeCardTargetAutrAggregator.Request>{ req }
                );
            System.assertEquals(EmployeeTimeCardTargetAutrAggregator.STATUS_QUEUED, out[0].completionStatus);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrCountOverride = null;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }
    }

    @IsTest
    static void continueByAssignedUser_completesIdBatchPath() {
        disableTriggersBeforeInsert();
        disableAUTRAfterUpdate();

        User u = createUser();
        Assigned_User__c au = createAssignedUser(u);
        insertAutrRows(au, 2026, 8);

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 8, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 8, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = true;
        try {
            EmployeeTimeCardTargetAutrAggregator.AggregationState state =
                EmployeeTimeCardTargetAutrAggregator.continueByAssignedUser(
                    u.Id,
                    8,
                    2026,
                    etc.Id,
                    null,
                    EmployeeTimeCardTargetAutrAggregator.zeroResultForTest()
                );

            System.assertEquals(EmployeeTimeCardTargetAutrAggregator.STATUS_COMPLETE, state.completionStatus);
            System.assertEquals(210, state.result.ACTWalkinRevenue);
            System.assertEquals(expectedAutrCount(u.Id, 8, 2026), state.result.autrRecordsProcessed);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = false;
        }
    }
}