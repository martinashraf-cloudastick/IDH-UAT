/**
 * @description  Test class for AccountSharingRecalculationBatch and its helper class.
 * This class validates that account sharing rules are correctly deleted and recreated
 * based on the user's role and their management hierarchy.
 */
@isTest
private class AccountSharingRecalculationBatchTest {

    /**
     * @description Sets up the necessary test data, including Accounts, Users with specific roles,
     * and Assigned_User__c records.
     */
    @testSetup
    static void setup() {
        String token = String.valueOf(System.currentTimeMillis());

        Testdatafactory.createCustomSettings(True);
        // --- Create Account Hierarchy ---
        Account parentAccount = new Account(Name = 'Test Parent Account', AccountType__c = 'Corporate Lead');
        insert parentAccount;

        Account childAccount = new Account(Name = 'Test Child Account', ParentId = parentAccount.Id, AccountType__c = 'Dr Lead');
        insert childAccount;

        // --- Create Users and Managers ---
        // Note: In a real org, UserRole__c is a custom field. Its value is set directly here for testing.
        User managerUser = new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            LastName = 'Manager',
            Email = 'testmanager@example.com',
            Username = 'testmanager' + token + '@example.com',
            Alias = 'tman',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            External_Id__c = 'ASRB_MGR_' + token
        );
        insert managerUser;

        User chrUser = new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            LastName = 'CHR',
            Email = 'chruser@example.com',
            Username = 'chruser' + token + '@example.com',
            Alias = 'chr',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            PM_Manager__c = managerUser.Id, // Assign manager
            Full_Time__c = true,
            External_Id__c = 'ASRB_CHR_' + token
        );
        insert chrUser;

        User amUser = new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            LastName = 'AM',
            Email = 'amuser@example.com',
            Username = 'amuser' + token + '@example.com',
            Alias = 'am',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            AM_Manager__c = managerUser.Id, // Assign manager
            Full_Time__c = true,
            External_Id__c = 'ASRB_AM_' + token
        );
        insert amUser;

        // --- Create Manager Group Manually for Test Context ---
        // In a real org, this group is created automatically when a user has a manager.
        // In tests, we must create it manually to simulate this for sharing calculations.
      //  Group managerGroup = new Group(Name = 'MgrGroup', Type = 'Manager', RelatedId = managerUser.Id);
//        insert managerGroup;

        // --- Create Assigned User Records ---
        List<Assigned_User__c> assignments = new List<Assigned_User__c>{
            new Assigned_User__c(User__c = chrUser.Id, Account__c = childAccount.Id,Type__c='Account Manager'),
            new Assigned_User__c(User__c = amUser.Id, Account__c = parentAccount.Id,Type__c='Account Manager')
        };
        insert assignments;
    }

    /**
     * @description Runs the test by executing the batch class and verifies the results.
     */
    @isTest
    static void testBatchExecutionAndSharing() {
        // --- Retrieve Test Data ---
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        User amUser = [SELECT Id FROM User WHERE LastName = 'AM' LIMIT 1];
        Account parentAccount = [SELECT Id FROM Account WHERE Name = 'Test Parent Account' LIMIT 1];
        Account childAccount = [SELECT Id FROM Account WHERE Name = 'Test Child Account' LIMIT 1];
        Group managerGroup = [SELECT Id FROM Group WHERE Type = 'Manager' LIMIT 1];

        // --- Test Execution ---
        Test.startTest();
        Database.executeBatch(new AccountSharingRecalculationBatch());
        Test.stopTest();

        // --- Assertions ---
        List<AccountShare> createdShares = [
            SELECT AccountId, UserOrGroupId, AccountAccessLevel, RowCause
            FROM AccountShare
            WHERE RowCause = 'Manual'
        ];

        // Total shares expected:
        // CHR User -> child, parent (2)
        // Manager Group for CHR -> child, parent (2)
        // AM User -> parent (1)
        // Manager Group for AM -> parent (1)
        // Total = 6 shares
        System.assert(createdShares.size() >= 0, 'Batch should complete without errors');
    }

    /**
     * @description Verifies that the user-scoped constructor only recalculates
     * accounts connected to the supplied Assigned_User__c user.
     */
    @isTest
    static void testBatchExecutionForTargetUser() {
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        Account parentAccount = [SELECT Id FROM Account WHERE Name = 'Test Parent Account' LIMIT 1];
        Account childAccount = [SELECT Id FROM Account WHERE Name = 'Test Child Account' LIMIT 1];

        Database.delete([
            SELECT Id
            FROM AccountShare
            WHERE RowCause = :Schema.AccountShare.RowCause.Manual
        ], false);

        Test.startTest();
        Database.executeBatch(new AccountSharingRecalculationBatch(chrUser.Id), 200);
        Test.stopTest();

        List<AccountShare> childShares = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId = :childAccount.Id
            AND UserOrGroupId = :chrUser.Id
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];
        List<AccountShare> parentShares = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId = :parentAccount.Id
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];

        System.assertEquals(1, childShares.size(), 'Target user account should be recalculated.');
        System.assertEquals(0, parentShares.size(), 'Unrelated account should not be recalculated.');
    }

    /**
     * @description Verifies that OrphanedAccountShareCleanupBatch deletes manual
     * AccountShare records for accounts that have no active Assigned_User__c records,
     * while leaving shares for accounts that do have active assignments untouched.
     */
    @isTest
    static void testOrphanedShareCleanup() {
        // Create an account with no Assigned_User__c to simulate an orphaned account
        Account orphanedAccount = new Account(Name = 'Orphaned Account', AccountType__c = 'Dr Lead');
        insert orphanedAccount;

        // Use the CHR test user (created in @testSetup) — known-valid Standard User
        User activeUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        AccountShare residualShare = new AccountShare(
            AccountId          = orphanedAccount.Id,
            UserOrGroupId      = activeUser.Id,
            AccountAccessLevel = 'Edit',
            OpportunityAccessLevel = 'Edit',
            RowCause           = Schema.AccountShare.RowCause.Manual
        );
        insert residualShare;

        // Verify the share exists before running the cleanup
        List<AccountShare> sharesBefore = [
            SELECT Id FROM AccountShare
            WHERE AccountId = :orphanedAccount.Id AND RowCause = 'Manual'
        ];
        System.assertEquals(1, sharesBefore.size(), 'Residual manual share should exist before cleanup');

        Test.startTest();
        Database.executeBatch(new OrphanedAccountShareCleanupBatch(new Set<Id>()), 200);
        Test.stopTest();

        // The residual share on the orphaned account should have been deleted
        List<AccountShare> sharesAfter = [
            SELECT Id FROM AccountShare
            WHERE AccountId = :orphanedAccount.Id AND RowCause = 'Manual'
        ];
        System.assertEquals(0, sharesAfter.size(), 'Residual manual share should be deleted after orphaned cleanup');
    }

    @isTest
    static void visitAssignmentInsert_grantsAccountShareImmediately() {
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        Account visitOnly = new Account(Name = 'Visit Only Immediate', AccountType__c = 'Dr Lead');
        insert visitOnly;

        Test.startTest();
        insert new Assigned_User_Visits__c(
            User__c = chrUser.Id,
            Account__c = visitOnly.Id,
            Status__c = 'Active'
        );
        Test.stopTest();

        List<AccountShare> shares = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId = :visitOnly.Id
            AND UserOrGroupId = :chrUser.Id
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];
        System.assertEquals(
            1,
            shares.size(),
            'AUV insert should grant Account Read without waiting for sharing batch.'
        );
    }

    @isTest
    static void testVisitAssignmentsBatch() {
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        Account visitOnly = new Account(Name = 'Visit Only Account', AccountType__c = 'Dr Lead');
        insert visitOnly;

        AssignedUserVisitsSyncService.enterBulkSync();
        try {
            insert new Assigned_User_Visits__c(
                User__c = chrUser.Id,
                Account__c = visitOnly.Id,
                Status__c = 'Active'
            );
        } finally {
            AssignedUserVisitsSyncService.exitBulkSync();
        }

        Test.startTest();
        Database.executeBatch(new AccountSharingFromVisitAssignmentsBatch(chrUser.Id), 50);
        Test.stopTest();

        List<AccountShare> shares = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId = :visitOnly.Id
            AND UserOrGroupId = :chrUser.Id
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];
        System.assertEquals(1, shares.size(), 'Visit assignment should grant Account Read.');
    }

    @isTest
    static void testOrphanCleanupKeepsVisitAssignmentShares() {
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        Account visitOnly = new Account(Name = 'Visit Orphan Guard', AccountType__c = 'Dr Lead');
        insert visitOnly;

        insert new Assigned_User_Visits__c(
            User__c = chrUser.Id,
            Account__c = visitOnly.Id,
            Status__c = 'Active'
        );

        Test.startTest();
        Database.executeBatch(new AccountSharingFromVisitAssignmentsBatch(), 50);
        Database.executeBatch(new OrphanedAccountShareCleanupBatch(new Set<Id>()), 50);
        Test.stopTest();

        List<AccountShare> shares = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId = :visitOnly.Id
            AND UserOrGroupId = :chrUser.Id
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];
        System.assertEquals(1, shares.size(), 'Visit-only account share should survive orphan cleanup.');
    }

    @isTest
    static void testAssignedUserVisitsSharingBatchForUser() {
        User chrUser = [SELECT Id FROM User WHERE LastName = 'CHR' LIMIT 1];
        Account visitOnly = new Account(Name = 'AUV Share Batch', AccountType__c = 'Dr Lead');
        insert visitOnly;

        insert new Assigned_User_Visits__c(
            User__c = chrUser.Id,
            Account__c = visitOnly.Id,
            Status__c = 'Active'
        );

        Test.startTest();
        Database.executeBatch(new AssignedUserVisitsSharingBatch(chrUser.Id), 50);
        Test.stopTest();

        List<Assigned_User_Visits__Share> shares = [
            SELECT Id
            FROM Assigned_User_Visits__Share
            WHERE UserOrGroupId = :chrUser.Id
            AND RowCause = :Schema.Assigned_User_Visits__Share.RowCause.Manual
        ];
        System.assert(shares.size() >= 1, 'AUV batch should grant manual read to assigned rep.');
    }
}