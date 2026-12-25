@isTest
private class AssignedUserHelperClassTest {

    @TestSetup
    static void makeData(){
            TestDataFactory.createCustomSettings(true);
    }


@IsTest
    static void testGiveAccess() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User testUser = new User(
            FirstName = 'Test',
            LastName = 'Manager',
            Email = 'auh-mgr-' + token + '@example.com',
            Username = 'auh-mgr-' + token + '@example.com.test',
            Alias = ('aM' + token).left(8),
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = p.Id,
            LanguageLocaleKey = 'en_US',
            External_Id__c = 'AUH_MGR_' + token
        );
        insert testUser;
        User testUser2 = new User(
            FirstName = 'Test',
            LastName = 'Rep',
            Email = 'auh-rep-' + token + '@example.com',
            Username = 'auh-rep-' + token + '@example.com.test',
            Alias = ('aR' + token).left(8),
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = p.Id,
            LanguageLocaleKey = 'en_US',
            Full_Time__c = true,
            AM_Manager__c = testUser.Id,
            External_Id__c = 'AUH_REP_' + token
        );
        insert testUser2;
        testUser2.FirstName='test2';
        update testUser2;

        Account testAccount = new Account(
            Name = 'Test Account',
            AccountType__c='Corporate Lead'
        );
        insert testAccount;

        Assigned_User__c testAssignedUser = new Assigned_User__c(
            Account__c = testAccount.Id,
            User__c = testUser2.Id
        );
        insert testAssignedUser;
            testAssignedUser.Type__c='Territory Manager';
        update testAssignedUser;
        
        Date today = Date.today();
        
        AssignedUserTargetRevenue__c autr = new AssignedUserTargetRevenue__c();
        autr.Type__c = 'Year';
        autr.Year__c = Today.Year();
        autr.Assigned_User__c = testAssignedUser.Id;
        insert autr;
        
        AssignedUserTargetRevenue__c autr2 = new AssignedUserTargetRevenue__c();
        autr2.Type__c = 'Month';
        autr2.Assigned_User_Target_Revenue__c = autr.Id;
        autr2.Month__c = Today.Month();
        autr2.Assigned_User__c = testAssignedUser.Id;
        
        
        insert autr2;
        
        // Call the method to test
        Test.startTest();
        AssignedUserHelperClass.giveAccess(new List<Assigned_User__c>{ testAssignedUser });
        AssignedUserHelperClass.deleteManualAccountShares(new List<Assigned_User__c>{ testAssignedUser });
        autr2.AlBorg_Revenue__c = 5;
        update autr2;
        Test.stopTest();

    }

    @IsTest
    static void deactivateAssignedUser_revokesAccountShare() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User rep = new User(
            Alias = ('aud' + token).left(8),
            Email = 'aud' + token + '@test.com',
            LastName = 'AuDeact',
            ProfileId = p.Id,
            UserName = 'aud' + token + '@test.com',
            External_Id__c = 'AUD_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;
        Account acc = new Account(Name = 'AU Deact Acc ' + token, AccountType__c = 'Corporate Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert au;
        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM AccountShare
                WHERE AccountId = :acc.Id
                AND UserOrGroupId = :rep.Id
                AND RowCause = :Schema.AccountShare.RowCause.Manual
            ]
        );

        Test.startTest();
        au.Status__c = 'Inactive';
        update au;
        Test.stopTest();

        System.assertEquals(
            0,
            [
                SELECT COUNT()
                FROM AccountShare
                WHERE AccountId = :acc.Id
                AND UserOrGroupId = :rep.Id
                AND RowCause = :Schema.AccountShare.RowCause.Manual
            ],
            'Deactivating AU should revoke Account access immediately.'
        );
    }

    @IsTest
    static void deactivateAssignedUser_keepsShareWhenVisitAssignmentActive() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User rep = new User(
            Alias = ('auk' + token).left(8),
            Email = 'auk' + token + '@test.com',
            LastName = 'AuKeep',
            ProfileId = p.Id,
            UserName = 'auk' + token + '@test.com',
            External_Id__c = 'AUK_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;
        Account acc = new Account(Name = 'AU Keep Acc ' + token, AccountType__c = 'Partner Lead');
        insert acc;
        insert new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new Assigned_User_Visits__c(
            User__c = rep.Id,
            Account__c = acc.Id,
            Status__c = 'Active'
        );

        Assigned_User__c au = [
            SELECT Id, Status__c
            FROM Assigned_User__c
            WHERE Account__c = :acc.Id AND User__c = :rep.Id
            LIMIT 1
        ];

        Test.startTest();
        au.Status__c = 'Inactive';
        update au;
        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM AccountShare
                WHERE AccountId = :acc.Id
                AND UserOrGroupId = :rep.Id
                AND RowCause = :Schema.AccountShare.RowCause.Manual
            ],
            'AU deactivate should keep Account access when AU-Visits is still Active.'
        );
    }

    @IsTest
    static void deleteAssignedUser_revokesAccountShare() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User rep = new User(
            Alias = ('aux' + token).left(8),
            Email = 'aux' + token + '@test.com',
            LastName = 'AuDel',
            ProfileId = p.Id,
            UserName = 'aux' + token + '@test.com',
            External_Id__c = 'AUX_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;
        Account acc = new Account(Name = 'AU Del Acc ' + token, AccountType__c = 'Corporate Lead');
        insert acc;
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert au;

        Test.startTest();
        delete au;
        Test.stopTest();

        System.assertEquals(
            0,
            [
                SELECT COUNT()
                FROM AccountShare
                WHERE AccountId = :acc.Id
                AND UserOrGroupId = :rep.Id
                AND RowCause = :Schema.AccountShare.RowCause.Manual
            ],
            'Deleting AU should revoke Account access immediately.'
        );
    }

}