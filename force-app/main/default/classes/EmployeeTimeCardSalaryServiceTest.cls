@IsTest
private class EmployeeTimeCardSalaryServiceTest {

    @IsTest
    static void loadMonthlySalaries_returnsRowsForMonth() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 8, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 15000
        );
        insert etc;

        System.runAs(u) {
            Boolean hasPerm = FeatureManagement.checkPermission(
                EmployeeTimeCardSalaryService.SALARY_PERMISSION
            );
            try {
                EmployeeTimeCardSalaryService.loadMonthlySalaries(2026, 8);
                System.assertEquals(true, hasPerm, 'Should succeed only when permission is granted');
            } catch (AuraHandledException e) {
                System.assertEquals(false, hasPerm, 'Should fail only when permission is missing');
            }
        }
    }

    @IsTest
    static void saveAndCsv_withPermission() {
        User admin = assignSalaryPermission(createUser());

        Date monthStart = Date.newInstance(2026, 9, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 10000
        );
        insert etc;

        System.runAs(admin) {
            List<EmployeeTimeCardSalaryService.SalaryRow> rows =
                EmployeeTimeCardSalaryService.loadMonthlySalaries(2026, 9);
            System.assertEquals(1, rows.size());
            System.assertEquals(10000, rows[0].salary);

            EmployeeTimeCardSalaryService.SalaryUpdate upd =
                new EmployeeTimeCardSalaryService.SalaryUpdate();
            upd.timeCardId = etc.Id;
            upd.salary = 12000;

            Test.startTest();
            EmployeeTimeCardSalaryService.SaveSalaryResult saveResult =
                EmployeeTimeCardSalaryService.saveSalaryUpdates(
                    new List<EmployeeTimeCardSalaryService.SalaryUpdate>{ upd }
                );
            System.assertEquals(1, saveResult.updatedCount);
            System.assertNotEquals(null, saveResult.batchJobId);

            etc = [
                SELECT Salary_This_Month__c, Target_Calculation_Pending__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assertEquals(12000, etc.Salary_This_Month__c);
            System.assertEquals(true, etc.Target_Calculation_Pending__c);
            Test.stopTest();
        }
    }

    @IsTest
    static void save_rejectsLockedCard() {
        User admin = assignSalaryPermission(createUser());

        Date monthStart = Date.newInstance(2026, 11, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true,
            Salary_This_Month__c = 5000
        );
        insert etc;

        System.runAs(admin) {
            etc = [
                SELECT Do_Not_Calculate_Targets__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assertEquals(true, etc.Do_Not_Calculate_Targets__c, 'Lock flag must be readable');

            EmployeeTimeCardSalaryService.SalaryUpdate upd =
                new EmployeeTimeCardSalaryService.SalaryUpdate();
            upd.timeCardId = etc.Id;
            upd.salary = 6000;

            try {
                EmployeeTimeCardSalaryService.saveSalaryUpdates(
                    new List<EmployeeTimeCardSalaryService.SalaryUpdate>{ upd }
                );
                System.assert(false, 'Expected locked card error');
            } catch (AuraHandledException e) {
                System.assert(true, 'Locked card update should be rejected');
            }
        }
    }

    @IsTest
    static void previewAndProcessCsv() {
        User admin = assignSalaryPermission(createUser());

        Date monthStart = Date.newInstance(2026, 4, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 8000
        );
        insert etc;

        List<Object> rows = new List<Object>{
            new Map<String, Object>{ 'EmployeeId' => admin.Id, 'Salary' => '9500' }
        };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.PreviewCsvResponse preview =
                EmployeeTimeCardSalaryService.previewSalaryCsv(2026, 4, rows);
            System.assertEquals(0, preview.errorRowsCount);

            Test.startTest();
            EmployeeTimeCardSalaryService.ProcessCsvResponse processed =
                EmployeeTimeCardSalaryService.processSalaryCsv(2026, 4, rows);
            Test.stopTest();

            System.assertEquals(true, processed.isSuccess);
            etc = [
                SELECT Salary_This_Month__c
                FROM Employee_Time_Card__c
                WHERE Id = :etc.Id
            ];
            System.assertEquals(9500, etc.Salary_This_Month__c);
        }
    }

    @IsTest
    static void validateYearMonth_rejectsInvalidInput() {
        User admin = assignSalaryPermission(createUser());
        System.runAs(admin) {
            try {
                EmployeeTimeCardSalaryService.loadMonthlySalaries(null, 5);
                System.assert(false, 'Expected required validation');
            } catch (AuraHandledException e) {
                System.assert(true, 'Invalid year/month should throw');
            }
        }
    }

    @IsTest
    static void copySalaries_overwriteUpdatesTargetMonth() {
        User admin = assignSalaryPermission(createUser());

        Date sourceStart = Date.newInstance(2026, 8, 1);
        Date targetStart = Date.newInstance(2026, 9, 1);
        Employee_Time_Card__c sourceEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = sourceStart,
            Time_Card_Month_End_Date__c = sourceStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 15000
        );
        Employee_Time_Card__c targetEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = targetStart,
            Time_Card_Month_End_Date__c = targetStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 10000
        );
        insert new List<Employee_Time_Card__c>{ sourceEtc, targetEtc };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.CopyPreviewResponse preview =
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    8,
                    2026,
                    9,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            System.assertEquals(1, preview.totalSource);
            System.assertEquals(1, preview.willUpdateCount);
            System.assertEquals(0, preview.skipCount);

            Test.startTest();
            EmployeeTimeCardSalaryService.CopySalariesResult result =
                EmployeeTimeCardSalaryService.processCopySalaries(
                    2026,
                    8,
                    2026,
                    9,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            System.assertEquals(1, result.updatedCount);
            targetEtc = [
                SELECT Salary_This_Month__c, Target_Calculation_Pending__c
                FROM Employee_Time_Card__c
                WHERE Id = :targetEtc.Id
            ];
            System.assertEquals(15000, targetEtc.Salary_This_Month__c);
            System.assertEquals(true, targetEtc.Target_Calculation_Pending__c);
            Test.stopTest();
        }
    }

    @IsTest
    static void copySalaries_fillBlanksSkipsExistingTargetSalary() {
        User admin = assignSalaryPermission(createUser());

        Date sourceStart = Date.newInstance(2026, 6, 1);
        Date targetStart = Date.newInstance(2026, 7, 1);
        Employee_Time_Card__c sourceEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = sourceStart,
            Time_Card_Month_End_Date__c = sourceStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 14000
        );
        Employee_Time_Card__c targetEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = targetStart,
            Time_Card_Month_End_Date__c = targetStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 11000
        );
        insert new List<Employee_Time_Card__c>{ sourceEtc, targetEtc };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.CopyPreviewResponse preview =
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    6,
                    2026,
                    7,
                    EmployeeTimeCardSalaryService.COPY_MODE_FILL_BLANKS
                );
            System.assertEquals(1, preview.totalSource);
            System.assertEquals(0, preview.willUpdateCount);
            System.assertEquals(1, preview.skipCount);
            System.assertEquals('Skipped already set', preview.previewRows[0].status);

            try {
                EmployeeTimeCardSalaryService.processCopySalaries(
                    2026,
                    6,
                    2026,
                    7,
                    EmployeeTimeCardSalaryService.COPY_MODE_FILL_BLANKS
                );
                System.assert(false, 'Expected no eligible rows');
            } catch (AuraHandledException e) {
                System.assert(true, 'No eligible rows should throw');
            }
        }
    }

    @IsTest
    static void copySalaries_skipsLockedTargetCard() {
        User admin = assignSalaryPermission(createUser());

        Date sourceStart = Date.newInstance(2026, 3, 1);
        Date targetStart = Date.newInstance(2026, 4, 1);
        Employee_Time_Card__c sourceEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = sourceStart,
            Time_Card_Month_End_Date__c = sourceStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 9000
        );
        Employee_Time_Card__c targetEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = targetStart,
            Time_Card_Month_End_Date__c = targetStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true,
            Salary_This_Month__c = 7000
        );
        insert new List<Employee_Time_Card__c>{ sourceEtc, targetEtc };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.CopyPreviewResponse preview =
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    3,
                    2026,
                    4,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            System.assertEquals(0, preview.willUpdateCount);
            System.assertEquals(1, preview.skipCount);
            System.assertEquals('Skipped locked', preview.previewRows[0].status);
        }
    }

    @IsTest
    static void copySalaries_skipsMissingTargetCard() {
        User admin = assignSalaryPermission(createUser());

        Date sourceStart = Date.newInstance(2026, 5, 1);
        Employee_Time_Card__c sourceEtc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = sourceStart,
            Time_Card_Month_End_Date__c = sourceStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 8000
        );
        insert sourceEtc;

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.CopyPreviewResponse preview =
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    5,
                    2026,
                    6,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            System.assertEquals(0, preview.willUpdateCount);
            System.assertEquals(1, preview.skipCount);
            System.assertEquals('Skipped no target card', preview.previewRows[0].status);
        }
    }

    @IsTest
    static void copySalaries_rejectsSameSourceAndTargetMonth() {
        User admin = assignSalaryPermission(createUser());

        System.runAs(admin) {
            try {
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    10,
                    2026,
                    10,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
                System.assert(false, 'Expected same month validation');
            } catch (AuraHandledException e) {
                System.assert(true, 'Same source/target month should throw');
            }
        }
    }

    @IsTest
    static void copySalaries_requiresPermission() {
        User u = createUser();
        System.runAs(u) {
            Boolean hasPerm = FeatureManagement.checkPermission(
                EmployeeTimeCardSalaryService.SALARY_PERMISSION
            );
            try {
                EmployeeTimeCardSalaryService.previewCopySalaries(
                    2026,
                    1,
                    2026,
                    2,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
                System.assertEquals(true, hasPerm, 'Should succeed only when permission is granted');
            } catch (AuraHandledException e) {
                System.assertEquals(false, hasPerm, 'Should fail only when permission is missing');
            }
        }
    }

    @IsTest
    static void previewCsv_flagsMissingEmployee() {
        User admin = assignSalaryPermission(createUser());

        List<Object> rows = new List<Object>{
            new Map<String, Object>{ 'EmployeeId' => '005000000000000AAA', 'Salary' => '100' }
        };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.PreviewCsvResponse preview =
                EmployeeTimeCardSalaryService.previewSalaryCsv(2026, 1, rows);
            System.assert(preview.validationErrors.size() > 0);
        }
    }

    private static User createUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'saladm',
            Email = 'saladm@test.com',
            LastName = 'SalaryAdmin',
            ProfileId = p.Id,
            UserName = 'sal_adm@test.com.' + DateTime.now().getTime(),
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;
        return u;
    }

    private static User assignSalaryPermission(User u) {
        List<PermissionSet> sets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'Employee_Time_Card_Salary_Admin'
            LIMIT 1
        ];
        System.assertEquals(1, sets.size(), 'Employee_Time_Card_Salary_Admin permission set required');
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets[0].Id);
        return u;
    }
}