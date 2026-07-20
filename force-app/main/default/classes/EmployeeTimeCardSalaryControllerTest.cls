@IsTest
private class EmployeeTimeCardSalaryControllerTest {

    @IsTest
    static void controllerDelegatesToService() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 2, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );

        System.runAs(u) {
            Boolean hasPerm = FeatureManagement.checkPermission(
                EmployeeTimeCardSalaryService.SALARY_PERMISSION
            );
            try {
                EmployeeTimeCardSalaryController.loadMonthlySalaries(2026, 2);
                System.assertEquals(true, hasPerm, 'Should succeed only when permission is granted');
            } catch (AuraHandledException e) {
                System.assertEquals(false, hasPerm, 'Should fail only when permission is missing');
            }
        }
    }

    @IsTest
    static void controllerLoad_withPermission() {
        User admin = assignSalaryPermission(createUser());
        Date monthStart = Date.newInstance(2026, 5, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = admin.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Salary_This_Month__c = 7000
        );
        insert etc;

        System.runAs(admin) {
            List<EmployeeTimeCardSalaryService.SalaryRow> rows =
                EmployeeTimeCardSalaryController.loadMonthlySalaries(2026, 5);
            System.assertEquals(1, rows.size());

            EmployeeTimeCardSalaryService.SalaryUpdate upd =
                new EmployeeTimeCardSalaryService.SalaryUpdate();
            upd.timeCardId = etc.Id;
            upd.salary = 7500;

            Test.startTest();
            EmployeeTimeCardSalaryController.saveSalaryUpdates(
                new List<EmployeeTimeCardSalaryService.SalaryUpdate>{ upd }
            );
            List<Object> csvRows = new List<Object>{
                new Map<String, Object>{ 'EmployeeId' => admin.Id, 'Salary' => '8000' }
            };
            EmployeeTimeCardSalaryController.previewSalaryCsv(2026, 5, csvRows);
            EmployeeTimeCardSalaryController.processSalaryCsv(2026, 5, csvRows);
            Test.stopTest();
        }
    }

    @IsTest
    static void controllerCopyDelegatesToService() {
        User admin = assignSalaryPermission(createUser());

        Date sourceStart = Date.newInstance(2026, 8, 1);
        Date targetStart = Date.newInstance(2026, 9, 1);
        insert new List<Employee_Time_Card__c>{
            new Employee_Time_Card__c(
                Employee__c = admin.Id,
                Time_Card_Month_Start_Date__c = sourceStart,
                Time_Card_Month_End_Date__c = sourceStart.addMonths(1).addDays(-1),
                Salary_This_Month__c = 15000
            ),
            new Employee_Time_Card__c(
                Employee__c = admin.Id,
                Time_Card_Month_Start_Date__c = targetStart,
                Time_Card_Month_End_Date__c = targetStart.addMonths(1).addDays(-1),
                Salary_This_Month__c = 10000
            )
        };

        System.runAs(admin) {
            EmployeeTimeCardSalaryService.CopyPreviewResponse preview =
                EmployeeTimeCardSalaryController.previewCopySalaries(
                    2026,
                    8,
                    2026,
                    9,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            System.assertEquals(1, preview.willUpdateCount);

            Test.startTest();
            EmployeeTimeCardSalaryService.CopySalariesResult result =
                EmployeeTimeCardSalaryController.processCopySalaries(
                    2026,
                    8,
                    2026,
                    9,
                    EmployeeTimeCardSalaryService.COPY_MODE_OVERWRITE
                );
            Test.stopTest();

            System.assertEquals(1, result.updatedCount);
        }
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

    private static User createUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'salctl',
            Email = 'salctl@test.com',
            LastName = 'SalaryCtl',
            ProfileId = p.Id,
            UserName = 'sal_ctl@test.com.' + DateTime.now().getTime(),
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