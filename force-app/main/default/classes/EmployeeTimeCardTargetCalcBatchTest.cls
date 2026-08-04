@IsTest
private class EmployeeTimeCardTargetCalcBatchTest {

    @IsTest
    static void batch_processesExplicitTimeCard() {
        User u = new User(
            Alias = 'etcBat',
            Email = 'etcbatch@test.com',
            External_Id__c = 'ETC_BATCH_PROCESS_' + DateTime.now().getTime(),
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
            SELECT Target_Calculation_Pending__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, updated.Target_Calculation_Pending__c);
    }

    @IsTest
    static void defaultQuery_skipsDoNotCalculateTargets() {
        User u = new User(
            Alias = 'etcSkp',
            Email = 'etcskip@test.com',
            External_Id__c = 'ETC_BATCH_SKIP_' + DateTime.now().getTime(),
            LastName = 'SkipUser',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_skip@test.com.' + DateTime.now().getTime(),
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
            Target_Calculation_Pending__c = true,
            Do_Not_Calculate_Targets__c = true
        );
        insert etc;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardTargetCalcBatch(), 200);
        Test.stopTest();

        Employee_Time_Card__c unchanged = [
            SELECT Target_Calculation_Pending__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(true, unchanged.Target_Calculation_Pending__c);
    }
}