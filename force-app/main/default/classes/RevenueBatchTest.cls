@isTest
private class RevenueBatchTest {
    
    @testSetup
    static void setup(){
        TestDataFactory.createCustomSettings(true);
        TestDataFactory.createVisitOpportunityWithServices();

        // Mark fully-linked opportunities as mapped so AllocateAccountRevenueBatch's
        // Accounts_Mapped__c = 'Yes' filter admits them into the allocation path.
        List<Opportunity> mappedOpps = [
            SELECT Id FROM Opportunity
            WHERE Branch__c != null AND Company__c != null AND Doctor__c != null
        ];
        for (Opportunity o : mappedOpps) {
            o.Accounts_Mapped__c = 'Yes';
        }
        if (!mappedOpps.isEmpty()) {
            update mappedOpps;
        }

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        
        User testUser = new User(
            
        Alias = 'testu',
        Email = 'testuser@example.com',
        EmailEncodingKey = 'UTF-8',
        LastName = 'Test',
        LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US',
        ProfileId = p.Id,
        TimeZoneSidKey = 'America/New_York',
        Username = 'testuser_' + System.currentTimeMillis() + '@example.com'
            
        );
        
        insert testUser;
        List<OpportunityLineItem> opline = [Select Id, product2Id From OpportunityLineItem WHERE Allocation_Status__c = 'Not Allocated' Limit 1];
        Product_Assigned_Users__c testprodusr =new Product_Assigned_Users__c(
            
        Name = 'Test',
        User__c = testUser.Id ,
        Product__c = opline[0].Product2Id
            
        );
        insert testprodusr;
        List<Account> accounts = [Select Id From Account Limit 1 ];
        Assigned_User__c asu = new Assigned_User__c(
            //Name = 'Test',
        User__c = testUser.Id ,
        Type__c = 'Territory Manager',
        Account__c = accounts[0].Id
            
        );
        insert asu;
        
        AssignedUserTargetRevenue__c autr = new AssignedUserTargetRevenue__c ();
        autr.Assigned_User__c = asu.id;
        autr.Type__c = 'Year';
        autr.Year__c = 2025;
        insert autr;
		
        
        
        
        
    }
    @isTest
    static void testRevenueBatch() {
        
        Test.startTest();
		list<AccounttargetRevenue__c> atr = [Select Id from AccounttargetRevenue__c];
        system.debug(atr.size());
        delete atr;
        Database.executeBatch(new BatchUpdateProductTargetRevenue());
        Test.stopTest();
        
    }
}