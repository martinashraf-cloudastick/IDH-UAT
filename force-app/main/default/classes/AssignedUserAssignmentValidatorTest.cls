@IsTest
private class AssignedUserAssignmentValidatorTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
    }

    @IsTest
    static void allowsSecondUserSameTitleOnAccount() {
        String token = String.valueOf(System.currentTimeMillis());
        Account acc = new Account(Name = 'Dup Acc', External_Id__c = 'ACC_DUP_' + token);
        insert acc;
        User u1 = createUser('dupu1_' + token);
        User u2 = createUser('dupu2_' + token);

        insert new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u1.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );

        Assigned_User__c second = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u2.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );

        insert second;
        System.assertEquals(
            2,
            [SELECT COUNT() FROM Assigned_User__c WHERE Account__c = :acc.Id AND Status__c = 'Active']
        );
    }

    @IsTest
    static void validateBatchScopePopulatesValidOut() {
        String token = String.valueOf(System.currentTimeMillis());
        Account acc = new Account(Name = 'Batch Acc', External_Id__c = 'ACC_BAT_' + token);
        insert acc;
        User u = createUser('batu_' + token);
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        List<Assigned_User__c> valid = new List<Assigned_User__c>();
        List<String> errs = AssignedUserAssignmentValidator.validateBatchScope(
            new List<Assigned_User__c>{ au },
            valid
        );
        System.assertEquals(0, errs.size());
        System.assertEquals(1, valid.size());
        System.assertNotEquals(null, valid[0].TF_uniqueKey__c);
    }

    @IsTest
    static void coversHelperMethods() {
        System.assertEquals(false, AssignedUserAssignmentValidator.hasActiveTitleConflict(null, null, null));
        System.assertEquals(
            false,
            AssignedUserAssignmentValidator.isAccountExternalIdCleanRegionOnly(
                'CLEAN',
                new Map<String, Id>{ 'CLEAN' => UserInfo.getUserId() },
                new Set<String>{ 'CLEAN' }
            )
        );
        System.assertEquals(
            true,
            AssignedUserAssignmentValidator.isAccountExternalIdCleanRegionOnly(
                'CLEAN',
                new Map<String, Id>(),
                new Set<String>{ 'CLEAN' }
            )
        );
        System.assert(
            AssignedUserAssignmentValidator.accountTypeCompositeKey(UserInfo.getUserId(), 'TM')
                .endsWith('::TM')
        );
        AssignedUserAssignmentValidator.validateBeforeSave(null, null);
        AssignedUserAssignmentValidator.validateBeforeSave(new List<Assigned_User__c>(), null);
    }

    @IsTest
    static void buildsFallbackUniqueKeyWithoutExternalIds() {
        String token = String.valueOf(System.currentTimeMillis());
        Account acc = new Account(Name = 'No Ext');
        insert acc;
        User u = createUser('noext_' + token);
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        AssignedUserAssignmentValidator.validateBeforeSave(new List<Assigned_User__c>{ au }, null);
        System.assert(
            au.TF_uniqueKey__c.contains(String.valueOf(acc.Id)),
            au.TF_uniqueKey__c
        );
    }

    @IsTest
    static void commissionTypeForUserUsesProfileName() {
        User u = [
            SELECT Id, Profile.Name
            FROM User
            WHERE Id = :UserInfo.getUserId()
        ];
        String typeValue = AssignedUserAssignmentValidator.commissionTypeForUser(u);
        System.assertNotEquals(null, typeValue);
        System.assertEquals(u.Profile.Name, typeValue);
        System.assertEquals(null, AssignedUserAssignmentValidator.commissionTypeForUser(null));
    }

    @IsTest
    static void buildsUniqueKeyFromExternalIds() {
        String token = String.valueOf(System.currentTimeMillis());
        Account acc = new Account(Name = 'Key Acc', External_Id__c = 'ACC_KEY_' + token);
        insert acc;
        User u = createUser('keyu1_' + token);
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        AssignedUserAssignmentValidator.validateBeforeSave(new List<Assigned_User__c>{ au }, null);
        System.assert(
            au.TF_uniqueKey__c.endsWith('|Account Manager'),
            au.TF_uniqueKey__c
        );
    }

    private static User createUser(String extId) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = extId.left(8),
            Email = extId + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = extId,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = extId + System.currentTimeMillis() + '@example.com',
            ProfileId = p.Id,
            External_Id__c = extId
        );
        insert u;
        return u;
    }
}