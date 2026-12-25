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
        
        Long stamp = System.now().getTime();
        User myuser = new User(
            Username = 'testu33ser.' + stamp + '@example.com',
        LastName = 'Test',
        Email = 'testuser123.' + stamp + '@example.com',
        Alias = 'tuser',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
        LanguageLocaleKey = 'en_US'
            );
        Map<String, Schema.SObjectField> userFields = User.SObjectType.getDescribe().fields.getMap();
        if (userFields.containsKey('External_Id__c')) {
            myuser.put('External_Id__c', 'VSTB_' + stamp);
        }
        insert myuser;
        
        system.debug(myuser.id);
        Visit__c visit = new Visit__c();
        visit.Account__c = acc.Id;
        visit.Assigned_to__c = myuser.id;
        visit.Visit_Date__c = Datetime.now();
        
        insert visit;
        
        Test.startTest();
        Database.executeBatch(new VisitSharingRecalculationbatch());
        Test.stopTest();
    }

    private static void setUserExternalIdIfPresent(User u, String externalId) {
        Map<String, Schema.SObjectField> userFields = User.SObjectType.getDescribe().fields.getMap();
        if (userFields.containsKey('External_Id__c')) {
            u.put('External_Id__c', externalId);
        }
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
        Email = 'manager.visit.' + stamp + '@example.com',
        Alias = 'mvis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US'
            );
        setUserExternalIdIfPresent(managerUser, 'VSTMGR_' + stamp);
        insert managerUser;

        User targetUser = new User(
            Username = 'target.visit.' + stamp + '@example.com',
        LastName = 'TargetVisit',
        Email = 'target.visit.' + stamp + '@example.com',
        Alias = 'tvis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US',
        ManagerId = managerUser.Id
            );
        setUserExternalIdIfPresent(targetUser, 'VSTTGT_' + stamp);
        User otherUser = new User(
            Username = 'other.visit.' + stamp + '@example.com',
        LastName = 'OtherVisit',
        Email = 'other.visit.' + stamp + '@example.com',
        Alias = 'ovis',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        ProfileId = standardProfile.Id,
        LanguageLocaleKey = 'en_US'
            );
        setUserExternalIdIfPresent(otherUser, 'VSTOTH_' + stamp);
        insert new List<User>{ targetUser, otherUser };

        Datetime recentVisitDate = Datetime.now();
        List<Visit__c> visits = new List<Visit__c>{
            new Visit__c(
                Account__c = acc.Id,
                OwnerId = targetUser.Id,
                Assigned_To__c = targetUser.Id,
                Visit_Date__c = recentVisitDate
            ),
            new Visit__c(
                Account__c = acc.Id,
                OwnerId = otherUser.Id,
                Assigned_To__c = otherUser.Id,
                Visit_Date__c = recentVisitDate
            )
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