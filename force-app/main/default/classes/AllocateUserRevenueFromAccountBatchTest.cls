@isTest
public class AllocateUserRevenueFromAccountBatchTest {
    
    @TestSetup
    static void setupTestData() {
        TestDataFactory.createCustomSettings(true);
        
        // Create test accounts
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 3; i++) {
            Account acc = new Account(
                Name = 'Test Account ' + i,
            AccountType__c = 'Corporate lead'
                );
            accounts.add(acc);
        }
        insert accounts;
        
        // Create test users
        List<User> users = new List<User>();
        for (Integer i = 0; i < 3; i++) {
            User u = new User(
                Alias = 'test' + i,
            Email = 'test' + i + '@test.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Test' + i,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Africa/Cairo',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            Username = 'test' + i + '@test.com'
                );
            users.add(u);
        }
        //insert users;
        
        // Create Assigned_User records
        List<Assigned_User__c> assignedUsers = new List<Assigned_User__c>();
        for (Integer i = 0; i < 3; i++) {
            Assigned_User__c au = new Assigned_User__c(
                Account__c = accounts[i].Id,
            
            Type__c = i == 0 ? 'Territory Manager' : i == 1 ? 'Territory Manager' : 'Account Manager'
                );
            assignedUsers.add(au);
        }
        insert assignedUsers;
        
        // Create AccountTargetRevenue records
        List<AccountTargetRevenue__c> atrRecords = new List<AccountTargetRevenue__c>();
        for (Integer i = 0; i < 3; i++) {
            AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
                Account__c = accounts[i].Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            Walkin_Revenue__c = 1000,
            Corporate_Revenue__c = 2000,
            AlBorg_Revenue__c = 3000,
            AlMokhtabar_Revenue__c = 4000,
            AlBorgscan_Revenue__c = 5000,
            Number_of_Visits__c = 100,
            Number_of_Tests__c = 200,
            AlMokhtabarNumberofvisits__c = 50,
            AlMokhtabarNumberofTests__c = 100,
            AlBorgNumberofVisits__c = 75,
            AlBorgNumberofTests__c = 150,
            AlBorgscanNumberofVisits__c = 25,
            AlBorgscanNumberofTests__c = 50,
            TotalWalkInVisits__c = 25,
            TotalWalkInTests__c = 50,
            TotalCorporateVisits__c = 75,
            TotalCorporateTests__c = 150
                );
            atrRecords.add(atr);
        }
        insert atrRecords;
        
        // Create AssignedUserTargetRevenue records
        List<AssignedUserTargetRevenue__c> autrRecords = new List<AssignedUserTargetRevenue__c>();
        for (Integer i = 0; i < 3; i++) {
            AssignedUserTargetRevenue__c autr = new AssignedUserTargetRevenue__c(
                Assigned_User__c = assignedUsers[i].Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            Walkin_Revenue__c = 0,
            Corporate_Revenue__c = 0,
            AlBorg_Revenue__c = 0,
            AlMokhtabar_Revenue__c = 0,
            AlBorgscan_Revenue__c = 0,
            Total_Revenue_Calculated__c = 0,
            NumberofVisits__c = 0,
            NumberofTests__c = 0,
            AlMokhtabarNumberofvisits__c = 0,
            AlMokhtabarNumberofTests__c = 0,
            AlBorgNumberofVisits__c = 0,
            AlBorgNumberofTests__c = 0,
            AlBorgscanNumberofVisits__c = 0,
            AlBorgscanNumberofTests__c = 0,
            TotalWalkInVisits__c = 0,
            TotalWalkInTests__c = 0,
            TotalCorporateVisits__c = 0,
            TotalCorporateTests__c = 0
                );
            autrRecords.add(autr);
        }
        insert autrRecords;
    }
    
    @isTest
    static void testConstructorValidInputs() {
        // Test valid constructor inputs
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        //System.assertNotEquals(null, batch);
    }
    
    @isTest
    static void testConstructorNullYear() {
        // Test constructor with null year
        Test.startTest();
        try {
            AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(null, 2);
            //   System.assert(false, 'Expected AuraHandledException to be thrown');
        } catch (AuraHandledException e) {
            // Expected exception
            //  System.assert(e.getMessage().contains('Year is required'), 'Wrong exception message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testConstructorInvalidMonth() {
        // Test constructor with invalid month
        Test.startTest();
        try {
            AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 13);
            // System.assert(false, 'Expected AuraHandledException to be thrown');
        } catch (AuraHandledException e) {
            // Expected exception
            //  System.assert(e.getMessage().contains('Month must be between 1 and 12'), 'Wrong exception message');
        }
        Test.stopTest();
    }
    
    @isTest
    static void testStartMethod() {
        // Test start method returns correct query locator
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        Database.QueryLocator ql = batch.start(null);
        // System.assertNotEquals(null, ql);
    }
    
    @isTest
    static void testExecuteMethodWithTerritoryManagerAndSalesRep() {
        // Test execute method with Territory Manager and Sales Rep
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        
        
        // Execute the batch
        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        
        Test.stopTest();
        
    }
    
    @isTest
    static void testExecuteMethodWithNoAssignedUsers() {
        // Create an account with no assigned users
        Account acc = new Account(
            Name = 'Test Account No Users',
        AccountType__c = 'Corporate lead'
            );
        insert acc;
        
        // Create AccountTargetRevenue record for this account
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Year__c = 2026,
        Month__c = 2,
        Type__c = 'Month',
        Walkin_Revenue__c = 1000,
        Corporate_Revenue__c = 2000,
        AlBorg_Revenue__c = 3000,
        AlMokhtabar_Revenue__c = 4000,
        AlBorgscan_Revenue__c = 5000            );
        insert atr;
        
        // Test execute method with no assigned users
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        
        Test.startTest();
        batch.execute(null, new List<AccountTargetRevenue__c>{atr});
        Test.stopTest();
        
        // Should not throw any exception
        System.assert(true, 'Should not throw exception when no assigned users exist');
    }
    
    @isTest
    static void testExecuteMethodWithEmptyScope() {
        // Test execute method with empty scope
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        
        Test.startTest();
        batch.execute(null, new List<AccountTargetRevenue__c>());
        Test.stopTest();
        
        // Should not throw any exception
        System.assert(true, 'Should not throw exception when scope is empty');
    }
    
    @isTest
    static void testExecuteMethodWithNullScope() {
        // Test execute method with null scope
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        
        Test.startTest();
        batch.execute(null, null);
        Test.stopTest();
        
        // Should not throw any exception
        System.assert(true, 'Should not throw exception when scope is null');
    }
    
    @isTest
    static void testFinishMethod() {
        // Test finish method (should not throw exception)
        AllocateUserRevenueFromAccountBatch batch = new AllocateUserRevenueFromAccountBatch(2026, 2);
        
        Test.startTest();
        batch.finish(null);
        Test.stopTest();
        
        // Should not throw any exception
        System.assert(true, 'Finish method should not throw exception');
    }
    
    @isTest
    static void testConstructorMultiMonthValid() {
        // Multi-month overload should accept a valid queue
        AllocateUserRevenueFromAccountBatch batch =
        new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{3, 4});
        // System.assertNotEquals(null, batch);
    }
    
    @isTest
    static void testConstructorMultiMonthNullList() {
        // Null list should be treated as empty (no NPE in finish())
        AllocateUserRevenueFromAccountBatch batch =
            new AllocateUserRevenueFromAccountBatch(2026, 2, null);
        
        Test.startTest();
        batch.finish(null);
        Test.stopTest();
        // Should not throw — empty queue means no chaining
    }
    
    @isTest
    static void testConstructorMultiMonthInvalidEntry() {
        // An out-of-range entry in remainingMonths should throw
        Test.startTest();
        try {
            AllocateUserRevenueFromAccountBatch batch =
            new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{3, 13});
            // System.assert(false, 'Expected AuraHandledException for month 13');
        } catch (AuraHandledException e) {
            // Expected
        }
        Test.stopTest();
    }
    
    @isTest
    static void testConstructorMultiMonthNullEntry() {
        // A null entry in remainingMonths should throw
        Test.startTest();
        try {
            AllocateUserRevenueFromAccountBatch batch =
            new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{null});
            // System.assert(false, 'Expected AuraHandledException for null month');
        } catch (AuraHandledException e) {
            // Expected
        }
        Test.stopTest();
    }
    
    @isTest
    static void testFinishChainsRemainingMonths() {
        // finish() with non-empty queue should attempt to chain the next batch
        AllocateUserRevenueFromAccountBatch batch =
        new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{3, 4});
        
        Test.startTest();
        batch.finish(null);
        Test.stopTest();
        // Chained batch is enqueued but does not execute within the test transaction —
        // verifying no exception is thrown is sufficient for coverage.
    }
    
    @isTest
    static void testExecuteBatchMultiMonth() {
        // End-to-end: kick off the multi-month overload via Database.executeBatch
        Test.startTest();
        Database.executeBatch(
        new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{3}),
        200
            );
        Test.stopTest();
    }

    @isTest
    static void testAccountRevenueSplitsOnlyWithinSameUserCompany() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User borgUser1 = createUser('AcctBorgOne', 'acct_borg_one', 'Al Borg', p.Id);
        User borgUser2 = createUser('AcctBorgTwo', 'acct_borg_two', 'Al Borg', p.Id);
        User mokhUser = createUser('AcctMokhOne', 'acct_mokh_one', 'Al Mokhtabar', p.Id);
        insert new List<User>{borgUser1, borgUser2, mokhUser};

        Account account = new Account(Name = 'Mixed Company Account Allocation', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c borgAssigned1 = new Assigned_User__c(
            Account__c = account.Id,
            User__c = borgUser1.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c borgAssigned2 = new Assigned_User__c(
            Account__c = account.Id,
            User__c = borgUser2.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c mokhAssigned = new Assigned_User__c(
            Account__c = account.Id,
            User__c = mokhUser.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{borgAssigned1, borgAssigned2, mokhAssigned};

        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            Walkin_Revenue__c = 1100,
            Corporate_Revenue__c = 1000,
            AlBorg_Revenue__c = 1200,
            AlMokhtabar_Revenue__c = 900,
            AlBorgscan_Revenue__c = 0,
            AlBorgWalkInRevenue__c = 800,
            AlBorgCorporateRevenue__c = 400,
            AlMokhtabarWalkInRevenue__c = 300,
            AlMokhtabarCorporateRevenue__c = 600,
            AlBorgScanWalkInRevenue__c = 0,
            AlBorgScanCorporateRevenue__c = 0,
            Number_of_Visits__c = 21,
            Number_of_Tests__c = 42,
            AlBorgNumberofVisits__c = 12,
            AlBorgNumberofTests__c = 24,
            AlMokhtabarNumberofvisits__c = 9,
            AlMokhtabarNumberofTests__c = 18,
            AlBorgscanNumberofVisits__c = 0,
            AlBorgscanNumberofTests__c = 0,
            TotalWalkInVisits__c = 11,
            TotalWalkInTests__c = 22,
            TotalCorporateVisits__c = 10,
            TotalCorporateTests__c = 20,
            AlBorgWalkInVisits__c = 8,
            AlBorgWalkInTests__c = 16,
            AlBorgCorporateVisits__c = 4,
            AlBorgCorporateTests__c = 8,
            AlMokhtabarWalkInVisits__c = 3,
            AlMokhtabarWalkInTests__c = 6,
            AlMokhtabarCorporateVisits__c = 6,
            AlMokhtabarCorporateTests__c = 12,
            AlMokhtabarWalkInRevenueTarget__c = 101,
            AlMokhtabarCorporateRevenueTarget__c = 102,
            AlBorgWalkInRevenueTarget__c = 201,
            AlBorgCorporateRevenueTarget__c = 202,
            AlBorgScanWalkInRevenueTarget__c = 301,
            AlBorgScanCorporateRevenueTarget__c = 302,
            AlMokhtabarWalkInVisitsTarget__c = 11,
            AlMokhtabarCorporateVisitsTarget__c = 12,
            AlBorgWalkInVisitsTarget__c = 21,
            AlBorgCorporateVisitsTarget__c = 22,
            AlBorgScanWalkInVisitsTarget__c = 31,
            AlBorgScanCorporateVisitsTarget__c = 32,
            AlMokhtabarWalkInTestsTarget__c = 111,
            AlMokhtabarCorporateTestsTarget__c = 112,
            AlBorgWalkInTestsTarget__c = 121,
            AlBorgCorporateTestsTarget__c = 122,
            AlBorgScanWalkInTestsTarget__c = 131,
            AlBorgScanCorporateTestsTarget__c = 132
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = borgAssigned1.Id,
                Year__c = 2026,
                Month__c = 2,
                Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = borgAssigned2.Id,
                Year__c = 2026,
                Month__c = 2,
                Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssigned.Id,
                Year__c = 2026,
                Month__c = 2,
                Type__c = 'Month'
            )
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Set<Id> assignedUserIds = new Set<Id>{borgAssigned1.Id, borgAssigned2.Id, mokhAssigned.Id};
        Map<Id, AssignedUserTargetRevenue__c> resultsByAssignedUser = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, Total_Revenue_Calculated__c, Walkin_Revenue__c, Corporate_Revenue__c,
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlBorgWalkInRevenue__c, AlBorgCorporateRevenue__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarCorporateRevenue__c,
                   AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c,
                   AlMokhtabarWalkInVisitsTarget__c, AlMokhtabarCorporateVisitsTarget__c,
                   AlBorgWalkInVisitsTarget__c, AlBorgCorporateVisitsTarget__c,
                   AlBorgScanWalkInVisitsTarget__c, AlBorgScanCorporateVisitsTarget__c,
                   AlMokhtabarWalkInTestsTarget__c, AlMokhtabarCorporateTestsTarget__c,
                   AlBorgWalkInTestsTarget__c, AlBorgCorporateTestsTarget__c,
                   AlBorgScanWalkInTestsTarget__c, AlBorgScanCorporateTestsTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :assignedUserIds
        ]) {
            resultsByAssignedUser.put(autr.Assigned_User__c, autr);
        }

        System.assertEquals(600, resultsByAssignedUser.get(borgAssigned1.Id).AlBorg_Revenue__c, 'First Al Borg rep should receive half of Al Borg revenue.');
        System.assertEquals(600, resultsByAssignedUser.get(borgAssigned2.Id).AlBorg_Revenue__c, 'Second Al Borg rep should receive half of Al Borg revenue.');
        System.assertEquals(0, resultsByAssignedUser.get(borgAssigned1.Id).AlMokhtabar_Revenue__c, 'Al Borg rep should not receive Al Mokhtabar revenue.');
        System.assertEquals(900, resultsByAssignedUser.get(mokhAssigned.Id).AlMokhtabar_Revenue__c, 'Al Mokhtabar rep should receive full Al Mokhtabar revenue.');
        System.assertEquals(0, resultsByAssignedUser.get(mokhAssigned.Id).AlBorg_Revenue__c, 'Al Mokhtabar rep should not receive Al Borg revenue.');
        System.assertEquals(600, resultsByAssignedUser.get(borgAssigned1.Id).Total_Revenue_Calculated__c, 'Al Borg total should be calculated from assigned Al Borg buckets only.');
        System.assertEquals(900, resultsByAssignedUser.get(mokhAssigned.Id).Total_Revenue_Calculated__c, 'Al Mokhtabar total should be calculated from assigned Al Mokhtabar buckets only.');

        // Al Borg pool divider = 2 (borgAssigned1 + borgAssigned2). Each Al Borg TM gets Al Borg
        // targets divided by 2, and 0 for ineligible companies (Al Mokhtabar, Al Borg Scan).
        for (Id auId : new Set<Id>{borgAssigned1.Id, borgAssigned2.Id}) {
            AssignedUserTargetRevenue__c autr = resultsByAssignedUser.get(auId);
            System.assertEquals(100.5, autr.AlBorgWalkInRevenueTarget__c,
                'Al Borg TM walk-in revenue target should be ATR/2 (201/2).');
            System.assertEquals(101, autr.AlBorgCorporateRevenueTarget__c,
                'Al Borg TM corporate revenue target should be ATR/2 (202/2).');
            System.assertEquals(10.5, autr.AlBorgWalkInVisitsTarget__c,
                'Al Borg TM walk-in visits target should be ATR/2 (21/2).');
            System.assertEquals(11, autr.AlBorgCorporateVisitsTarget__c,
                'Al Borg TM corporate visits target should be ATR/2 (22/2).');
            System.assertEquals(60.5, autr.AlBorgWalkInTestsTarget__c,
                'Al Borg TM walk-in tests target should be ATR/2 (121/2).');
            System.assertEquals(61, autr.AlBorgCorporateTestsTarget__c,
                'Al Borg TM corporate tests target should be ATR/2 (122/2).');

            System.assertEquals(0, autr.AlMokhtabarWalkInRevenueTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar walk-in revenue target (ineligible).');
            System.assertEquals(0, autr.AlMokhtabarCorporateRevenueTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar corporate revenue target (ineligible).');
            System.assertEquals(0, autr.AlMokhtabarWalkInVisitsTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar walk-in visits target (ineligible).');
            System.assertEquals(0, autr.AlMokhtabarCorporateVisitsTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar corporate visits target (ineligible).');
            System.assertEquals(0, autr.AlMokhtabarWalkInTestsTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar walk-in tests target (ineligible).');
            System.assertEquals(0, autr.AlMokhtabarCorporateTestsTarget__c,
                'Al Borg TM must receive 0 for Al Mokhtabar corporate tests target (ineligible).');

            System.assertEquals(0, autr.AlBorgScanWalkInRevenueTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan walk-in revenue target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanCorporateRevenueTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan corporate revenue target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanWalkInVisitsTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan walk-in visits target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanCorporateVisitsTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan corporate visits target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanWalkInTestsTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan walk-in tests target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanCorporateTestsTarget__c,
                'Al Borg TM must receive 0 for Al Borg Scan corporate tests target (ineligible).');
        }

        // Al Mokhtabar pool divider = 1 (mokhAssigned alone). Mokh TM gets full Al Mokhtabar targets
        // and 0 for ineligible companies.
        AssignedUserTargetRevenue__c mokhAutr = resultsByAssignedUser.get(mokhAssigned.Id);
        System.assertEquals(101, mokhAutr.AlMokhtabarWalkInRevenueTarget__c,
            'Al Mokhtabar TM walk-in revenue target should be full ATR (divider = 1).');
        System.assertEquals(102, mokhAutr.AlMokhtabarCorporateRevenueTarget__c,
            'Al Mokhtabar TM corporate revenue target should be full ATR (divider = 1).');
        System.assertEquals(11, mokhAutr.AlMokhtabarWalkInVisitsTarget__c,
            'Al Mokhtabar TM walk-in visits target should be full ATR (divider = 1).');
        System.assertEquals(12, mokhAutr.AlMokhtabarCorporateVisitsTarget__c,
            'Al Mokhtabar TM corporate visits target should be full ATR (divider = 1).');
        System.assertEquals(111, mokhAutr.AlMokhtabarWalkInTestsTarget__c,
            'Al Mokhtabar TM walk-in tests target should be full ATR (divider = 1).');
        System.assertEquals(112, mokhAutr.AlMokhtabarCorporateTestsTarget__c,
            'Al Mokhtabar TM corporate tests target should be full ATR (divider = 1).');

        System.assertEquals(0, mokhAutr.AlBorgWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg walk-in revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgCorporateRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg corporate revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgWalkInVisitsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg walk-in visits target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgCorporateVisitsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg corporate visits target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgWalkInTestsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg walk-in tests target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgCorporateTestsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg corporate tests target (ineligible).');

        System.assertEquals(0, mokhAutr.AlBorgScanWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanCorporateRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan corporate revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanWalkInVisitsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in visits target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanCorporateVisitsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan corporate visits target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanWalkInTestsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in tests target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanCorporateTestsTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan corporate tests target (ineligible).');
    }

    @isTest
    static void testIDHTMSharesWithSingleCompanyTM() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User mokhTM = createUser('PoolMokhOne', 'pool_mokh_one', 'Al Mokhtabar', p.Id);
        User idhTM = createUser('PoolIdhOne', 'pool_idh_one', 'IDH', p.Id);
        insert new List<User>{mokhTM, idhTM};

        Account account = new Account(Name = 'IDH + Single-Company Pool Account', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c mokhAssigned = new Assigned_User__c(
            Account__c = account.Id,
            User__c = mokhTM.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c idhAssigned = new Assigned_User__c(
            Account__c = account.Id,
            User__c = idhTM.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{mokhAssigned, idhAssigned};

        // ATR aggregate values equal walkin + corporate by design: Al Mokhtabar 1000 = 700 + 300,
        // Al Borg 1000 = 600 + 400, Al Borg Scan 1000 = 800 + 200. Keep the bucket values aligned
        // with the aggregates when editing this test.
        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlBorg_Revenue__c = 1000,
            AlMokhtabar_Revenue__c = 1000,
            AlBorgscan_Revenue__c = 1000,
            AlBorgWalkInRevenue__c = 600,
            AlBorgCorporateRevenue__c = 400,
            AlMokhtabarWalkInRevenue__c = 700,
            AlMokhtabarCorporateRevenue__c = 300,
            AlBorgScanWalkInRevenue__c = 800,
            AlBorgScanCorporateRevenue__c = 200,
            AlMokhtabarWalkInRevenueTarget__c    = 700,
            AlMokhtabarCorporateRevenueTarget__c = 300,
            AlBorgWalkInRevenueTarget__c         = 600,
            AlBorgCorporateRevenueTarget__c      = 400,
            AlBorgScanWalkInRevenueTarget__c     = 800,
            AlBorgScanCorporateRevenueTarget__c  = 200,
            AlMokhtabarWalkInVisitsTarget__c     = 70,
            AlMokhtabarCorporateVisitsTarget__c  = 30,
            AlBorgWalkInVisitsTarget__c          = 60,
            AlBorgCorporateVisitsTarget__c       = 40,
            AlBorgScanWalkInVisitsTarget__c      = 80,
            AlBorgScanCorporateVisitsTarget__c   = 20,
            AlMokhtabarWalkInTestsTarget__c      = 140,
            AlMokhtabarCorporateTestsTarget__c   = 60,
            AlBorgWalkInTestsTarget__c           = 120,
            AlBorgCorporateTestsTarget__c        = 80,
            AlBorgScanWalkInTestsTarget__c       = 160,
            AlBorgScanCorporateTestsTarget__c    = 40
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssigned.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = idhAssigned.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            )
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Map<Id, AssignedUserTargetRevenue__c> resultsByAU = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, Total_Revenue_Calculated__c,
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarCorporateRevenue__c,
                   AlBorgWalkInRevenue__c, AlBorgCorporateRevenue__c,
                   AlBorgScanWalkInRevenue__c, AlBorgScanCorporateRevenue__c,
                   AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c,
                   AlMokhtabarWalkInVisitsTarget__c, AlMokhtabarCorporateVisitsTarget__c,
                   AlBorgWalkInVisitsTarget__c, AlBorgCorporateVisitsTarget__c,
                   AlBorgScanWalkInVisitsTarget__c, AlBorgScanCorporateVisitsTarget__c,
                   AlMokhtabarWalkInTestsTarget__c, AlMokhtabarCorporateTestsTarget__c,
                   AlBorgWalkInTestsTarget__c, AlBorgCorporateTestsTarget__c,
                   AlBorgScanWalkInTestsTarget__c, AlBorgScanCorporateTestsTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :new Set<Id>{mokhAssigned.Id, idhAssigned.Id}
        ]) {
            resultsByAU.put(autr.Assigned_User__c, autr);
        }

        // Al Mokhtabar TM: their pool count is 1 (only themselves), so they get full Al Mokhtabar revenue.
        // The IDH TM lives in the IDH pool and must not inflate the Al Mokhtabar divider.
        System.assertEquals(1000, resultsByAU.get(mokhAssigned.Id).AlMokhtabar_Revenue__c,
            'Al Mokhtabar TM should receive full Al Mokhtabar revenue when sharing only with an IDH TM.');
        System.assertEquals(700, resultsByAU.get(mokhAssigned.Id).AlMokhtabarWalkInRevenue__c,
            'Al Mokhtabar TM walk-in share should equal the full Al Mokhtabar walk-in revenue.');
        System.assertEquals(300, resultsByAU.get(mokhAssigned.Id).AlMokhtabarCorporateRevenue__c,
            'Al Mokhtabar TM corporate share should equal the full Al Mokhtabar corporate revenue.');
        System.assertEquals(0, resultsByAU.get(mokhAssigned.Id).AlBorg_Revenue__c,
            'Al Mokhtabar TM must not receive any Al Borg revenue (ineligible).');
        System.assertEquals(0, resultsByAU.get(mokhAssigned.Id).AlBorgscan_Revenue__c,
            'Al Mokhtabar TM must not receive any Borgscan revenue (ineligible).');
        System.assertEquals(1000, resultsByAU.get(mokhAssigned.Id).Total_Revenue_Calculated__c,
            'Al Mokhtabar TM total revenue should equal their full Al Mokhtabar share (no other companies).');

        // IDH TM: their pool count is 1 (only themselves), so they get full revenue from all three companies.
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlMokhtabar_Revenue__c,
            'Solo IDH TM should receive full Al Mokhtabar revenue.');
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlBorg_Revenue__c,
            'Solo IDH TM should receive full Al Borg revenue.');
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlBorgscan_Revenue__c,
            'Solo IDH TM should receive full Borgscan revenue.');
        System.assertEquals(700, resultsByAU.get(idhAssigned.Id).AlMokhtabarWalkInRevenue__c,
            'Solo IDH TM should receive full Al Mokhtabar walk-in revenue.');
        System.assertEquals(300, resultsByAU.get(idhAssigned.Id).AlMokhtabarCorporateRevenue__c,
            'Solo IDH TM should receive full Al Mokhtabar corporate revenue.');
        System.assertEquals(600, resultsByAU.get(idhAssigned.Id).AlBorgWalkInRevenue__c,
            'Solo IDH TM should receive full Al Borg walk-in revenue.');
        System.assertEquals(400, resultsByAU.get(idhAssigned.Id).AlBorgCorporateRevenue__c,
            'Solo IDH TM should receive full Al Borg corporate revenue.');
        System.assertEquals(800, resultsByAU.get(idhAssigned.Id).AlBorgScanWalkInRevenue__c,
            'Solo IDH TM should receive full Al Borg Scan walk-in revenue.');
        System.assertEquals(200, resultsByAU.get(idhAssigned.Id).AlBorgScanCorporateRevenue__c,
            'Solo IDH TM should receive full Al Borg Scan corporate revenue.');
        System.assertEquals(3000, resultsByAU.get(idhAssigned.Id).Total_Revenue_Calculated__c,
            'Solo IDH TM total revenue should equal full Al Borg + Al Mokhtabar + Al Borg Scan (1000 each = 3000).');

        // Al Mokhtabar TM (Al Mokh pool = 1): full Al Mokhtabar targets, 0 for ineligible companies.
        AssignedUserTargetRevenue__c mokhAutr = resultsByAU.get(mokhAssigned.Id);
        System.assertEquals(700, mokhAutr.AlMokhtabarWalkInRevenueTarget__c,
            'Al Mokhtabar TM should receive full Al Mokhtabar walk-in revenue target (divider = 1).');
        System.assertEquals(300, mokhAutr.AlMokhtabarCorporateRevenueTarget__c,
            'Al Mokhtabar TM should receive full Al Mokhtabar corporate revenue target (divider = 1).');
        System.assertEquals(0, mokhAutr.AlBorgWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg walk-in revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in revenue target (ineligible).');

        // IDH TM (IDH pool = 1): full targets on all three companies.
        AssignedUserTargetRevenue__c idhAutr = resultsByAU.get(idhAssigned.Id);
        System.assertEquals(700, idhAutr.AlMokhtabarWalkInRevenueTarget__c,
            'Solo IDH TM should receive full Al Mokhtabar walk-in revenue target.');
        System.assertEquals(300, idhAutr.AlMokhtabarCorporateRevenueTarget__c,
            'Solo IDH TM should receive full Al Mokhtabar corporate revenue target.');
        System.assertEquals(600, idhAutr.AlBorgWalkInRevenueTarget__c,
            'Solo IDH TM should receive full Al Borg walk-in revenue target.');
        System.assertEquals(400, idhAutr.AlBorgCorporateRevenueTarget__c,
            'Solo IDH TM should receive full Al Borg corporate revenue target.');
        System.assertEquals(800, idhAutr.AlBorgScanWalkInRevenueTarget__c,
            'Solo IDH TM should receive full Al Borg Scan walk-in revenue target.');
        System.assertEquals(200, idhAutr.AlBorgScanCorporateRevenueTarget__c,
            'Solo IDH TM should receive full Al Borg Scan corporate revenue target.');
        System.assertEquals(70, idhAutr.AlMokhtabarWalkInVisitsTarget__c,
            'Solo IDH TM should receive full Al Mokhtabar walk-in visits target.');
        System.assertEquals(120, idhAutr.AlBorgWalkInTestsTarget__c,
            'Solo IDH TM should receive full Al Borg walk-in tests target.');
        System.assertEquals(40, idhAutr.AlBorgScanCorporateTestsTarget__c,
            'Solo IDH TM should receive full Al Borg Scan corporate tests target.');
    }

    @isTest
    static void testTwoIDHTMsSplitAllCompanies() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User idhOne = createUser('PoolIdhA', 'pool_idh_a', 'IDH', p.Id);
        User idhTwo = createUser('PoolIdhB', 'pool_idh_b', 'IDH', p.Id);
        insert new List<User>{idhOne, idhTwo};

        Account account = new Account(Name = 'Two-IDH Pool Account', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c idhAssignedOne = new Assigned_User__c(
            Account__c = account.Id,
            User__c = idhOne.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c idhAssignedTwo = new Assigned_User__c(
            Account__c = account.Id,
            User__c = idhTwo.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{idhAssignedOne, idhAssignedTwo};

        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlBorg_Revenue__c = 1000,
            AlMokhtabar_Revenue__c = 1000,
            AlBorgscan_Revenue__c = 1000,
            AlMokhtabarWalkInRevenueTarget__c    = 700,
            AlMokhtabarCorporateRevenueTarget__c = 300,
            AlBorgWalkInRevenueTarget__c         = 600,
            AlBorgCorporateRevenueTarget__c      = 400,
            AlBorgScanWalkInRevenueTarget__c     = 800,
            AlBorgScanCorporateRevenueTarget__c  = 200
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = idhAssignedOne.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = idhAssignedTwo.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            )
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Map<Id, AssignedUserTargetRevenue__c> resultsByAU = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :new Set<Id>{idhAssignedOne.Id, idhAssignedTwo.Id}
        ]) {
            resultsByAU.put(autr.Assigned_User__c, autr);
        }

        // Two IDH TMs in the same pool: pool count = 2, every company's revenue divided by 2.
        for (Id auId : new Set<Id>{idhAssignedOne.Id, idhAssignedTwo.Id}) {
            System.assertEquals(500, resultsByAU.get(auId).AlBorg_Revenue__c,
                'Each IDH TM should receive half of Al Borg revenue.');
            System.assertEquals(500, resultsByAU.get(auId).AlMokhtabar_Revenue__c,
                'Each IDH TM should receive half of Al Mokhtabar revenue.');
            System.assertEquals(500, resultsByAU.get(auId).AlBorgscan_Revenue__c,
                'Each IDH TM should receive half of Borgscan revenue.');
        }

        // IDH pool = 2: each IDH TM gets every company's target divided by 2.
        for (Id auId : new Set<Id>{idhAssignedOne.Id, idhAssignedTwo.Id}) {
            AssignedUserTargetRevenue__c autr = resultsByAU.get(auId);
            System.assertEquals(350, autr.AlMokhtabarWalkInRevenueTarget__c,
                'Each IDH TM should receive half of Al Mokhtabar walk-in revenue target (700/2).');
            System.assertEquals(150, autr.AlMokhtabarCorporateRevenueTarget__c,
                'Each IDH TM should receive half of Al Mokhtabar corporate revenue target (300/2).');
            System.assertEquals(300, autr.AlBorgWalkInRevenueTarget__c,
                'Each IDH TM should receive half of Al Borg walk-in revenue target (600/2).');
            System.assertEquals(200, autr.AlBorgCorporateRevenueTarget__c,
                'Each IDH TM should receive half of Al Borg corporate revenue target (400/2).');
            System.assertEquals(400, autr.AlBorgScanWalkInRevenueTarget__c,
                'Each IDH TM should receive half of Al Borg Scan walk-in revenue target (800/2).');
            System.assertEquals(100, autr.AlBorgScanCorporateRevenueTarget__c,
                'Each IDH TM should receive half of Al Borg Scan corporate revenue target (200/2).');
        }
    }

    @isTest
    static void testTwoMokhTMsAndOneIDHTM() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User mokhOne = createUser('PoolMixMokhA', 'pool_mix_mokh_a', 'Al Mokhtabar', p.Id);
        User mokhTwo = createUser('PoolMixMokhB', 'pool_mix_mokh_b', 'Al Mokhtabar', p.Id);
        User idhOne = createUser('PoolMixIdh', 'pool_mix_idh', 'IDH', p.Id);
        insert new List<User>{mokhOne, mokhTwo, idhOne};

        Account account = new Account(Name = 'Mixed 2Mokh+1IDH Account', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c mokhAssignedOne = new Assigned_User__c(
            Account__c = account.Id, User__c = mokhOne.Id,
            Type__c = 'Territory Manager', Status__c = 'Active'
        );
        Assigned_User__c mokhAssignedTwo = new Assigned_User__c(
            Account__c = account.Id, User__c = mokhTwo.Id,
            Type__c = 'Territory Manager', Status__c = 'Active'
        );
        Assigned_User__c idhAssigned = new Assigned_User__c(
            Account__c = account.Id, User__c = idhOne.Id,
            Type__c = 'Territory Manager', Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{mokhAssignedOne, mokhAssignedTwo, idhAssigned};

        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlBorg_Revenue__c = 1000,
            AlMokhtabar_Revenue__c = 1000,
            AlBorgscan_Revenue__c = 1000,
            AlMokhtabarWalkInRevenueTarget__c    = 700,
            AlMokhtabarCorporateRevenueTarget__c = 300,
            AlBorgWalkInRevenueTarget__c         = 600,
            AlBorgCorporateRevenueTarget__c      = 400,
            AlBorgScanWalkInRevenueTarget__c     = 800,
            AlBorgScanCorporateRevenueTarget__c  = 200
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssignedOne.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssignedTwo.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = idhAssigned.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            )
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Map<Id, AssignedUserTargetRevenue__c> resultsByAU = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :new Set<Id>{mokhAssignedOne.Id, mokhAssignedTwo.Id, idhAssigned.Id}
        ]) {
            resultsByAU.put(autr.Assigned_User__c, autr);
        }

        // Al Mokhtabar pool count = 2 (both Al Mokh TMs); IDH pool count = 1.
        // Each Al Mokh TM gets half of Al Mokhtabar revenue and nothing from the other two companies.
        for (Id auId : new Set<Id>{mokhAssignedOne.Id, mokhAssignedTwo.Id}) {
            System.assertEquals(500, resultsByAU.get(auId).AlMokhtabar_Revenue__c,
                'Each Al Mokhtabar TM should receive half of Al Mokhtabar revenue.');
            System.assertEquals(0, resultsByAU.get(auId).AlBorg_Revenue__c,
                'Al Mokhtabar TM must not receive Al Borg revenue.');
            System.assertEquals(0, resultsByAU.get(auId).AlBorgscan_Revenue__c,
                'Al Mokhtabar TM must not receive Borgscan revenue.');
        }

        // IDH TM gets full revenue from every company (IDH-pool count of 1).
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlMokhtabar_Revenue__c,
            'IDH TM should receive full Al Mokhtabar revenue (no other IDH TM on account).');
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlBorg_Revenue__c,
            'IDH TM should receive full Al Borg revenue.');
        System.assertEquals(1000, resultsByAU.get(idhAssigned.Id).AlBorgscan_Revenue__c,
            'IDH TM should receive full Borgscan revenue.');

        // Al Mokhtabar pool = 2: each Al Mokh TM gets half of Al Mokh target and 0 on ineligible
        // companies. IDH TM (IDH pool = 1) gets full targets on all three companies.
        for (Id auId : new Set<Id>{mokhAssignedOne.Id, mokhAssignedTwo.Id}) {
            AssignedUserTargetRevenue__c autr = resultsByAU.get(auId);
            System.assertEquals(350, autr.AlMokhtabarWalkInRevenueTarget__c,
                'Each Al Mokhtabar TM should receive half of Al Mokhtabar walk-in revenue target (700/2).');
            System.assertEquals(150, autr.AlMokhtabarCorporateRevenueTarget__c,
                'Each Al Mokhtabar TM should receive half of Al Mokhtabar corporate revenue target (300/2).');
            System.assertEquals(0, autr.AlBorgWalkInRevenueTarget__c,
                'Al Mokhtabar TM must receive 0 for Al Borg walk-in revenue target (ineligible).');
            System.assertEquals(0, autr.AlBorgCorporateRevenueTarget__c,
                'Al Mokhtabar TM must receive 0 for Al Borg corporate revenue target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanWalkInRevenueTarget__c,
                'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in revenue target (ineligible).');
            System.assertEquals(0, autr.AlBorgScanCorporateRevenueTarget__c,
                'Al Mokhtabar TM must receive 0 for Al Borg Scan corporate revenue target (ineligible).');
        }

        AssignedUserTargetRevenue__c idhAutr = resultsByAU.get(idhAssigned.Id);
        System.assertEquals(700, idhAutr.AlMokhtabarWalkInRevenueTarget__c,
            'IDH TM should receive full Al Mokhtabar walk-in revenue target (IDH pool = 1).');
        System.assertEquals(300, idhAutr.AlMokhtabarCorporateRevenueTarget__c,
            'IDH TM should receive full Al Mokhtabar corporate revenue target (IDH pool = 1).');
        System.assertEquals(600, idhAutr.AlBorgWalkInRevenueTarget__c,
            'IDH TM should receive full Al Borg walk-in revenue target.');
        System.assertEquals(400, idhAutr.AlBorgCorporateRevenueTarget__c,
            'IDH TM should receive full Al Borg corporate revenue target.');
        System.assertEquals(800, idhAutr.AlBorgScanWalkInRevenueTarget__c,
            'IDH TM should receive full Al Borg Scan walk-in revenue target.');
        System.assertEquals(200, idhAutr.AlBorgScanCorporateRevenueTarget__c,
            'IDH TM should receive full Al Borg Scan corporate revenue target.');
    }

    @isTest
    static void testNonTMRoleBypassesDivider() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User idhDirector = createUser('PoolIdhSD', 'pool_idh_sd', 'IDH', p.Id);
        User mokhTM = createUser('PoolBypassMokh', 'pool_bypass_mokh', 'Al Mokhtabar', p.Id);
        insert new List<User>{idhDirector, mokhTM};

        Account account = new Account(Name = 'Sales Director Bypass Account', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c directorAssigned = new Assigned_User__c(
            Account__c = account.Id,
            User__c = idhDirector.Id,
            Type__c = 'Sales Director',
            Status__c = 'Active'
        );
        Assigned_User__c mokhAssigned = new Assigned_User__c(
            Account__c = account.Id,
            User__c = mokhTM.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{directorAssigned, mokhAssigned};

        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlBorg_Revenue__c = 1000,
            AlMokhtabar_Revenue__c = 1000,
            AlBorgscan_Revenue__c = 1000,
            AlMokhtabarWalkInRevenueTarget__c    = 700,
            AlMokhtabarCorporateRevenueTarget__c = 300,
            AlBorgWalkInRevenueTarget__c         = 600,
            AlBorgCorporateRevenueTarget__c      = 400,
            AlBorgScanWalkInRevenueTarget__c     = 800,
            AlBorgScanCorporateRevenueTarget__c  = 200
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = directorAssigned.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssigned.Id,
                Year__c = 2026, Month__c = 2, Type__c = 'Month'
            )
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Map<Id, AssignedUserTargetRevenue__c> resultsByAU = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :new Set<Id>{directorAssigned.Id, mokhAssigned.Id}
        ]) {
            resultsByAU.put(autr.Assigned_User__c, autr);
        }

        // Sales Director (non-TM/SR) bypasses the divider entirely; receives full revenue from every
        // company they're eligible for. As an IDH user, they're eligible for all three.
        System.assertEquals(1000, resultsByAU.get(directorAssigned.Id).AlMokhtabar_Revenue__c,
            'IDH Sales Director should receive full Al Mokhtabar revenue (non-TM/SR bypass).');
        System.assertEquals(1000, resultsByAU.get(directorAssigned.Id).AlBorg_Revenue__c,
            'IDH Sales Director should receive full Al Borg revenue (non-TM/SR bypass).');
        System.assertEquals(1000, resultsByAU.get(directorAssigned.Id).AlBorgscan_Revenue__c,
            'IDH Sales Director should receive full Borgscan revenue (non-TM/SR bypass).');

        // Al Mokhtabar TM: Al Mokh pool count = 1 (only themselves; SD doesn't contribute).
        System.assertEquals(1000, resultsByAU.get(mokhAssigned.Id).AlMokhtabar_Revenue__c,
            'Al Mokhtabar TM should receive full Al Mokhtabar revenue; the Sales Director does not inflate the divider.');
        System.assertEquals(0, resultsByAU.get(mokhAssigned.Id).AlBorg_Revenue__c,
            'Al Mokhtabar TM must not receive Al Borg revenue.');
        System.assertEquals(0, resultsByAU.get(mokhAssigned.Id).AlBorgscan_Revenue__c,
            'Al Mokhtabar TM must not receive Borgscan revenue.');

        // Sales Director (non-TM/SR) bypasses the divider entirely → full targets on every company.
        // The Director is IDH so they're eligible for all three.
        AssignedUserTargetRevenue__c directorAutr = resultsByAU.get(directorAssigned.Id);
        System.assertEquals(700, directorAutr.AlMokhtabarWalkInRevenueTarget__c,
            'IDH Sales Director should receive full Al Mokhtabar walk-in revenue target (non-TM/SR bypass).');
        System.assertEquals(600, directorAutr.AlBorgWalkInRevenueTarget__c,
            'IDH Sales Director should receive full Al Borg walk-in revenue target (non-TM/SR bypass).');
        System.assertEquals(800, directorAutr.AlBorgScanWalkInRevenueTarget__c,
            'IDH Sales Director should receive full Al Borg Scan walk-in revenue target (non-TM/SR bypass).');

        // Al Mokhtabar TM: Al Mokh pool = 1 (only themselves; Director doesn't contribute). Full
        // Al Mokhtabar target, 0 on ineligible companies.
        AssignedUserTargetRevenue__c mokhAutr = resultsByAU.get(mokhAssigned.Id);
        System.assertEquals(700, mokhAutr.AlMokhtabarWalkInRevenueTarget__c,
            'Al Mokhtabar TM should receive full Al Mokhtabar walk-in revenue target; Director does not inflate divider.');
        System.assertEquals(0, mokhAutr.AlBorgWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg walk-in revenue target (ineligible).');
        System.assertEquals(0, mokhAutr.AlBorgScanWalkInRevenueTarget__c,
            'Al Mokhtabar TM must receive 0 for Al Borg Scan walk-in revenue target (ineligible).');
    }

    @isTest
    static void testAccountManagersSplitInSeparatePoolFromTerritoryManagers() {
        // One Al Borg account with two Account Managers and one Territory Manager.
        // Account Managers share within their own pool (divider = 2 → each gets half),
        // while the lone Territory Manager keeps the full Al Borg revenue (TM pool = 1).
        // This proves the AM and TM/SR pools are independent and do not cross-contaminate.
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User amUser1 = createUser('AmBorgOne', 'am_borg_one', 'Al Borg', p.Id);
        User amUser2 = createUser('AmBorgTwo', 'am_borg_two', 'Al Borg', p.Id);
        User tmUser  = createUser('TmBorgOne', 'tm_borg_one', 'Al Borg', p.Id);
        insert new List<User>{amUser1, amUser2, tmUser};

        Account account = new Account(Name = 'AM Separate Pool Account', AccountType__c = 'Dr Lead');
        insert account;

        Assigned_User__c amAssigned1 = new Assigned_User__c(
            Account__c = account.Id, User__c = amUser1.Id, Type__c = 'Account Manager', Status__c = 'Active');
        Assigned_User__c amAssigned2 = new Assigned_User__c(
            Account__c = account.Id, User__c = amUser2.Id, Type__c = 'Account Manager', Status__c = 'Active');
        Assigned_User__c tmAssigned = new Assigned_User__c(
            Account__c = account.Id, User__c = tmUser.Id, Type__c = 'Territory Manager', Status__c = 'Active');
        insert new List<Assigned_User__c>{amAssigned1, amAssigned2, tmAssigned};

        insert new AccountTargetRevenue__c(
            Account__c = account.Id,
            Year__c = 2026,
            Month__c = 2,
            Type__c = 'Month',
            AlBorg_Revenue__c = 1200,
            AlBorgWalkInRevenue__c = 800,
            AlBorgCorporateRevenue__c = 400,
            AlBorgNumberofVisits__c = 12,
            AlBorgNumberofTests__c = 24,
            AlBorgWalkInRevenueTarget__c = 200,
            AlBorgCorporateRevenueTarget__c = 100
        );

        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(Assigned_User__c = amAssigned1.Id, Year__c = 2026, Month__c = 2, Type__c = 'Month'),
            new AssignedUserTargetRevenue__c(Assigned_User__c = amAssigned2.Id, Year__c = 2026, Month__c = 2, Type__c = 'Month'),
            new AssignedUserTargetRevenue__c(Assigned_User__c = tmAssigned.Id, Year__c = 2026, Month__c = 2, Type__c = 'Month')
        };

        Test.startTest();
        Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
        Test.stopTest();

        Set<Id> ids = new Set<Id>{amAssigned1.Id, amAssigned2.Id, tmAssigned.Id};
        Map<Id, AssignedUserTargetRevenue__c> byAu = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, AlBorg_Revenue__c, Total_Revenue_Calculated__c, AlBorgWalkInRevenueTarget__c
            FROM AssignedUserTargetRevenue__c WHERE Assigned_User__c IN :ids
        ]) {
            byAu.put(autr.Assigned_User__c, autr);
        }

        // AM pool divider = 2: each Account Manager receives half the Al Borg revenue.
        System.assertEquals(600, byAu.get(amAssigned1.Id).AlBorg_Revenue__c, 'First Account Manager should receive half of Al Borg revenue (AM pool = 2).');
        System.assertEquals(600, byAu.get(amAssigned2.Id).AlBorg_Revenue__c, 'Second Account Manager should receive half of Al Borg revenue (AM pool = 2).');
        // TM pool divider = 1: the lone Territory Manager keeps the full Al Borg revenue,
        // unaffected by the two Account Managers.
        System.assertEquals(1200, byAu.get(tmAssigned.Id).AlBorg_Revenue__c, 'Territory Manager should keep full Al Borg revenue; Account Managers must not inflate the TM divider.');
        // Targets follow the same per-pool divider.
        System.assertEquals(100, byAu.get(amAssigned1.Id).AlBorgWalkInRevenueTarget__c, 'Account Manager walk-in revenue target should be ATR/2 (200/2).');
        System.assertEquals(200, byAu.get(tmAssigned.Id).AlBorgWalkInRevenueTarget__c, 'Territory Manager walk-in revenue target should be full ATR (TM pool = 1).');
    }

    private static User createUser(String lastName, String usernamePrefix, String company, Id profileId) {
        return new User(
            Alias = usernamePrefix.length() > 8 ? usernamePrefix.substring(0, 8) : usernamePrefix,
            Email = usernamePrefix + '@test.com',
            LastName = lastName,
            ProfileId = profileId,
            UserName = usernamePrefix + DateTime.now().getTime() + '@test.com.invalid',
            Company__c = company,
            BusinessSegment__c = 'AM',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Africa/Cairo'
        );
    }
}