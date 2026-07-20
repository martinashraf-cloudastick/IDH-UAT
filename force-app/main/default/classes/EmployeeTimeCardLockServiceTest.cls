@IsTest
private class EmployeeTimeCardLockServiceTest {

    @IsTest
    static void getMonthLockStatus_countsLockedAndUnlocked() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 2, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = false
        );

        EmployeeTimeCardLockService.MonthLockStatusResult status =
            EmployeeTimeCardLockService.getMonthLockStatus(2026, 2);
        System.assertEquals('UNLOCKED', status.statusCode);
        System.assertEquals(1, status.totalCards);
        System.assertEquals('unlock', status.suggestedAction);
    }

    @IsTest
    static void processScope_emptyReturnsZeroCounts() {
        EmployeeTimeCardLockService.ProcessResult result =
            EmployeeTimeCardLockService.processScope(new List<Id>(), 2026, 1, true);
        System.assertEquals(0, result.etcCheckboxUpdated);
        System.assertEquals(0, result.etcLockFailures);
    }

    @IsTest
    static void processScope_lockAndUnlockEtcCheckbox() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 10, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );
        insert etc;

        EmployeeTimeCardLockService.processScope(new List<Id>{ etc.Id }, 2026, 10, true);
        etc = [
            SELECT Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(true, etc.Do_Not_Calculate_Targets__c);

        EmployeeTimeCardLockService.processScope(new List<Id>{ etc.Id }, 2026, 10, false);
        etc = [
            SELECT Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, etc.Do_Not_Calculate_Targets__c);
    }

    @IsTest
    static void processScope_lockMultipleEtcInChunks() {
        User u1 = createUser();
        User u2 = createUser();
        Date monthStart = Date.newInstance(2026, 12, 1);
        List<Employee_Time_Card__c> cards = new List<Employee_Time_Card__c>{
            new Employee_Time_Card__c(
                Employee__c = u1.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
            ),
            new Employee_Time_Card__c(
                Employee__c = u2.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
            )
        };
        insert cards;
        List<Id> ids = new List<Id>{ cards[0].Id, cards[1].Id };

        EmployeeTimeCardLockService.ProcessResult result =
            EmployeeTimeCardLockService.processScope(ids, 2026, 12, true);
        System.assertEquals(2, result.etcCheckboxUpdated);
    }

    @IsTest
    static void processScope_unlockClearsCheckbox() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 1, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );
        insert etc;

        EmployeeTimeCardLockService.processScope(new List<Id>{ etc.Id }, 2026, 1, false);
        etc = [
            SELECT Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(false, etc.Do_Not_Calculate_Targets__c);
    }

    @IsTest
    static void sliceList_coversEdgeCases() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 3, 1);
        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );
        insert etc;
        List<Id> ids = new List<Id>{ etc.Id };

        System.assertEquals(0, EmployeeTimeCardLockService.sliceList(ids, 5, 10).size());
        System.assertEquals(1, EmployeeTimeCardLockService.sliceList(ids, 0, 1).size());
    }

    @IsTest
    static void getMonthLockStatus_includesInactiveEmployeeCard() {
        User u = createUser(false);
        Date monthStart = Date.newInstance(2026, 3, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );

        EmployeeTimeCardLockService.MonthLockStatusResult status =
            EmployeeTimeCardLockService.getMonthLockStatus(2026, 3);
        System.assertEquals(1, status.totalCards);
        System.assertEquals('LOCKED', status.statusCode);
    }

    @IsTest
    static void getMonthLockStatus_includesCardWithNonStandardEndDate() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 3, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 3, 15),
            Do_Not_Calculate_Targets__c = false
        );

        EmployeeTimeCardLockService.MonthLockStatusResult status =
            EmployeeTimeCardLockService.getMonthLockStatus(2026, 3);
        System.assertEquals(1, status.totalCards);
        System.assertEquals('UNLOCKED', status.statusCode);
    }

    @IsTest
    static void getBatchJobStatus_returnsCompletedAfterQueueable() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 4, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );

        Test.startTest();
        Id jobId = System.enqueueJob(new EmployeeTimeCardMonthLockQueueable(2026, 4, true));
        Test.stopTest();

        EmployeeTimeCardLockService.BatchJobStatusResult status =
            EmployeeTimeCardLockService.getBatchJobStatus(String.valueOf(jobId));
        System.assertEquals(true, status.isComplete);
        System.assertEquals(true, status.isSuccess);
        System.assertEquals(100, status.percentComplete);
    }

    @IsTest
    static void getAffectedEmployees_returnsLockedEmployeesForMonth() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 5, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );

        List<EmployeeTimeCardLockService.AffectedEmployeeRow> rows =
            EmployeeTimeCardLockService.getAffectedEmployees(2026, 5, true);
        System.assertEquals(1, rows.size());
        System.assertEquals(u.Id, rows[0].employeeId);
    }

    @IsTest
    static void getAffectedTimeCards_returnsLockedCardsForMonth() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 8, 1);
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
            Do_Not_Calculate_Targets__c = true
        );

        List<EmployeeTimeCardLockService.AffectedTimeCardRow> rows =
            EmployeeTimeCardLockService.getAffectedTimeCards(2026, 8, true, 40);
        System.assertEquals(1, rows.size());
        System.assertNotEquals(null, rows[0].timeCardId);
        System.assertEquals(u.Id, rows[0].employeeId);
    }

    @IsTest
    static void getBatchJobStatus_blankJobId() {
        EmployeeTimeCardLockService.BatchJobStatusResult status =
            EmployeeTimeCardLockService.getBatchJobStatus('');
        System.assertEquals(true, status.isComplete);
        System.assertEquals(false, status.isSuccess);
    }

    @IsTest
    static void getBatchJobStatus_unknownJobId() {
        EmployeeTimeCardLockService.BatchJobStatusResult status =
            EmployeeTimeCardLockService.getBatchJobStatus('707000000000000AAA');
        System.assertEquals('NotFound', status.status);
        System.assertEquals(true, status.isComplete);
    }

    @IsTest
    static void getAffectedEmployees_returnsUnlockedAndDedupes() {
        User u = createUser();
        Date monthStart = Date.newInstance(2026, 6, 1);
        insert new List<Employee_Time_Card__c>{
            new Employee_Time_Card__c(
                Employee__c = u.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
                Do_Not_Calculate_Targets__c = false
            ),
            new Employee_Time_Card__c(
                Employee__c = u.Id,
                Time_Card_Month_Start_Date__c = monthStart,
                Time_Card_Month_End_Date__c = Date.newInstance(2026, 6, 15),
                Do_Not_Calculate_Targets__c = false
            )
        };

        List<EmployeeTimeCardLockService.AffectedEmployeeRow> rows =
            EmployeeTimeCardLockService.getAffectedEmployees(2026, 6, false);
        System.assertEquals(1, rows.size());
    }

    @IsTest
    static void batchStatusHelpers_coverLabelsAndPercents() {
        System.assertEquals(true, EmployeeTimeCardLockService.isTerminalBatchStatus('Completed'));
        System.assertEquals(false, EmployeeTimeCardLockService.isTerminalBatchStatus('Processing'));
        System.assertEquals(0, EmployeeTimeCardLockService.calculateBatchPercent(null));
        System.assert(
            EmployeeTimeCardLockService.buildBatchStatusLabel(null, 0).contains('Waiting')
        );

        User u = createUser();
        insert new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 1, 15),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 1, 31)
        );

        Test.startTest();
        Id jobId = System.enqueueJob(new EmployeeTimeCardMonthLockQueueable(2026, 1, false));
        Test.stopTest();

        AsyncApexJob job = [
            SELECT Status, JobItemsProcessed, TotalJobItems, NumberOfErrors, ExtendedStatus
            FROM AsyncApexJob
            WHERE Id = :jobId
            LIMIT 1
        ];
        Integer pct = EmployeeTimeCardLockService.calculateBatchPercent(job);
        System.assertEquals(100, pct);
        System.assert(
            String.isNotBlank(EmployeeTimeCardLockService.buildBatchStatusLabel(job, pct))
        );
    }

    private static User createUser() {
        return createUser(true);
    }

    private static User createUser(Boolean isActive) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'etcSvc',
            Email = 'etcsvc@test.com',
            LastName = 'LockSvc',
            ProfileId = p.Id,
            IsActive = isActive,
            UserName = 'etc_svc@test.com.' + DateTime.now().getTime(),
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