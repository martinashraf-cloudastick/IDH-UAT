@isTest
private class VisitSharingRecalculationbatchTest {
    
    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    
    @IsTest
    static void testBatch() {
        
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        User myuser = new User(
            Username = 'testu33ser@example.com',
        LastName = 'Test',
        Email = 'testuser123@example.com',
        Alias = 'tuser',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
        LanguageLocaleKey = 'en_US'
            );
        insert myuser;
        
        system.debug(myuser.id);
        Visit__c visit = new Visit__c();
        visit.Account__c = acc.Id;
        visit.Assigned_to__c = myuser.id;
        
        insert visit;
        
        Test.startTest();
        Database.executeBatch(new VisitSharingRecalculationbatch());
        Test.stopTest();
    }

    @IsTest
    static void testBatchForTargetUser() {
        Account acc = new Account(Name = 'Target Visit Account');
        insert acc;

        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        Long stamp = System.now().getTime();

        User managerUser = new User(
            Username = 'manager.visit.' + stamp + '@example.com',
        LastName = 'ManagerVisit',
        Email = 'manager.visit@example.com',
        Alias = 'mvis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US'
            );
        insert managerUser;

        User targetUser = new User(
            Username = 'target.visit.' + stamp + '@example.com',
        LastName = 'TargetVisit',
        Email = 'target.visit@example.com',
        Alias = 'tvis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US',
        ManagerId = managerUser.Id
            );
        User otherUser = new User(
            Username = 'other.visit.' + stamp + '@example.com',
        LastName = 'OtherVisit',
        Email = 'other.visit@example.com',
        Alias = 'ovis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US'
            );
        insert new List<User>{ targetUser, otherUser };

        List<Visit__c> visits = new List<Visit__c>{
            new Visit__c(Account__c = acc.Id, OwnerId = targetUser.Id, Assigned_To__c = targetUser.Id),
            new Visit__c(Account__c = acc.Id, OwnerId = otherUser.Id, Assigned_To__c = otherUser.Id)
        };
        insert visits;

        Database.delete([
            SELECT Id
            FROM Visit__Share
            WHERE RowCause = :Schema.Visit__Share.RowCause.Manual
        ], false);

        Test.startTest();
        Database.executeBatch(new VisitSharingRecalculationbatch(targetUser.Id), 200);
        Test.stopTest();

        Integer targetShareCount = [
            SELECT COUNT()
            FROM Visit__Share
            WHERE ParentId = :visits[0].Id
            AND UserOrGroupId = :managerUser.Id
            AND RowCause = :Schema.Visit__Share.RowCause.Manual
        ];
        Integer otherShareCount = [
            SELECT COUNT()
            FROM Visit__Share
            WHERE ParentId = :visits[1].Id
            AND RowCause = :Schema.Visit__Share.RowCause.Manual
        ];

        System.assertEquals(1, targetShareCount, 'Target user visit should be recalculated.');
        System.assertEquals(0, otherShareCount, 'Other user visit should not be recalculated.');
    }
    
}