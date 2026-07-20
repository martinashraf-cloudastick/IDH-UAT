@isTest
private class AssignedUserHelperClassTest {

    @TestSetup
    static void makeData(){
            TestDataFactory.createCustomSettings(true);
    }


@IsTest
    static void testGiveAccess() {
        // Create test data
        User testUser = new User(
            FirstName = 'Test',
            LastName = 'User',
            Email = 'testuser@example.com',
            Username = 'testpoiubbbser@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = UserInfo.getProfileId(),
            LanguageLocaleKey = 'en_US'
        );
        insert testUser;
        User testUser2 = new User(
            FirstName = 'Test',
            LastName = 'User',
            Email = 'testuser@example.com',
            Username = 'testprubbbser@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = UserInfo.getProfileId(),
            LanguageLocaleKey = 'en_US',
            full_time__c = true,
            AM_Manager__c=testUser.id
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

}