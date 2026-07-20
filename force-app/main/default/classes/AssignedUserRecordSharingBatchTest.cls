/**
 * @description Test class for AssignedUserRecordSharingBatch.
 * Note: Per request, no assertions are included. This class focuses on exercising code paths.
 */
@IsTest
private class AssignedUserRecordSharingBatchTest {
    @TestSetup
    static void setupData() {
        
        TestDataFactory.createCustomSettings(True);
        // Create Users: Manager, PM Manager, AM Manager, and the Assigned User (rep)
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        
        User stdManager = new User(
            FirstName = 'Std',
        LastName = 'Manager',
        Alias = 'stmg',
        Email = 'std.manager@example.com',
        Username = 'std.manager.' + System.now().getTime() + '@example.com',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US',
        ProfileId = p.Id            );
        insert stdManager;
        
        User pmManager = new User(
            FirstName = 'PM',
        LastName = 'Manager',
        Alias = 'pmmg',
        Email = 'pm.manager@example.com',
        Username = 'pm.manager.' + System.now().getTime() + '@example.com',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US',
        ProfileId = p.Id
            );
        insert pmManager;
        
        User amManager = new User(
            FirstName = 'AM',
        LastName = 'Manager',
        Alias = 'ammg',
        Email = 'am.manager@example.com',
        Username = 'am.manager.' + System.now().getTime() + '@example.com',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US',
        ProfileId = p.Id
            );
        insert amManager;
        
        // Assigned user (rep) who will own Assigned_User__c records
        User rep = new User(
            FirstName = 'Assigned',
        LastName = 'User',
        Alias = 'asrep',
        Email = 'assigned.user@example.com',
        Username = 'assigned.user.' + System.now().getTime() + '@example.com',
        TimeZoneSidKey = 'America/Los_Angeles',
        LocaleSidKey = 'en_US',
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US',
        ProfileId = p.Id,
        ManagerId = stdManager.Id
            );
        insert rep;
        
        // Set custom manager fields + Full_Time__c on User via dynamic describe if available
        // This avoids compile errors if fields are missing in test envs.
        SObjectType uType = User.SObjectType;
        Map<String, SObjectField> uFields = uType.getDescribe().fields.getMap();
        if (uFields.containsKey('PM_Manager__c')) {
            rep.put('PM_Manager__c', pmManager.Id);
        }
        if (uFields.containsKey('AM_Manager__c')) {
            rep.put('AM_Manager__c', amManager.Id);
        }
        if (uFields.containsKey('Full_Time__c')) {
            rep.put('Full_Time__c', true);
        }
        update rep;
        
        // Create Account for branch decision
        Account acc = new Account(Name = 'Dr Lead Account');
        // If AccountType__c exists, set it to 'Dr Lead'
        SObjectType aType = Account.SObjectType;
        Map<String, SObjectField> aFields = aType.getDescribe().fields.getMap();
        if (aFields.containsKey('AccountType__c')) {
            acc.put('AccountType__c', 'Dr Lead');
        }
        insert acc;
        
        // Create two Assigned_User__c records to hit branches
        // 1) Full-time + Dr Lead -> PM Manager path
        Assigned_User__c au1 = new Assigned_User__c();
        au1.put('User__c', rep.Id);
        au1.put('Account__c', acc.Id);
        insert au1;
        
        // 2) Non-full-time case: clone rep as part-time user
        User repPartTime = rep.clone(false, true, false, false);
        repPartTime.Username = 'assigned.user.pt.' + System.now().getTime() + '@example.com';
        repPartTime.Email = 'assigned.user.pt@example.com';
        if (uFields.containsKey('Full_Time__c')) {
            repPartTime.put('Full_Time__c', false);
        }
        insert repPartTime;
        
        Assigned_User__c au2 = new Assigned_User__c();
        au2.put('User__c', repPartTime.Id);
        au2.put('Account__c', acc.Id);
        insert au2;
    }
    
    @IsTest
    static void testExecuteBatch_DefaultScope() {
        Test.startTest();
        Database.executeBatch(new AssignedUserRecordSharingBatch(), 50);
        Test.stopTest();
    }
    
    @IsTest
    static void testExecuteBatch_LargeScope() {
        // Create additional Assigned_User__c records to expand scope
        List<Assigned_User__c> extra = new List<Assigned_User__c>();
        User anyUser = [SELECT Id FROM User WHERE IsActive = true LIMIT 1];
        Account anyAcc = [SELECT Id FROM Account LIMIT 1];
        
        for (Integer i = 0; i < 5; i++) {
            Assigned_User__c au = new Assigned_User__c();
            au.put('User__c', anyUser.Id);
            au.put('Account__c', anyAcc.Id);
            au.put('Status__c', 'Active');
            extra.add(au);
        }
        insert extra;
        
        Test.startTest();
        Database.executeBatch(new AssignedUserRecordSharingBatch(), 200);
        Test.stopTest();
    }

    @IsTest
    static void testExecuteBatch_TargetUserScope() {
        User targetUser = [SELECT Id FROM User WHERE Email = 'assigned.user@example.com' LIMIT 1];
        User otherUser = [SELECT Id FROM User WHERE Email = 'assigned.user.pt@example.com' LIMIT 1];

        List<Assigned_User__c> assignedUsers = [
            SELECT Id, User__c, Status__c
            FROM Assigned_User__c
            WHERE User__c IN :new Set<Id>{ targetUser.Id, otherUser.Id }
        ];
        for (Assigned_User__c au : assignedUsers) {
            au.Status__c = 'Active';
        }
        update assignedUsers;

        Database.delete([
            SELECT Id
            FROM Assigned_User__Share
            WHERE RowCause = :Schema.Assigned_User__Share.RowCause.Manual
        ], false);

        Test.startTest();
        Database.executeBatch(new AssignedUserRecordSharingBatch(targetUser.Id), 200);
        Test.stopTest();

        Set<Id> targetAssignedUserIds = new Set<Id>();
        Set<Id> otherAssignedUserIds = new Set<Id>();
        for (Assigned_User__c au : assignedUsers) {
            if (au.User__c == targetUser.Id) {
                targetAssignedUserIds.add(au.Id);
            } else {
                otherAssignedUserIds.add(au.Id);
            }
        }

        Integer targetShareCount = [
            SELECT COUNT()
            FROM Assigned_User__Share
            WHERE ParentId IN :targetAssignedUserIds
            AND UserOrGroupId = :targetUser.Id
            AND RowCause = :Schema.Assigned_User__Share.RowCause.Manual
        ];
        Integer otherShareCount = [
            SELECT COUNT()
            FROM Assigned_User__Share
            WHERE ParentId IN :otherAssignedUserIds
            AND RowCause = :Schema.Assigned_User__Share.RowCause.Manual
        ];

        System.assertEquals(1, targetShareCount, 'Target user Assigned_User__c record should be recalculated.');
        System.assertEquals(0, otherShareCount, 'Other user Assigned_User__c record should not be recalculated.');
    }
}