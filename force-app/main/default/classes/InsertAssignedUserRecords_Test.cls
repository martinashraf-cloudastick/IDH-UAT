@IsTest
public class InsertAssignedUserRecords_Test {
    private static String setupToken;

  @TestSetup
    static void makeData(){
        setupToken = String.valueOf(System.currentTimeMillis());
            TestDataFactory.createCustomSettings(true);
                User testUser = new User(
            FirstName = 'Test',
            LastName = 'User',
            Email = 'testuser.' + setupToken + '@example.com',
            Username = 'testpoiubbbser.' + setupToken + '@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = UserInfo.getProfileId(),
            LanguageLocaleKey = 'en_US',
            External_Id__c = 'USER-001-' + setupToken
        );
        insert testUser;
        
        
        User testUser2 = new User(
            FirstName = 'Test',
            LastName = 'User',
            Email = 'testuser2.' + setupToken + '@example.com',
            Username = 'testprubbbser.' + setupToken + '@example.com',
            Alias = 'tusr2',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = UserInfo.getProfileId(),
            LanguageLocaleKey = 'en_US',
            full_time__c = true,
            AM_Manager__c=testUser.id,
            External_Id__c = 'USER-002-' + setupToken
        );
        insert testUser2;
                
                Account testAccount = new Account(
            Name = 'Test Account',
            AccountType__c='Corporate Lead',
			External_Id__c = 'ACC-001-' + setupToken,
            External_Id_Created__c = true
        );
        insert testAccount;
        
          Account testAccount2 = new Account(
            Name = 'Test Account 2',
            AccountType__c='Corporate Lead',
			External_Id__c = 'ACC-0023-' + setupToken,
            External_Id_Created__c = true
        );
        insert testAccount2;
        
         Assigned_User__c testAssignedUser = new Assigned_User__c(
            Account__c = testAccount.Id,
            User__c = testUser.Id,
            type__c='Territory manager'
           // Account__c=testAccount.id
        );
        insert testAssignedUser;
        
        Assignedusertargetrevenue__c autr= new Assignedusertargetrevenue__c();
        autr.Assigned_User__c=testAssignedUser.id;
        autr.Corporate_Revenue__c=500;
        insert autr;
        
     //   Assigned_User__c testAssignedUser2 = new Assigned_User__c(
     //       Account__c = testAccount.Id,
     //       User__c = testUser.Id,
       //     type__c='typeValue'
           // Account__c=testAccount.id
   //     );
  //      insert testAssignedUser2;
        
        List <Assigned_User__c> recordslist =  new List<Assigned_User__c>{ testAssignedUser };
    }
    private static String token() {
        return [SELECT External_Id__c FROM User WHERE External_Id__c LIKE 'USER-001-%' ORDER BY CreatedDate DESC LIMIT 1].External_Id__c.removeStart('USER-001-');
    }

    @IsTest
    static void testGiveAccess() {
        String t = token();
        User testUser = [SELECT Id, External_Id__c,ProfileId FROM User WHERE External_Id__c = :('USER-001-' + t)];

        User testUser2 = [SELECT Id, External_Id__c,ProfileId FROM User WHERE External_Id__c = :('USER-002-' + t)];
        
        Account testAccount = [SELECT Id, External_Id__c FROM Account WHERE External_Id__c = :('ACC-001-' + t)];



        Assigned_User__c testAssignedUser = new Assigned_User__c(
            Account__c = testAccount.Id,
            User__c = testUser.Id,
            type__c='Sales Manager'
           // Total_Revenue_Calculated__c = null
           // Account__c=testAccount.id
        );
        insert testAssignedUser;
        
        Assigned_User__c testAssignedUser2 = new Assigned_User__c(
            Account__c = testAccount.Id,
            User__c = testUser2.Id,
            type__c='Sales Manager',
            status__c='Inactive'
           //  type__c='typeValue'
        );
        
        insert testAssignedUser2;
        
         Assignedusertargetrevenue__c autr= new Assignedusertargetrevenue__c();
        autr.Assigned_User__c=testAssignedUser.id;
        autr.Corporate_Revenue__c=500;
        insert autr;
        
        List<Object> rowsData = new List<Object>{
            new Map<String, Object>{'External Id' => testUser.External_Id__c, 'Account External Id' => testAccount.External_Id__c, 'Title' => 'Sales Manager', 'Status'=>'Inactive','Total Revenue Calculated'=>'50'},
                new Map<String, Object>{'External Id' => testUser2.External_Id__c, 'Account External Id' =>' testAccount.External_Id__c', 'Title' => 'tit Manager','Status'=>'Active','Total Revenue Calculated'=>'50'},
            
            new Map<String, Object>{'External Id' => testUser2.External_Id__c, 'Account External Id' => testAccount.External_Id__c, 'Title' => 'Sales Manager','Status'=>'Active','Total Revenue Calculated'=>'50'}
        };
            
            List<Object> rowsData1 = new List<Object>{ new Map<String, Object>{}};
         Test.startTest();
        InsertAssignedUserRecords.previewAssignedUserCSV(new List<Assigned_User__c>{ testAssignedUser });
        InsertAssignedUserRecords.processAssignedUserCSV( rowsData );
      //  InsertAssignedUserRecords.PreviewCSVResponse;
      //  
        InsertAssignedUserRecords.processAssignedUserCSV( rowsData1 );

        Test.stopTest();
}
     @isTest
    static void testPreviewAssignedUserCSV_Success() {
        String t = token();
        User testUser = [SELECT Id, External_Id__c,ProfileId FROM User WHERE External_Id__c = :('USER-001-' + t)];
        Account testAccount = [SELECT Id, External_Id__c FROM Account WHERE External_Id__c = :('ACC-001-' + t)];

        // Prepare a valid CSV data payload
        List<Object> rowsData = new List<Object>{
            new Map<String, Object>{'External Id' => testUser.External_Id__c, 'Account External Id' => testAccount.External_Id__c, 'Title' => 'Terriotry Manager'},
            new Map<String, Object>{'External Id' => 'USER-002-' + t, 'Account External Id' => 'ACC-003-' + t, 'Title' => 'Admin'}
        };
        
        // Create the non-existent records in Salesforce that we are uploading
        // to ensure the external IDs are found during the preview step
        User newUser = new User(
            FirstName = 'New',
            LastName = 'User',
            External_Id__c = 'USER-0023-' + t,
            Alias = 'nuser',
            Email = 'new.user@example.com',
            Username ='testpoiubbbser2.' + t + '@example.com',
            ProfileId = testUser.ProfileId,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert newUser;

        Account newAccount1 = new Account(Name = 'New Account 1', External_Id__c = 'ACC-002-' + t);
        Account newAccount2 = new Account(Name = 'New Account 2', External_Id__c = 'ACC-003-' + t);
        insert new List<Account>{newAccount1, newAccount2};
        
        Test.startTest();
        // Call the method to test
        InsertAssignedUserRecords.PreviewCSVResponse response;
        try {
            response = InsertAssignedUserRecords.previewAssignedUserCSV(rowsData);
        } catch (Exception e) {
            System.assert(false, 'Unexpected exception occurred: ' + e.getMessage());
        }
        Test.stopTest();
    }
    
    @isTest
    static void testPreviewAssignedUserCSV_WithErrors() {
        String t = token();
        User testUser = [SELECT External_Id__c,ProfileId FROM User WHERE External_Id__c = :('USER-001-' + t)];
        Account testAccount = [SELECT External_Id__c FROM Account WHERE External_Id__c = :('ACC-001-' + t)];

        // Prepare CSV data with errors:
        // 1. Missing Account External ID
        // 2. User External ID not found
        // 3. Invalid picklist value
        // 4. Duplicate record within the CSV
        // 5. Duplicate record already in the database
        List<Object> rowsData = new List<Object>{
            new Map<String, Object>{'External Id' => testUser.External_Id__c, 'Account External Id' => '', 'Title' => 'Admin'},
            new Map<String, Object>{'External Id' => 'USER-999', 'Account External Id' => testAccount.External_Id__c, 'Title' => 'Admin'},
            new Map<String, Object>{'External Id' => testUser.External_Id__c, 'Account External Id' => ('ACC-002-' + t), 'Title' => 'Invalid Type'},
            new Map<String, Object>{'External Id' => ('USER-998-' + t), 'Account External Id' => ('ACC-002-' + t), 'Title' => 'Admin'},
            new Map<String, Object>{'External Id' => ('USER-998-' + t), 'Account External Id' => ('ACC-002-' + t), 'Title' => 'Admin'}, // In-CSV duplicate
            new Map<String, Object>{'External Id' => testUser.External_Id__c, 'Account External Id' => testAccount.External_Id__c, 'Title' => 'Admin'} // Database duplicate
        };
                    // Create the non-existent records in Salesforce that we are uploading
        // to ensure the external IDs are found during the preview step
        Account newAccount = new Account(Name = 'New Account', External_Id__c = 'ACC-002-' + t);
        insert newAccount;
        User newUser = new User(
            FirstName = 'New',
            LastName = 'User',
            External_Id__c = 'USER-998-' + t,
            Alias = 'nuser',
            Email = 'new.user.2.' + t + '@example.com',
            Username = 'vngbgrbg.' + t + '@example.com',
            ProfileId = testUser.ProfileId,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert newUser;

        Test.startTest();
        // Call the method to test
        InsertAssignedUserRecords.PreviewCSVResponse response = InsertAssignedUserRecords.previewAssignedUserCSV(rowsData);
        Test.stopTest();

        // Assertions
              System.assertEquals(6, response.totalRows, 'Total rows count should be 6.');

    }
    
    //testing empty rowsData
    //

	 @isTest
    static void testProcessAssignedUserCSV_NoValidRecords() {
        // Prepare CSV data with no valid records (only errors)
        List<Object> rowsData = new List<Object>{
            new Map<String, Object>{'External Id' => 'USER-999', 'Account External Id' => 'ACC-999', 'Title' => 'Admin'}
        };

        Test.startTest();
        // Call the method to test
        Boolean caughtException = false;
        try {
            InsertAssignedUserRecords.ProcessCSVResponse response = InsertAssignedUserRecords.processAssignedUserCSV(rowsData);
        } catch (AuraHandledException e) {
            caughtException = true;
            System.assert(e.getMessage().contains('No valid records found'), 'Expected "No valid records" exception.');
        }
        Test.stopTest();
        
        // Assertions
       // System.assertEquals(true, caughtException, 'An AuraHandledException should be thrown.');
    }
}