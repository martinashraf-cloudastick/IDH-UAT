@IsTest
private class EmployeeTimeCardSharingServiceTest {

    @TestSetup
    static void setupData() {
        upsert new Trigger_Enabler__c(
            Name = 'Employee_Time_Card__c',
            Is_After_Insert__c = true,
            Is_After_Update__c = true
        );
    }

    @IsTest
    static void insertSharesWithEmployeeAndManager() {
        User manager = createUser('mgr');
        User employee = createUser('emp');
        employee.ManagerId = manager.Id;
        update employee;

        Employee_Time_Card__c etc = buildTimeCard(employee.Id);
        insert etc;

        Set<Id> granteeIds = loadManualGranteeIds(etc.Id);
        System.assert(granteeIds.contains(employee.Id), 'Employee should receive manual share');
        System.assert(granteeIds.contains(manager.Id), 'Manager should receive manual share');
    }

    @IsTest
    static void updateEmployeeRebuildsShares() {
        User firstManager = createUser('mgr1');
        User secondManager = createUser('mgr2');
        User firstEmployee = createUser('emp1');
        firstEmployee.ManagerId = firstManager.Id;
        update firstEmployee;

        User secondEmployee = createUser('emp2');
        secondEmployee.ManagerId = secondManager.Id;
        update secondEmployee;

        Employee_Time_Card__c etc = buildTimeCard(firstEmployee.Id);
        insert etc;

        etc.Employee__c = secondEmployee.Id;
        update etc;

        Set<Id> granteeIds = loadManualGranteeIds(etc.Id);
        System.assert(granteeIds.contains(secondEmployee.Id), 'New employee should receive share');
        System.assert(granteeIds.contains(secondManager.Id), 'New manager should receive share');
        System.assert(!granteeIds.contains(firstEmployee.Id), 'Old employee share should be removed');
        System.assert(!granteeIds.contains(firstManager.Id), 'Old manager share should be removed');
    }

    @IsTest
    static void directManagerOnlyNotFullChain() {
        User grandManager = createUser('grandmgr');
        User directManager = createUser('directmgr');
        User employee = createUser('chainemp');

        directManager.ManagerId = grandManager.Id;
        update directManager;

        employee.ManagerId = directManager.Id;
        update employee;

        Employee_Time_Card__c etc = buildTimeCard(employee.Id);
        insert etc;

        Set<Id> granteeIds = loadManualGranteeIds(etc.Id);
        System.assert(granteeIds.contains(employee.Id), 'Employee should receive manual share');
        System.assert(granteeIds.contains(directManager.Id), 'Direct manager should receive manual share');
        System.assert(!granteeIds.contains(grandManager.Id), 'Skip-level manager should not receive manual share');

        for (Employee_Time_Card__Share shareRecord : [
            SELECT UserOrGroupId
            FROM Employee_Time_Card__Share
            WHERE ParentId = :etc.Id
            AND RowCause = :Schema.Employee_Time_Card__Share.RowCause.Manual
        ]) {
            String prefix = String.valueOf(shareRecord.UserOrGroupId).substring(0, 3);
            System.assertEquals('005', prefix, 'Shares should be user-only, not manager groups');
        }
    }

    @IsTest
    static void batchRecalculatesExistingShares() {
        User manager = createUser('batchmgr');
        User employee = createUser('batchemp');
        employee.ManagerId = manager.Id;
        update employee;

        Employee_Time_Card__c etc = buildTimeCard(employee.Id);
        insert etc;
        delete [
            SELECT Id
            FROM Employee_Time_Card__Share
            WHERE ParentId = :etc.Id
            AND RowCause = :Schema.Employee_Time_Card__Share.RowCause.Manual
        ];

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardSharingBatch(), 200);
        Test.stopTest();

        Set<Id> granteeIds = loadManualGranteeIds(etc.Id);
        System.assert(granteeIds.contains(employee.Id), 'Batch should recreate employee share');
        System.assert(granteeIds.contains(manager.Id), 'Batch should recreate manager share');
    }

    private static Employee_Time_Card__c buildTimeCard(Id employeeId) {
        Date monthStart = Date.newInstance(2026, 6, 1);
        return new Employee_Time_Card__c(
            Employee__c = employeeId,
            Time_Card_Month_Start_Date__c = monthStart,
            Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1)
        );
    }

    private static Set<Id> loadManualGranteeIds(Id timeCardId) {
        Set<Id> granteeIds = new Set<Id>();
        for (Employee_Time_Card__Share shareRecord : [
            SELECT UserOrGroupId
            FROM Employee_Time_Card__Share
            WHERE ParentId = :timeCardId
            AND RowCause = :Schema.Employee_Time_Card__Share.RowCause.Manual
        ]) {
            granteeIds.add(shareRecord.UserOrGroupId);
        }
        return granteeIds;
    }

    private static User createUser(String suffix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String uniqueToken = String.valueOf(DateTime.now().getTime()) + String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = suffix.left(8),
            Email = suffix + uniqueToken + '@test.com',
            LastName = suffix,
            ProfileId = p.Id,
            UserName = suffix + uniqueToken + '@test.com.idh',
            External_Id__c = 'ETC_SHARE_' + suffix + '_' + uniqueToken,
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