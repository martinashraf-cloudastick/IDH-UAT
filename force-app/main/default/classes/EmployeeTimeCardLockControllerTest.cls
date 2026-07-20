@IsTest
private class EmployeeTimeCardLockControllerTest {

    @IsTest
    static void assertLockPermission_respectsFeatureFlag() {
        User u = createUser();
        System.runAs(u) {
            Boolean hasPerm = FeatureManagement.checkPermission(
                EmployeeTimeCardLockController.LOCK_PERMISSION
            );
            try {
                EmployeeTimeCardLockController.assertLockPermission();
                System.assertEquals(true, hasPerm, 'Should succeed only when permission is granted');
            } catch (AuraHandledException e) {
                System.assertEquals(false, hasPerm, 'Should fail only when permission is missing');
            }
        }
    }

    @IsTest
    static void validateYearMonth_rejectsInvalidInput() {
        User u = assignLockPermission(createUser());
        System.runAs(u) {
            try {
                EmployeeTimeCardLockController.validateYearMonth(null, 5);
                System.assert(false, 'Expected required validation');
            } catch (AuraHandledException e) {
                System.assert(true, 'Expected required validation');
            }

            try {
                EmployeeTimeCardLockController.validateYearMonth(2026, 13);
                System.assert(false, 'Expected month validation');
            } catch (AuraHandledException e) {
                System.assert(true, 'Expected month validation');
            }

            try {
                EmployeeTimeCardLockController.validateYearMonth(2019, 5);
                System.assert(false, 'Expected year validation');
            } catch (AuraHandledException e) {
                System.assert(true, 'Expected year validation');
            }
        }
    }

    @IsTest
    static void getMonthLockStatus_reflectsCheckboxState() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 7, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );
        u = assignLockPermission(u);

        System.runAs(u) {
            EmployeeTimeCardLockService.MonthLockStatusResult status =
                EmployeeTimeCardLockController.getMonthLockStatus(2026, 7);
            System.assertEquals('LOCKED', status.statusCode);
            System.assertEquals(1, status.lockedCount);
            System.assertEquals('lock', status.suggestedAction);
        }
    }

    @IsTest
    static void getAffectedEmployees_returnsRowsForRunAsUser() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 11, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = false
        );
        u = assignLockPermission(u);

        System.runAs(u) {
            List<EmployeeTimeCardLockService.AffectedEmployeeRow> rows =
                EmployeeTimeCardLockController.getAffectedEmployees(2026, 11, false);
            System.assertEquals(1, rows.size());
        }
    }

    @IsTest
    static void getAffectedTimeCards_returnsRowsForRunAsUser() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 9, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );
        u = assignLockPermission(u);

        System.runAs(u) {
            List<EmployeeTimeCardLockService.AffectedTimeCardRow> rows =
                EmployeeTimeCardLockController.getAffectedTimeCards(2026, 9, true, 40);
            System.assertEquals(1, rows.size());
            System.assertNotEquals(null, rows[0].timeCardId);
        }
    }

    @IsTest
    static void submitMonthLockAction_enqueuesQueueable() {
        User u = assignLockPermission(createUser());
        System.runAs(u) {
            Test.startTest();
            EmployeeTimeCardLockController.MonthLockActionResult result =
                EmployeeTimeCardLockController.submitMonthLockAction(2026, 6, false);
            Test.stopTest();

            System.assertNotEquals(null, result.jobId);
            System.assert(result.message.contains('Unlock'));
            List<AsyncApexJob> jobs = [
                SELECT Id, ApexClass.Name
                FROM AsyncApexJob
                WHERE Id = :result.jobId
            ];
            System.assertEquals(1, jobs.size());
            System.assertEquals('EmployeeTimeCardMonthLockQueueable', jobs[0].ApexClass.Name);
        }
    }

    private static User createUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'etcLck',
            Email = 'etclock@test.com',
            LastName = 'LockUser',
            ProfileId = p.Id,
            UserName = 'etc_lock@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;
        return u;
    }

    private static User assignLockPermission(User u) {
        List<PermissionSet> sets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'Employee_Time_Card_Lock_Admin'
            LIMIT 1
        ];
        System.assertEquals(1, sets.size(), 'Employee_Time_Card_Lock_Admin permission set required');
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets[0].Id);
        return [
            SELECT Id, Username
            FROM User
            WHERE Id = :u.Id
            LIMIT 1
        ];
    }
}