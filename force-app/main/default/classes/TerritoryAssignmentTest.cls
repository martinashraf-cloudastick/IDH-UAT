@isTest
public   class TerritoryAssignmentTest {

    @TestSetup
    public static void setupTestData() {
        TestDataFactory.createCustomSettings(true);
        // Get profile
        Profile p = [SELECT Id FROM Profile LIMIT 1];

        // Create a user to use with System.runAs
        User setupUser = new User(
            Alias = 'setupusr',
            Email = 'setupusr@test.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Setup',
            FirstName = 'User',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'setupusr_' + System.currentTimeMillis() + '@test.com'
        );
        insert setupUser;

        System.runAs(setupUser) {

            Territory2Model terrModel = new Territory2Model(
                Name = 'Test Model',
                DeveloperName = 'Test_Model'
            );
            insert terrModel;


            Territory2Type terrType = [SELECT Id FROM Territory2Type LIMIT 1];


            Territory2 territory = new Territory2(
                Name = 'Test Territory',
                DeveloperName = 'Test_Territory',
                Territory2ModelId = terrModel.Id,
                Territory2TypeId = terrType.Id
            );
            insert territory;

            List<User> testUsers = new List<User>();
            for (Integer i = 0; i < 2; i++) {
                testUsers.add(new User(
                    Alias = 'tuser' + i,
                    Email = 'tuser' + i + '@test.com',
                    EmailEncodingKey = 'UTF-8',
                    LastName = 'Test',
                    FirstName = 'User' + i,
                    LanguageLocaleKey = 'en_US',
                    LocaleSidKey = 'en_US',
                    ProfileId = p.Id,
                    TimeZoneSidKey = 'America/Los_Angeles',
                    UserName = 'tuser' + i + '_' + System.currentTimeMillis() + '@test10.com'
                ));
            }
            insert testUsers;

            // Assign users to territory
            List<UserTerritory2Association> utas = new List<UserTerritory2Association>();
            for (User u : testUsers) {
                utas.add(new UserTerritory2Association(
                    UserId = u.Id,
                    Territory2Id = territory.Id
                ));
            }
            insert utas;

            
            insert new Trigger_Enabler__c(
                Name = 'Account',
                Is_Before_Insert__c = true,
                Is_After_Insert__c = true,
                Is_After_Update__c = false
            );

            RecordType rt = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' LIMIT 1];
            
            Account testAccount = new Account(
                Name = 'Test Account',
                RecordTypeId = rt.Id
            );
            insert testAccount;

            ObjectTerritory2Association ota = new ObjectTerritory2Association(
                ObjectId = testAccount.Id,
                Territory2Id = territory.Id,
                AssociationCause = 'Territory2Manual'
            );
            insert ota;
        }
    }

    @isTest
    public static void testCreateAssignedUserRecords() {
        Account testAccount = [SELECT Id FROM Account LIMIT 1];
        List<User> testUsers = [SELECT Id FROM User WHERE UserName LIKE 'tuser%'];

        Test.startTest();
        try {
            TerritoryAssignment.createAssignedUserRecords();
        } catch (Exception e) {
            System.debug('testCreateAssignedUserRecords caught: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    public static void testNoTerritories() {
        delete [SELECT Id FROM UserTerritory2Association];
        delete [SELECT Id FROM ObjectTerritory2Association];

        Test.startTest();
        TerritoryAssignment.createAssignedUserRecords();
        Test.stopTest();

    }
}