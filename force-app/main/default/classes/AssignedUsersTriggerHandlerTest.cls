@IsTest
private class AssignedUsersTriggerHandlerTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
    }

    @IsTest
    static void trigger_afterUpdateDeactivate_revokesAccountShare() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User rep = new User(
            Alias = ('ath' + token).left(8),
            Email = 'ath' + token + '@test.com',
            LastName = 'AuTrigDeact',
            ProfileId = p.Id,
            UserName = 'ath' + token + '@test.com',
            External_Id__c = 'ATH_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc = new Account(
            Name = 'AU Trigger Deact ' + token,
            AccountType__c = 'Corporate Lead'
        );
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
                WHERE
                    AccountId = :acc.Id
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
                WHERE
                    AccountId = :acc.Id
                    AND UserOrGroupId = :rep.Id
                    AND RowCause = :Schema.AccountShare.RowCause.Manual
            ]
        );
    }

    @IsTest
    static void trigger_afterDelete_revokesAccountShare() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User rep = new User(
            Alias = ('atd' + token).left(8),
            Email = 'atd' + token + '@test.com',
            LastName = 'AuTrigDel',
            ProfileId = p.Id,
            UserName = 'atd' + token + '@test.com',
            External_Id__c = 'ATD_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc = new Account(Name = 'AU Trigger Del ' + token, AccountType__c = 'Dr Lead');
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
                WHERE
                    AccountId = :acc.Id
                    AND UserOrGroupId = :rep.Id
                    AND RowCause = :Schema.AccountShare.RowCause.Manual
            ]
        );
    }
}