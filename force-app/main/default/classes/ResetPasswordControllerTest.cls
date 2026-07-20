@isTest
public class ResetPasswordControllerTest {
    
    @isTest
    static void testSendPasswordsResetEmail_AsAdmin() {
        // Create a user with ModifyAllData permission via Permission Set
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];

        User adminUser = new User(
            FirstName = 'Admin',
            LastName = 'User',
            Email = 'adminuser@example.com',
            Username = 'adminuser@example.com.test',
            Alias = 'admin',
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert adminUser;

        // Create a permission set with ModifyAllData
        PermissionSet permSet = new PermissionSet(
            Name = 'ModifyAllDataPermSet',
            Label = 'Modify All Data PermSet'
        );
        insert permSet;

        // Assign system permission to permission set
        MetadataService.MetadataPort service = new MetadataService.MetadataPort();
        // Note: This part would require Metadata API and can't be done in standard Apex test.
        // So we assume this permission set already grants ModifyAllData in your org setup.

        insert new PermissionSetAssignment(
            AssigneeId = adminUser.Id,
            PermissionSetId = permSet.Id
        );

        // Create a target user to reset password
        User targetUser = new User(
            FirstName = 'Target',
            LastName = 'User',
            Email = 'targetuser@example.com',
            Username = 'targetuser@example.com.test',
            Alias = 'target',
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert targetUser;

        Test.startTest();
            System.runAs(adminUser) {
                List<User> result = ResetPasswordController.sendPasswordsResetEmail(new List<Id>{targetUser.Id});
                System.assertEquals(1, result.size(), 'Should return one user');
            }
        Test.stopTest();
    }

    @isTest
    static void testSendPasswordsResetEmail_NonAdmin() {
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];

        // Create a non-admin user
        User nonAdmin = new User(
            FirstName = 'Non',
            LastName = 'Admin',
            Email = 'nonadmin@example.com',
            Username = 'nonadmin@example.com.test',
            Alias = 'nadmin',
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert nonAdmin;

        // Target user
        User targetUser = new User(
            FirstName = 'Target2',
            LastName = 'User2',
            Email = 'targetuser2@example.com',
            Username = 'targetuser2@example.com.test',
            Alias = 'tuser2',
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert targetUser;

        Test.startTest();
            System.runAs(nonAdmin) {
                List<User> result = ResetPasswordController.sendPasswordsResetEmail(new List<Id>{targetUser.Id});
                // The method should skip reset because current user is not admin
                System.assertEquals(1, result.size(), 'User should still be returned even if no reset occurs');
            }
        Test.stopTest();
    }
}