@IsTest
private class EmployeeTimeCardTargetCalcSvcTest {

    @IsTest
    static void achievementPercent_roundsToNearestWholeNumber() {
        System.assertEquals(91, EmployeeTimeCardTargetCalculationService.achievementPercent(90.5, 100));
        System.assertEquals(90, EmployeeTimeCardTargetCalculationService.achievementPercent(90.3, 100));
        System.assertEquals(90, EmployeeTimeCardTargetCalculationService.achievementPercent(89.82107, 100));
        System.assertEquals(91, EmployeeTimeCardTargetCalculationService.achievementPercent(91, 100));
        System.assertEquals(0, EmployeeTimeCardTargetCalculationService.achievementPercent(50, 0));
    }

    @IsTest
    static void applyAchievementsToTimeCard_writesPercentages() {
        User u = new User(
            Alias = 'etcAch',
            Email = 'etcach@test.com',
            LastName = 'AchTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_ach@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
        totals.ACTWalkinRevenue = 50;
        totals.TRGWalkinRevenue = 100;
        totals.ACTWalkinVisits = 5;
        totals.TRGWalkInVisits = 10;
        totals.ACT_AlMokhtabarWalkInRev = 30;
        totals.TRG_AlMokhtabarWalkInRev = 60;
        totals.ACT_AlBorgWalkInRev = 20;
        totals.TRG_AlBorgWalkInRev = 40;
        totals.ACT_AlBorgScanWalkInRev = 0;
        totals.TRG_AlBorgScanWalkInRev = 0;
        totals.ACT_AlMokhtabarWalkInVis = 3;
        totals.TRG_AlMokhtabarWalkInVis = 6;
        totals.ACT_AlBorgWalkInVis = 2;
        totals.TRG_AlBorgWalkInVis = 4;
        totals.ACT_AlBorgScanWalkInVis = 0;
        totals.TRG_AlBorgScanWalkInVis = 0;
        totals.ACT_AlMokhtabarCorpRev = 200;
        totals.TRG_AlMokhtabarCorpRev = 400;
        totals.ACT_AlBorgCorpRev = 25;
        totals.TRG_AlBorgCorpRev = 50;
        totals.ACT_AlBorgScanCorpRev = 10;
        totals.TRG_AlBorgScanCorpRev = 20;
        totals.ACT_AlMokhtabarCorpVis = 4;
        totals.TRG_AlMokhtabarCorpVis = 8;
        totals.ACT_AlBorgCorpVis = 2;
        totals.TRG_AlBorgCorpVis = 4;
        totals.ACT_AlBorgScanCorpVis = 1;
        totals.TRG_AlBorgScanCorpVis = 2;

        EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals);

        Employee_Time_Card__c updated = [
            SELECT Walk_in_Revenue__c, Walk_in_Revenue_Target__c, Walk_in_Visits__c, Walk_in_Visits_Target__c,
                   Al_Mokhtabar_Walk_in_Revenue__c, Al_Mokhtabar_Walk_in_Revenue_Target__c,
                   Al_Borg_Walk_in_Revenue__c, Al_Borg_Walk_in_Revenue_Target__c,
                   Al_Mokhtabar_Walk_in_Revenue_Ach__c, Al_Borg_Walk_in_Revenue_Ach__c,
                   Al_Mokhtabar_Corp_Revenue__c, Al_Mokhtabar_Corp_Revenue_Target__c,
                   Walk_in_Revenue_Ach__c, Walk_in_Visits_Ach__c, Al_Mokhtabar_Corp_Revenue_Ach__c,
                   Targets_Last_Updated__c, Total_Walk_in_Commission__c, Commission_Last_Updated__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];

        System.assertEquals(50, updated.Walk_in_Revenue__c);
        System.assertEquals(100, updated.Walk_in_Revenue_Target__c);
        System.assertEquals(5, updated.Walk_in_Visits__c);
        System.assertEquals(10, updated.Walk_in_Visits_Target__c);
        System.assertEquals(30, updated.Al_Mokhtabar_Walk_in_Revenue__c);
        System.assertEquals(60, updated.Al_Mokhtabar_Walk_in_Revenue_Target__c);
        System.assertEquals(20, updated.Al_Borg_Walk_in_Revenue__c);
        System.assertEquals(40, updated.Al_Borg_Walk_in_Revenue_Target__c);
        System.assertEquals(200, updated.Al_Mokhtabar_Corp_Revenue__c);
        System.assertEquals(400, updated.Al_Mokhtabar_Corp_Revenue_Target__c);
        System.assertEquals(50, updated.Walk_in_Revenue_Ach__c);
        System.assertEquals(50, updated.Walk_in_Visits_Ach__c);
        System.assertEquals(50, updated.Al_Mokhtabar_Walk_in_Revenue_Ach__c);
        System.assertEquals(50, updated.Al_Borg_Walk_in_Revenue_Ach__c);
        System.assertEquals(50, updated.Al_Mokhtabar_Corp_Revenue_Ach__c);
        System.assertNotEquals(null, updated.Targets_Last_Updated__c);
        System.assertEquals(0, updated.Total_Walk_in_Commission__c);
        System.assertNotEquals(null, updated.Commission_Last_Updated__c);
    }

    @IsTest
    static void applyAchievementsToTimeCard_allowsOverAchievementPercent() {
        User u = new User(
            Alias = 'etcovr',
            Email = 'etcovr@test.com',
            LastName = 'OverAch',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_over@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
        totals.ACT_AlBorgScanWalkInRev = 17016;
        totals.TRG_AlBorgScanWalkInRev = 1000;

        EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals);

        Employee_Time_Card__c updated = [
            SELECT Al_Borg_Scan_Walk_in_Revenue_Ach__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];

        System.assertEquals(1702, updated.Al_Borg_Scan_Walk_in_Revenue_Ach__c);
    }

    @IsTest
    static void applyAchievementsToTimeCard_roundsLargeGlobalAchievement() {
        User u = new User(
            Alias = 'etcglb',
            Email = 'etcglb@test.com',
            LastName = 'GlobalAch',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_global@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
        totals.ACT_AlMokhtabarCorpRev = 112429295.85;
        totals.TRG_AlMokhtabarCorpRev = 10000;

        EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals);

        Employee_Time_Card__c updated = [
            SELECT Al_Mokhtabar_Corp_Revenue_Ach__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];

        Decimal expectedAch = EmployeeTimeCardTargetCalculationService.achievementPercent(
            totals.ACT_AlMokhtabarCorpRev,
            totals.TRG_AlMokhtabarCorpRev
        );
        System.assertEquals(expectedAch, updated.Al_Mokhtabar_Corp_Revenue_Ach__c);
        System.assertEquals(1124293, updated.Al_Mokhtabar_Corp_Revenue_Ach__c);
    }

    @IsTest
    static void markTargetCalculationFailed_clearsPendingAndStoresMessage() {
        User u = new User(
            Alias = 'etcErr',
            Email = 'etcerr@test.com',
            LastName = 'ErrTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_err@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
            etc.Id,
            'Aggregation timed out.'
        );

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c,
                   Target_Calculation_Error__c,
                   Target_Calculation_Log__c,
                   Target_Calculation_Status__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assertEquals('Aggregation timed out.', updated.Target_Calculation_Error__c);
        System.assertEquals(
            EmployeeTimeCardTargetCalculationService.STATUS_FAILED,
            updated.Target_Calculation_Status__c
        );
        System.assert(
            updated.Target_Calculation_Log__c != null
                && updated.Target_Calculation_Log__c.contains('FAILED: Aggregation timed out.'),
            'Expected failure log entry'
        );
        System.assert(updated.Target_Calculation_Log__c.contains('AUTR processed: 0'));
        System.assert(updated.Target_Calculation_Log__c.contains('Pass count: 0'));
    }

    @IsTest
    static void markTargetCalculationFailed_appendsDiagnosticsFromCheckpoint() {
        User u = new User(
            Alias = 'etcLog',
            Email = 'etclog@test.com',
            LastName = 'LogTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_log@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        EmployeeTimeCardTargetAutrAggregator.Result partial =
            EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        partial.autrRecordsProcessed = 42;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 7, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 7, 31),
            Target_Calculation_Pending__c = true,
            Target_Agg_Pass_Count__c = 4,
            Target_Agg_Last_AUTR_Id__c = String.valueOf(u.Id),
            Target_Agg_Checkpoint__c = System.JSON.serialize(partial)
        );
        insert etc;

        EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
            etc.Id,
            'Aggregation stalled.',
            partial,
            null
        );

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Log__c,
                   Target_Agg_Pass_Count__c,
                   Target_Agg_Last_AUTR_Id__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assert(updated.Target_Calculation_Log__c.contains('Aggregation stalled.'));
        System.assert(updated.Target_Calculation_Log__c.contains('AUTR processed: 42'));
        System.assert(updated.Target_Calculation_Log__c.contains('Pass count: 4'));
        System.assert(updated.Target_Calculation_Log__c.contains(String.valueOf(u.Id)));
        System.assertEquals(null, updated.Target_Agg_Last_AUTR_Id__c);
        System.assertEquals(0, updated.Target_Agg_Pass_Count__c);
    }

    @IsTest
    static void markTargetCalculationPending_clearsError() {
        User u = new User(
            Alias = 'etcClr',
            Email = 'etcclr@test.com',
            LastName = 'ClrTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_clr@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
            Target_Calculation_Pending__c = false,
            Target_Calculation_Error__c = 'Previous failure'
        );
        insert etc;

        EmployeeTimeCardTargetCalculationService.markTargetCalculationPending(etc.Id);

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(true, updated.Target_Calculation_Pending__c);
        System.assertEquals(null, updated.Target_Calculation_Error__c);
    }

    @IsTest
    static void markTargetCalculationPending_clearsCheckpoint() {
        User u = new User(
            Alias = 'etcChk',
            Email = 'etcchk@test.com',
            LastName = 'ChkClear',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_chk@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 12, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 12, 31),
            Target_Agg_Last_AUTR_Id__c = 'a000000000000002',
            Target_Agg_Checkpoint__c = '{"ACTWalkinRevenue":5}',
            Target_Agg_Pass_Count__c = 2
        );
        insert etc;

        EmployeeTimeCardTargetCalculationService.markTargetCalculationPending(etc.Id);

        Employee_Time_Card__c updated = [
            SELECT Target_Agg_Last_AUTR_Id__c, Target_Agg_Checkpoint__c, Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(null, updated.Target_Agg_Last_AUTR_Id__c);
        System.assertEquals(null, updated.Target_Agg_Checkpoint__c);
        System.assertEquals(0, updated.Target_Agg_Pass_Count__c);
    }

    @IsTest
    static void applyAchievementsToTimeCard_clearsTargetCalculationError() {
        User u = new User(
            Alias = 'etcOk',
            Email = 'etcok@test.com',
            LastName = 'OkTest',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_ok@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
            Target_Calculation_Error__c = 'Old failure'
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
        totals.ACTWalkinRevenue = 10;
        totals.TRGWalkinRevenue = 20;

        EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals);

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(null, updated.Target_Calculation_Error__c);
    }

    @IsTest
    static void applyAchievementsToTimeCard_scopedTotalForNonIdhLabUser() {
        Commission_Rate__c r90 = new Commission_Rate__c(Name = '90%-ETC', Rate__c = 90);
        insert r90;

        Commission_Settings__c cs = new Commission_Settings__c(
            Name = 'PM-Lab-TargetCalc',
            Business__c = 'PM-Lab',
            Start_date__c = Date.today() - 10,
            End_date__c = Date.today() + 365
        );
        insert cs;

        insert new Commission_Scheme__c(
            Commission_Settings__c = cs.Id,
            Role__c = 'Standard User',
            PMCommissionRate__c = 24,
            Commission_Rate__c = r90.Id
        );

        insert new Growth_Rate_Scheme__c(
            Commission_Settings__c = cs.Id,
            CommissionRate__c = r90.Id,
            VisitsAchieved__c = 'No',
            PMGrowthPercentage__c = 50
        );

        User u = new User(
            Alias = 'etcBrd',
            Email = 'etcbrd@test.com',
            LastName = 'BrandUser',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_brand@test.com.' + DateTime.now().getTime(),
            Company__c = 'Al Mokhtabar',
            BusinessSegment__c = 'PM-Lab',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
            Salary_This_Month__c = 10000
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
        totals.ACT_AlMokhtabarWalkInRev = 9100;
        totals.TRG_AlMokhtabarWalkInRev = 10000;
        totals.ACT_AlMokhtabarWalkInVis = 91;
        totals.TRG_AlMokhtabarWalkInVis = 100;
        totals.ACT_AlBorgWalkInRev = 9100;
        totals.TRG_AlBorgWalkInRev = 10000;
        totals.ACT_AlBorgWalkInVis = 91;
        totals.TRG_AlBorgWalkInVis = 100;

        CommissionSchemeLookupService.resetCacheForTest();
        Test.startTest();
        EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals);
        Test.stopTest();

        Employee_Time_Card__c updated = [
            SELECT
                Al_Mokhtabar_Walk_in_Commission__c,
                Al_Borg_Walk_in_Commission__c,
                Total_Walk_in_Commission__c,
                Walk_In_Score__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];

        System.assertEquals(10.92, updated.Al_Mokhtabar_Walk_in_Commission__c);
        System.assertEquals(10.92, updated.Al_Borg_Walk_in_Commission__c);
        System.assertEquals(10.92, updated.Total_Walk_in_Commission__c);
        System.assertEquals(2, updated.Walk_In_Score__c);
    }
}