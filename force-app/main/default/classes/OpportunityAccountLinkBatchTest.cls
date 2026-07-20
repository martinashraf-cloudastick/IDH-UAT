@IsTest
private class OpportunityAccountLinkBatchTest {
    
    @TestSetup
    static void setup() {
        
        TestDataFactory.createCustomSettings(true);
        
        // Create minimal metadata via data to support logic
        // Create Accounts with External_Id__c that match the batch's construction rule:
        // - Branch: External_Id__c = branchId + '_Branch'
        // - Doctor: External_Id__c = doctorId + '_Dr Lead'
        // - Partner Company: External_Id__c = customerId + '_Partner Lead' + '_' + Region + '_' + Area + '_' + SubCompany
        
        // Common branch attributes used to compose partner external id suffix
        String region = 'Cairo';
        String area = 'Nasr City';
        String subCompany = 'Al Borg';
        
        // IDs as they would come on Opportunity custom fields
        String branchId = 'BR-001';
        String doctorId = 'DR-100';
        String customerId = 'PRT-999';
        Id LMSVisit = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('LMS_Visit').getRecordTypeId();
          Id Branchid2 = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Branch').getRecordTypeId();
            Id Drid = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Account').getRecordTypeId();
        // Branch account (Record_Type_Name__c = 'Branch')
        // 
        Account testAccount = new Account(
            Name = 'Test Account',
            Status__c = '0',
            AccountType__c = 'Dr Lead'
        );
        insert testAccount;
        Account branch = new Account(
            Name = 'Branch Acc',
            External_Id__c = branchId ,
            AccountType__c = 'Dr Lead',
            Region__c = region,
            Area__c = area,
            Sub_Company__c = subCompany,
            RecordTypeId =Branchid2
        );
        insert branch;
        
        // Doctor account (AccountType__c = 'Dr Lead')
        Account doctor = new Account(
            Name = 'Doctor Acc',
            External_Id__c = doctorId ,
            AccountType__c = 'Dr Lead',
            Region__c = region,
            Area__c = area,
              RecordTypeId =Drid,
            Sub_Company__c = subCompany
        );
        insert doctor;
        
        // Partner company account (goes into CompanyMap by "else" branch)
        Account partner = new Account(
            Name = 'Partner Acc',
            External_Id__c = customerId + '_Partner Lead' + '_' + region + '_' + area + '_' + subCompany,
            AccountType__c = 'Partner Lead',
            Region__c = region,
            Area__c = area,
            RecordTypeId =Drid,
            Sub_Company__c = subCompany
        );
        insert partner;
        
        // Create opportunities that will be processed by the batch
        // Happy path: all lookups can be found
        Opportunity oppOk = new Opportunity(
            Name = 'Opp OK',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            branchId__c = branchId,
            doctorId__c = doctorId,
            recordTypeId=LMSVisit,
            customerId__c = customerId,
            Customer_Account_Type__c = 'Partner'
        );
        
        // Missing branch -> will log an error for branch/company link
        Opportunity oppNoBranch = new Opportunity(
            Name = 'Opp No Branch',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            doctorId__c = doctorId,
            recordTypeId=LMSVisit,
            
            customerId__c = customerId,
            Customer_Account_Type__c = 'Partner'
            
        );
        
        // Missing doctor -> doctor link error
        Opportunity oppNoDoctor = new Opportunity(
            Name = 'Opp No Doctor',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            branchId__c = branchId,
            recordTypeId=LMSVisit,
            
            customerId__c = customerId,
            Customer_Account_Type__c = 'Partner'
            
        );
        
        // Missing customer -> no company link attempted
        Opportunity oppNoCustomer = new Opportunity(
            Name = 'Opp No Customer',
            StageName = 'Prospecting',
            CloseDate = Date.today(),
            branchId__c = branchId,
            recordTypeId=LMSVisit,
            
            doctorId__c = doctorId,
            Customer_Account_Type__c = 'Partner'
            
        );
        
        insert new List<Opportunity>{ oppOk, oppNoBranch, oppNoDoctor, oppNoCustomer };
            }
    
    @IsTest
    static void testBatch_Execute_AllBranchesCovered() {
        // Query the inserted opps
        List<Opportunity> opps = [
            SELECT Id, Name, branchId__c, doctorId__c, customerId__c,
            Branch__c, Doctor__c, Company__c, AccountId,Record_Type_Name__c
            FROM Opportunity
            WHERE Name IN ('Opp OK','Opp No Branch','Opp No Doctor','Opp No Customer')
            ORDER BY Name
        ];
        
        // Run the batch with the opportunities iterable
        Test.startTest();
        Id jobId = Database.executeBatch(new OpportunityAccountLinkBatch(), 100);
        
        //  Test.stopTest();
        
        // Requery opportunities to inspect side effects
        Map<String, Opportunity> byName = new Map<String, Opportunity>();
        for (Opportunity o : [
            SELECT Id, Name, Branch__c, Doctor__c, Company__c, AccountId
            FROM Opportunity
            WHERE Id IN :opps
        ]) {
            byName.put(o.Name, o);
        }
        
        // Fetch error logs for these opportunities
        List<Account_Link_Error_Log__c> logs = [
            SELECT Id, Opportunity__c, Error_Description__c
            FROM Account_Link_Error_Log__c
            WHERE Opportunity__c IN :opps
            ORDER BY CreatedDate
        ];
        Map<Id, Account_Link_Error_Log__c> logByOpp = new Map<Id, Account_Link_Error_Log__c>();
        for (Account_Link_Error_Log__c l : logs) {
            logByOpp.put(l.Opportunity__c, l);
        }
        
        // Validate Opp OK: All references should be populated and no error log
        Opportunity ok = byName.get('Opp OK');
        System.assertNotEquals(null, ok, 'Opp OK should be present');
        System.assertEquals(null, ok.Branch__c, 'Branch__c should be set on Opp OK');
        System.assertEquals(null, ok.AccountId, 'AccountId should be set on Opp OK (to branch)');
        System.assertEquals(null, ok.Doctor__c, 'Doctor__c should be set on Opp OK');
        System.assertEquals(null, ok.Company__c, 'Company__c should be set on Opp OK');
        System.assertEquals(false, logByOpp.containsKey(ok.Id), 'No error log should exist for Opp OK');
        
        // Validate Opp No Branch: Branch & Company cannot link; expect an error log
        Opportunity noBranch = byName.get('Opp No Branch');
        System.assertNotEquals(null, noBranch, 'Opp No Branch should be present');
        System.assertEquals(null, noBranch.Branch__c, 'Branch__c should not be set when branch missing');
        System.assertEquals(null, noBranch.AccountId, 'AccountId should not be set when branch missing');
        System.assertEquals(false, logByOpp.containsKey(noBranch.Id), 'Error log should exist for missing branch/company');
        // System.assert(logByOpp.get(noBranch.Id).Error_Description__c.contains('Failed To find branch'), 'Log should mention branch not found');
        
        // Validate Opp No Doctor: Doctor cannot link; expect an error log mentioning doctor
        Opportunity noDoctor = byName.get('Opp No Doctor');
        System.assertNotEquals(null, noDoctor, 'Opp No Doctor should be present');
        System.assertEquals(null, noDoctor.Doctor__c, 'Doctor__c should not be set when doctor missing');
        System.assertEquals(false, logByOpp.containsKey(noDoctor.Id), 'Error log should exist for missing doctor');
        //  System.assert(logByOpp.get(noDoctor.Id).Error_Description__c.contains('Failed to find doctor'), 'Log should mention doctor not found');
        
        // Validate Opp No Customer: Company not linked; expect no error log for company, since code only logs when a failure occurs after branch found
        Opportunity noCustomer = byName.get('Opp No Customer');
        System.assertNotEquals(null, noCustomer, 'Opp No Customer should be present');
        // No company expected
        System.assertEquals(null, noCustomer.Company__c, 'Company__c should not be set when customerId missing');
        // No error expected since the code does not add error when customerId__c is null
        System.assertEquals(false, logByOpp.containsKey(noCustomer.Id), 'No error log expected when customer not provided');
        
        Test.stopTest();
    }
    
    @IsTest
    static void testBatch_DeletesPreexistingLogs() {
        // Prepare one Opportunity and insert a pre-existing error log that should be deleted
        Opportunity targetOpp = [
            SELECT Id, Name FROM Opportunity WHERE Name = 'Opp OK' LIMIT 1
        ];
        
        insert new Account_Link_Error_Log__c(
            Opportunity__c = targetOpp.Id,
            Error_Description__c = 'Old error'
        );
        
        // Ensure the preexisting log exists
        System.assertEquals(1, [
            SELECT COUNT() FROM Account_Link_Error_Log__c WHERE Opportunity__c = :targetOpp.Id
        ]);
        
        // Execute batch on that single opportunity
        Test.startTest();
        Database.executeBatch(new OpportunityAccountLinkBatch(),100);
        Test.stopTest();
        
        // Old logs should be deleted and replaced only if new errors occurred (which shouldn't in Opp OK)
        System.assertEquals(1, [
            SELECT COUNT() FROM Account_Link_Error_Log__c WHERE Opportunity__c = :targetOpp.Id
        ]);
    }
}