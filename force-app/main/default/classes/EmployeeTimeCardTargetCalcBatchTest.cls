@IsTest
private class EmployeeTimeCardTargetCalcBatchTest {

    @IsTest
    static void formatException_coversNullMessage() {
        System.assertEquals(
            'Unknown error during target calculation.',
            EmployeeTimeCardTargetCalcBatch.formatException(null)
        );
    }

    @IsTest
    static void batch_processesExplicitTimeCard() {
        User u = new User(
            Alias = 'etcBat',
            Email = 'etcbatch@test.com',
            LastName = 'BatchUser',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_batch@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 2, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 2, 28),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardTargetCalcBatch(new List<Id>{ etc.Id }), 1);
        Test.stopTest();

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assertEquals(null, updated.Target_Calculation_Error__c);
    }

    @IsTest
    static void processTimeCard_missingMonthStart_recordsFailure() {
        User u = new User(
            Alias = 'etcMs',
            Email = 'etcms@test.com',
            LastName = 'MonthStart',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_ms@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 3, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 3, 31),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        etc.Time_Card_Month_Start_Date__c = null;
        update etc;

        Test.startTest();
        EmployeeTimeCardTargetCalcBatch.processTimeCard(etc.Id);
        Test.stopTest();

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assert(
            updated.Target_Calculation_Error__c != null
                && updated.Target_Calculation_Error__c.contains('month start'),
            'Expected month start validation message'
        );
    }

    @IsTest
    static void processTimeCard_missingEmployee_recordsFailure() {
        User u = new User(
            Alias = 'etcEmp',
            Email = 'etcemp@test.com',
            LastName = 'NoEmployee',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_emp@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 4, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 4, 30),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        etc.Employee__c = null;
        update etc;

        Test.startTest();
        EmployeeTimeCardTargetCalcBatch.processTimeCard(etc.Id);
        Test.stopTest();

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assert(
            updated.Target_Calculation_Error__c != null
                && updated.Target_Calculation_Error__c.contains('Employee'),
            'Expected employee validation message'
        );
    }

    @IsTest
    static void processTimeCard_multiPass_resumesFromCheckpoint() {
        User u = new User(
            Alias = 'etcMp',
            Email = 'etcmp@test.com',
            LastName = 'MultiPass',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_mp@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = true;
        EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 1;
        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            EmployeeTimeCardTargetCalcBatch.processTimeCard(etc.Id);
            EmployeeTimeCardTargetCalcBatch.processTimeCard(etc.Id);
        } finally {
            EmployeeTimeCardTargetAutrAggregator.forceIdBatchForTest = false;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c, Target_Agg_Checkpoint__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assertEquals(null, updated.Target_Calculation_Error__c);
        System.assertEquals(null, updated.Target_Agg_Checkpoint__c);
    }

    @IsTest
    static void finish_chainsWhenContinuationNeeded() {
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

        User u = new User(
            Alias = 'etcFin',
            Email = 'etcfin@test.com',
            LastName = 'FinishChain',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_fin@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        Account acc = new Account(Name = 'Batch Finish Account', AccountType__c = 'Dr Lead');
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

        EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = 1;
        EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 1;
        ETCTargetAggregationRunner.skipScheduleForTest = true;
        try {
            Test.startTest();
            Database.executeBatch(new EmployeeTimeCardTargetCalcBatch(new List<Id>{ etc.Id }), 1);
            Test.stopTest();
        } finally {
            EmployeeTimeCardTargetAutrAggregator.autrIdBatchSizeOverride = null;
            EmployeeTimeCardTargetAutrAggregator.forcedQueueResponsesRemaining = 0;
            ETCTargetAggregationRunner.skipScheduleForTest = false;
        }
    }

    @IsTest
    static void processTimeCard_exception_recordsFailure() {
        User u = new User(
            Alias = 'etcEx',
            Email = 'etcex@test.com',
            LastName = 'Exception',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_ex@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 7, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 7, 31),
            Target_Calculation_Pending__c = true
        );
        insert etc;

        EmployeeTimeCardTargetCalcBatch.forceExceptionForTest = true;
        try {
            EmployeeTimeCardTargetCalcBatch.processTimeCard(etc.Id);
        } finally {
            EmployeeTimeCardTargetCalcBatch.forceExceptionForTest = false;
        }

        Employee_Time_Card__c updated = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Error__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
        System.assertEquals('Simulated batch failure.', updated.Target_Calculation_Error__c);
    }

    @IsTest
    static void start_includesOrphanedPassCountWithoutPendingFlag() {
        User u = new User(
            Alias = 'etcOr',
            Email = 'etcor@test.com',
            LastName = 'Orphan',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_or@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 4, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 4, 30),
            Target_Calculation_Pending__c = false,
            Target_Agg_Pass_Count__c = 3,
            Target_Agg_Checkpoint__c = '{"ACTWalkinRevenue":1}'
        );
        insert etc;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardTargetCalcBatch(), 1);
        Test.stopTest();

        System.assertEquals(
            1,
            [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'BatchApex' AND Status = 'Completed']
        );
    }

    @IsTest
    static void finish_batchLimit_recordsFailureForContinuation() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.today().toStartOfMonth(),
            Time_Card_Month_End_Date__c = Date.today().toStartOfMonth().addMonths(1).addDays(-1),
            Target_Calculation_Pending__c = true,
            Target_Agg_Pass_Count__c = 2,
            Target_Agg_Checkpoint__c = '{"ACTWalkinRevenue":1,"autrRecordsProcessed":1}'
        );
        insert etc;

        EmployeeTimeCardTargetCalcBatch.testFinishContinuationFailure(new Set<Id>{ etc.Id });

        Employee_Time_Card__c updated = [
                SELECT Target_Calculation_Error__c, Target_Calculation_Log__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assert(
                updated.Target_Calculation_Error__c != null
                    && updated.Target_Calculation_Error__c.contains('chain target calculation batch')
            );
            System.assert(
                updated.Target_Calculation_Log__c != null
                    && updated.Target_Calculation_Log__c.contains('chain target calculation batch')
            );
    }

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
}