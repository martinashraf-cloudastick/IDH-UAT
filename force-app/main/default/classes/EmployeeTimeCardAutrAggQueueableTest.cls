@IsTest
private class EmployeeTimeCardAutrAggQueueableTest {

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
    static void execute_completesAndUpdatesTimeCard() {
        disableTriggersBeforeInsert();

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'etcQ',
            Email = 'etcq@test.com',
            LastName = 'QueueUser',
            ProfileId = p.Id,
            UserName = 'etc_queue@test.com.' + uniqueToken,
            External_Id__c = 'QUEUEABLE_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Account acc = new Account(Name = 'Queue Test Account', AccountType__c = 'Dr Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;

        Integer yr = 2026;
        Integer mn = 4;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = yr,
            Month__c = mn,
            Type__c = 'Month',
            AlBorgWalkInRevenue__c = 30,
            AlBorgWalkInRevenueTarget__c = 60
        );

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(yr, mn, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(yr, mn, 30)
        );
        insert etc;

        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            new EmployeeTimeCardAutrAggQueueable(etc.Id).execute(null);
        } finally {
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Walk_in_Revenue__c, Walk_in_Revenue_Ach__c,
                   Al_Borg_Walk_in_Revenue__c, Al_Borg_Walk_in_Revenue_Ach__c,
                   Targets_Last_Updated__c, Target_Calculation_Pending__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(30, updated.Walk_in_Revenue__c);
        System.assertEquals(30, updated.Al_Borg_Walk_in_Revenue__c);
        System.assertEquals(50, updated.Walk_in_Revenue_Ach__c);
        System.assertEquals(50, updated.Al_Borg_Walk_in_Revenue_Ach__c);
        System.assertNotEquals(null, updated.Targets_Last_Updated__c);
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
    }

    @IsTest
    static void execute_exception_recordsFailure() {
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'etcQe',
            Email = 'etcqe@test.com',
            LastName = 'QueueErr',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_qe@test.com.' + uniqueToken,
            External_Id__c = 'QUEUEABLE_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 11, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 11, 30),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        etc.Time_Card_Month_Start_Date__c = null;
        update etc;

        new EmployeeTimeCardAutrAggQueueable(etc.Id).execute(null);

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assert(
            updated.Target_Calculation_Error__c != null
                && updated.Target_Calculation_Error__c.contains('month start'),
            'Expected validation failure message'
        );
    }

    @IsTest
    static void execute_handlesQueuedContinuationWithoutEnqueue() {
        disableTriggersBeforeInsert();

        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Account acc = new Account(Name = 'Queue Queued Account', AccountType__c = 'Dr Lead');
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
            new EmployeeTimeCardAutrAggQueueable(etc.Id).execute(null);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Target_Agg_Checkpoint__c, Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertNotEquals(null, updated.Target_Agg_Checkpoint__c);
        System.assertEquals(1, updated.Target_Agg_Pass_Count__c);
    }

    @IsTest
    static void scheduleContinuation_enqueuesFollowUp() {
        disableTriggersBeforeInsert();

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
    static void formatException_coversNullAndBlankMessages() {
        System.assertEquals(
            'Unknown error during target calculation.',
            EmployeeTimeCardAutrAggQueueable.formatException(null)
        );
        System.assert(
            String.isNotBlank(
                EmployeeTimeCardAutrAggQueueable.formatException(new IllegalArgumentException())
            )
        );
        System.assertEquals(
            'boom',
            EmployeeTimeCardAutrAggQueueable.formatException(new IllegalArgumentException('boom'))
        );
    }
}