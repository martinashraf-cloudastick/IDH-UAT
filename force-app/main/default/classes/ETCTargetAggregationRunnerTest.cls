@IsTest
private class ETCTargetAggregationRunnerTest {

    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{ 'Account', 'Assigned_User__c' }) {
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

    @IsTest
    static void runForTimeCard_completesSmallScope() {
        disableTriggersBeforeInsert();

        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'runOk',
            Email = 'runok@test.com',
            LastName = 'Runner',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_runok@test.com.' + uniqueToken,
            External_Id__c = 'RUNNER_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Account acc = new Account(Name = 'Runner Account', AccountType__c = 'Dr Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;

        Integer yr = 2026;
        Integer mn = 5;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = yr,
            Month__c = mn,
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 40,
            AlBorgWalkInRevenueTarget__c = 80
        );

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(yr, mn, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(yr, mn, 31),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(etc.Id);
            System.assertEquals(
                ETCTargetAggregationRunner.Outcome.COMPLETE,
                result.outcome
            );
        } finally {
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Agg_Checkpoint__c, Walk_in_Revenue__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assertEquals(null, updated.Target_Agg_Checkpoint__c);
        System.assertEquals(40, updated.Walk_in_Revenue__c);
    }

    @IsTest
    static void runForTimeCard_queued_persistsCheckpoint() {
        disableTriggersBeforeInsert();

        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Account acc = new Account(Name = 'Runner Queued Account', AccountType__c = 'Dr Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 5,
            AlBorgWalkInRevenueTarget__c = 10
        );

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = 1;
        EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 1;
        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(etc.Id);
            System.assertEquals(
                ETCTargetAggregationRunner.Outcome.QUEUED,
                result.outcome
            );
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Agg_Checkpoint__c, Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(true, updated.Target_Calculation_Pending__c);
        System.assertNotEquals(null, updated.Target_Agg_Checkpoint__c);
        System.assertEquals(1, updated.Target_Agg_Pass_Count__c);
    }

    @IsTest
    static void scheduleContinuation_enqueuesQueueable() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1)
        );
        insert etc;

        Test.startTest();
        ETCTargetAggregationRunner.scheduleContinuation(etc.Id);
        Test.stopTest();
        System.assertEquals(0, Limits.getQueueableJobs());
    }

    @IsTest
    static void runForTimeCard_passCountExceeded_marksFailed() {
        disableTriggersBeforeInsert();

        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Account acc = new Account(Name = 'Runner Pass Limit', AccountType__c = 'Dr Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 5,
            AlBorgWalkInRevenueTarget__c = 10
        );

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Agg_Pass_Count__c = 1000,
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = 1;
        EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 1;
        try {
            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(etc.Id);
            System.assertEquals(ETCTargetAggregationRunner.Outcome.FAILED, result.outcome);

            Employee_Time_Card__c updated = [
                SELECT Target_Calculation_Pending__c,
                       Target_Calculation_Error__c,
                       Target_Calculation_Log__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assertEquals(false, updated.Target_Calculation_Pending__c);
            System.assert(
                updated.Target_Calculation_Error__c != null
                    && updated.Target_Calculation_Error__c.contains('1000 passes')
            );
            System.assert(
                updated.Target_Calculation_Log__c != null
                    && updated.Target_Calculation_Log__c.contains('1000 passes'),
                'Expected failure log entry'
            );
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
        }
    }

    @IsTest
    static void scheduleContinuation_fallsBackToBatchWhenQueueableLimitReached() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1)
        );
        insert etc;

        Test.startTest();
        while (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new EmployeeTimeCardAutrAggQueueable(etc.Id));
        }
        ETCTargetAggregationRunner.scheduleContinuation(etc.Id);
        Test.stopTest();
        System.assertEquals(0, Limits.getQueueableJobs());
    }

    @IsTest
    static void validateAggregationComplete_detectsMismatch() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        EmployeeTimeCardTargetAutrAggregator.Result totals =
            EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        totals.autrRecordsProcessed = 1;

        String message = ETCTargetAggregationRunner.validateAggregationComplete(
            u.Id,
            Date.today().month(),
            Date.today().year(),
            totals
        );
        System.assert(
            message != null && message.contains('AUTR aggregation incomplete'),
            'Expected incomplete aggregation message'
        );
    }

    @IsTest
    static void runForTimeCard_scheduleFailure_marksFailed() {
        disableTriggersBeforeInsert();

        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Account acc = new Account(Name = 'Runner Schedule Fail', AccountType__c = 'Dr Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 5,
            AlBorgWalkInRevenueTarget__c = 10
        );

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = 1;
        EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 1;
        ETCTargetAggregationRunner.forceScheduleFailureForTest = true;
        try {
            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(etc.Id);
            System.assertEquals(ETCTargetAggregationRunner.Outcome.FAILED, result.outcome);

            Employee_Time_Card__c updated = [
                SELECT Target_Calculation_Error__c, Target_Calculation_Log__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assert(
                updated.Target_Calculation_Error__c != null
                    && updated.Target_Calculation_Error__c.contains('platform job limits')
            );
            System.assert(
                updated.Target_Calculation_Log__c != null
                    && updated.Target_Calculation_Log__c.contains('platform job limits')
            );
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
            ETCTargetAggregationRunner.forceScheduleFailureForTest = false;
        }
    }
}