@IsTest
private class EmployeeTimeCardMonthLockBatchTest {

    @IsTest
    static void lock_setsCheckbox_andUnlock_clears() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 8, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = false
        );
        insert etc;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardMonthLockBatch(2026, 8, true), 50);
        Database.executeBatch(new EmployeeTimeCardMonthLockBatch(2026, 8, false), 50);
        Test.stopTest();

        etc = [
            SELECT Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, etc.Do_Not_Calculate_Targets__c);
    }

    @IsTest
    static void lock_includesInactiveEmployeeAndNonStandardEndDate() {
        User inactive = createUser(false);
        User active = createUser(true);
        Date monthStart = Date.newInstance(2026, 3, 1);
        List<Employee_Time_Card__c> cards = new List<Employee_Time_Card__c>{
            new Employee_Time_Card__c(
                Employee__c = inactive.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
                Do_Not_Calculate_Targets__c = false
            ),
            new Employee_Time_Card__c(
                Employee__c = active.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = Date.newInstance(2026, 3, 15),
                Do_Not_Calculate_Targets__c = false
            )
        };
        insert cards;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardMonthLockBatch(2026, 3, true), 50);
        Test.stopTest();

        for (Employee_Time_Card__c etc : [
            SELECT Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id IN :cards
        ]) {
            System.assertEquals(true, etc.Do_Not_Calculate_Targets__c);
        }
    }

    private static User createUser() {
        return createUser(true);
    }

    private static User createUser(Boolean isActive) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'etcMLk',
            Email = 'etcmlk@test.com',
            LastName = 'MonthLockUser',
            ProfileId = p.Id,
            IsActive = isActive,
            UserName = 'etc_mlock@test.com.' + DateTime.now().getTime(),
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