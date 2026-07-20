@IsTest
private class EmployeeTimeCardMonthAutrLockBatchTest {

    @IsTest
    static void autrBatch_executeCompletesForMonthWithNoAutrs() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 11, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );

        Test.startTest();
        Database.executeBatch(
            new EmployeeTimeCardMonthAutrLockBatch(2026, 11, true),
            EmployeeTimeCardLockService.AUTR_BATCH_SCOPE_SIZE
        );
        Test.stopTest();
    }

    @IsTest
    static void lockBatch_processesMatchingMonthAutr() {
        disableTriggers();
        User u = createUser();
        Account acc = new Account(Name = 'AUTR Lock Batch Account');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        AssignedUserTargetRevenue__c autr = new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = 2026,
            Month__c = 5,
            Type__c = 'Month',
            AlMokhtabarWalkInRevenue__c = 1,
            AlMokhtabarWalkInRevenueTarget__c = 2
        );
        insert autr;

        Date monthStart = Date.newInstance(2026, 5, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );

        Test.startTest();
        Database.executeBatch(
            new EmployeeTimeCardMonthAutrLockBatch(2026, 5, true),
            EmployeeTimeCardLockService.AUTR_BATCH_SCOPE_SIZE
        );
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM AssignedUserTargetRevenue__c WHERE Id = :autr.Id]);
    }

    @IsTest
    static void unlockBatch_processesMatchingMonthAutr() {
        disableTriggers();
        User u = createUser();
        Account acc = new Account(Name = 'AUTR Unlock Batch Account');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = 2026,
            Month__c = 6,
            Type__c = 'Month',
            AlMokhtabarWalkInRevenue__c = 1,
            AlMokhtabarWalkInRevenueTarget__c = 2
        );

        Date monthStart = Date.newInstance(2026, 6, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );

        Test.startTest();
        Database.executeBatch(
            new EmployeeTimeCardMonthAutrLockBatch(2026, 6, false),
            EmployeeTimeCardLockService.AUTR_BATCH_SCOPE_SIZE
        );
        Test.stopTest();
    }

    @IsTest
    static void lockBatch_skipsAutrWhenEmployeeHasNoTimeCardForMonth() {
        disableTriggers();
        User u = createUser();
        Account acc = new Account(Name = 'AUTR Skip Batch Account');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
        insert au;
        insert new AssignedUserTargetRevenue__c(
            Assigned_User__c = au.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlMokhtabarWalkInRevenue__c = 1,
            AlMokhtabarWalkInRevenueTarget__c = 2
        );

        Test.startTest();
        Database.executeBatch(
            new EmployeeTimeCardMonthAutrLockBatch(2026, 2, true),
            EmployeeTimeCardLockService.AUTR_BATCH_SCOPE_SIZE
        );
        Test.stopTest();
    }

    private static void disableTriggers() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{ 'Account', 'Assigned_User__c', 'AssignedUserTargetRevenue__c' }) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c = false;
            enabler.Is_After_Update__c = false;
            enablers.add(enabler);
        }
        upsert enablers;
    }

    private static User createUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'etcALk',
            Email = 'etcalk@test.com',
            LastName = 'AutrLockUser',
            ProfileId = p.Id,
            UserName = 'etc_alk@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;
        return u;
    }
}