@IsTest
private class EmployeeTimeCardTargetCalcSvcTest {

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

        System.assertEquals(1701.6, updated.Al_Borg_Scan_Walk_in_Revenue_Ach__c);
    }
}