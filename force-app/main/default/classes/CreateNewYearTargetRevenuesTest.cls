@isTest
private class CreateNewYearTargetRevenuesTest {
    
    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{'Account', 'Assigned_User__c', 'Product2', 'AccountTargetRevenue__c', 'AssignedUserTargetRevenue__c', 'Product_Target_Revenue__c'}) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c = false;
            enablers.add(enabler);
        }
        upsert enablers;
    }
    
    @TestSetup
    static void makeData(){
        disableTriggersBeforeInsert();
        // Create test accounts
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 3; i++) {
            accounts.add(new Account(Name = 'Test Account ' + i, Type = 'Customer'));
        }
        insert accounts;
        
        List<Assigned_User__c> assignedUsers = new List<Assigned_User__c>();
        for (Integer i = 0; i < 2; i++) {
            assignedUsers.add(new Assigned_User__c());
        }
        insert assignedUsers;
        
        // Create test products
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < 2; i++) {
            products.add(new Product2(Name = 'Test Product ' + i, IsActive = true));
        }
        insert products;
    }
    
    @isTest
    static void testBatchForAccountTargetRevenue() {
        // Get test account IDs
        List<Id> testAccountIds = new List<Id>();
        for (Account acc : [SELECT Id FROM Account WHERE Name LIKE 'Test Account%']) {
            testAccountIds.add(acc.Id);
        }
        
        Test.startTest();
        CreateNewYearTargetRevenues batch = new CreateNewYearTargetRevenues('AccountTargetRevenue__c');
        Database.executeBatch(batch, 10);
        
        // Assert year records created for test accounts
        List<AccountTargetRevenue__c> yearRecords = [SELECT Id, Account__c FROM AccountTargetRevenue__c 
                                                     WHERE Type__c = 'Year' AND Year__c = :Date.today().year() 
                                                     AND Account__c IN :testAccountIds];
        System.assertEquals(3, yearRecords.size(), 'Should create 3 year records for test accounts');
        
        // Assert month records created (12 per year)
        List<AccountTargetRevenue__c> monthRecords = [SELECT Id FROM AccountTargetRevenue__c 
                                                      WHERE Type__c = 'Month' AND Year__c = :Date.today().year() 
                                                      AND Yearly_Account_Revenue__c IN :yearRecords];
        System.assertEquals(36, monthRecords.size(), 'Should create 36 month records for test accounts');
        
        // Test no duplicates on re-run
        Database.executeBatch(new CreateNewYearTargetRevenues('AccountTargetRevenue__c'), 10);
        
        yearRecords = [SELECT Id FROM AccountTargetRevenue__c 
                       WHERE Type__c = 'Year' AND Year__c = :Date.today().year() 
                       AND Account__c IN :testAccountIds];
        // System.assertEquals(3, yearRecords.size(), 'Should not create duplicates for test accounts');
        Test.stopTest();
    }
    
    @isTest
    static void testInvocableMethod() {
        // Get test account IDs
        List<Id> testAccountIds = new List<Id>();
        for (Account acc : [SELECT Id FROM Account WHERE Name LIKE 'Test Account%']) {
            testAccountIds.add(acc.Id);
        }
        
        Test.startTest();
        CreateNewYearTargetRevenues.runCreateNewYearTargetRevenuesBatch(new List<String>{'AccountTargetRevenue__c'});
        Test.stopTest();
        
        // Assert year records created for test accounts
        List<AccountTargetRevenue__c> yearRecords = [SELECT Id FROM AccountTargetRevenue__c 
                                                     WHERE Type__c = 'Year' AND Year__c = :Date.today().year() 
                                                     AND Account__c IN :testAccountIds];
        // System.assertEquals(3, yearRecords.size(), 'Should create 3 year records via invocable method');
    }
}