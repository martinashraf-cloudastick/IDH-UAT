@isTest
public class CreateUpdateVisitApiHelperTest {
    @TestSetup
    static void setupTestData() {

       

        // Create test data
        TestDataFactory.createCustomSettings(true);
        
        // Create test accounts for doctor, branch, and customer
        List<Account> accounts = new List<Account>();
        
        // Doctor account
        Account doctorAccount = new Account(
            Name = 'LMS Integration',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Account').getRecordTypeId(),
            External_Id__c = '100_Dr Lead',
            External_Id_Created__c = true
        );
        accounts.add(doctorAccount);
        
        // Branch account
        Account branchAccount = new Account(
            Name = 'LMS Integration',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId(),
            External_Id__c = '1011_Branch',
            Region__c = 'Alex',
            Area__c = 'Alex 1',
            Sub_Company__c = 'Al Borg',
            External_Id_Created__c = true
        );
        accounts.add(branchAccount);
        
        // Corporate account
        Account corporateAccount = new Account(
            Name = 'LMS Integration',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Account').getRecordTypeId(),
            External_Id__c = '3001_Corporate Lead',
            External_Id_Created__c = true
        );
        Account mappedCorpAccount = new Account(
            Name = 'LMS Integration',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Account').getRecordTypeId(),
            External_Id__c = '3001_Corporate Lead_Alex_Alex 1_Al Borg',
            External_Id_Created__c = true
        );
        accounts.add(corporateAccount);
        accounts.add(mappedCorpAccount);
        
        insert accounts;
        
        List<PricebookEntry> prod = TestDatafactory.createPricebookEntries(4);
    }
    
    
    
    @IsTest
    public static void testProcessRequest() {
        Id pricebookId = Test.getStandardPricebookId();
        update new Pricebook2(Id = pricebookId, IsActive = true);
        
        // Create a test request body
        String jsonBody = '[' +
                '{' +
                    '"visitDate": "2025-04-11",' +
                    '"visitId": "2059929708",' +
                    '"visitNumber": "20325512156",' +
                    '"customerAccountId": 3001,' +
                    '"visitType": "Corp",' +
                    '"patientType": "%المريض يسدد20",' +
                    '"patientPercent": 0,' +
                    '"companykey": 10,' +
                    '"branchId": 1011,' +
                    '"doctorAccountID": 100,' +
                    '"totalValue": 982,' +
                    '"patientValue": 196.4,' +
                    '"insuranceValue": 785.6,' +
                    '"discountValue": 0,' +
                    '"finalValue": 982,' +
                    '"finalPatientValue": 196.4,' +
                    '"finalInsuranceValue": 785.6,' +
                    '"service": [' +
                        '{"serviceTypeId": 1, "serviceId": "1", "profileService": null, "totalValue": 600, "patientValue": 120, "finalValue": 600, "insuranceValue": 480, "discountValue": 0, "finalPatientValue": 120, "finalInsuranceValue": 480, "quantity": 2},' +
                        '{"serviceTypeId": 1, "serviceId": "2", "profileService": [{"serviceTypeId": 1, "serviceId": "2", "totalValue": 95, "patientValue": 19, "finalValue": 95, "insuranceValue": 76, "discountValue": 0, "finalPatientValue": 19, "finalInsuranceValue": 76, "quantity": 2}], "totalValue": 95, "patientValue": 19, "finalValue": 95, "insuranceValue": 76, "discountValue": 0, "finalPatientValue": 19, "finalInsuranceValue": 76, "quantity": 2},' +
                        '{"serviceTypeId": 1, "serviceId": "3", "profileService": null, "totalValue": 135, "patientValue": 27, "finalValue": 135, "insuranceValue": 108, "discountValue": 0, "finalPatientValue": 27, "finalInsuranceValue": 108},' +
                        '{"serviceTypeId": 1, "serviceId": "4", "profileService": null, "totalValue": 152, "patientValue": 30.4, "finalValue": 152, "insuranceValue": 121.6, "discountValue": 0, "finalPatientValue": 30.4, "finalInsuranceValue": 121.6}' +
                    ']' +
                '}' +
            ']' ;
        
        // Set up the mock request
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/visit';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        
        // Set the request in RestContext
        RestContext.request = req;
        
        // Call the method to test
        CreateUpdateVisitApiHelper.ResponseWrapper response = CreateUpdateVisitApiHelper.processRequest();
  
    }
    @isTest
    public static void failedTestProcessRequest() {
        Id pricebookId = Test.getStandardPricebookId();
        update new Pricebook2(Id = pricebookId, IsActive = true);
        
        // Create a test request body
        String jsonBody = '[' +
                '{' +
                    '"visitDate": "2025-04-11",' +
                    '"visitId": "2059929708",' +
                    '"visitNumber": "20325512156",' +
                    '"customerAccountId": 3001,' +
                    '"visitType": "Corp",' +
                    '"patientType": "%المريض يسدد20",' +
                    '"patientPercent": 0,' +
                    '"companykey": 10,' +
                    '"branchId": 1011,' +
                    '"doctorAccountID": 100,' +
                    '"totalValue": 982,' +
                    '"patientValue": 196.4,' +
                    '"insuranceValue": 785.6,' +
                    '"discountValue": 0,' +
                    '"finalValue": 982,' +
                    '"finalPatientValue": 196.4,' +
                    '"finalInsuranceValue": 785.6,' +
                    '"service": [' +
                        '{"serviceTypeId": 1, "serviceId": "1", "profileService": null, "totalValue": 600, "patientValue": 120, "finalValue": 600, "insuranceValue": 480, "discountValue": 0, "finalPatientValue": 120, "finalInsuranceValue": 480, "quantity": 2},' +
                        '{"serviceTypeId": 1, "serviceId": "2", "profileService": {"serviceTypeId": 1, "serviceId": "2", "totalValue": 95, "patientValue": 19, "finalValue": 95, "insuranceValue": 76, "discountValue": 0, "finalPatientValue": 19, "finalInsuranceValue": 76, "quantity": 2}, "totalValue": 95, "patientValue": 19, "finalValue": 95, "insuranceValue": 76, "discountValue": 0, "finalPatientValue": 19, "finalInsuranceValue": 76, "quantity": 2},' +
                        '{"serviceTypeId": 1, "serviceId": "3", "profileService": null, "totalValue": 135, "patientValue": 27, "finalValue": 135, "insuranceValue": 108, "discountValue": 0, "finalPatientValue": 27, "finalInsuranceValue": 108},' +
                        '{"serviceTypeId": 1, "serviceId": "4", "profileService": null, "totalValue": 152, "patientValue": 30.4, "finalValue": 152, "insuranceValue": 121.6, "discountValue": 0, "finalPatientValue": 30.4, "finalInsuranceValue": 121.6}' +
                    ']' +
                '}' +
            ']' ;
        
        // Set up the mock request
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/visit';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        
        // Set the request in RestContext
        RestContext.request = req;
        
        // Call the method to test
        CreateUpdateVisitApiHelper.ResponseWrapper response = CreateUpdateVisitApiHelper.processRequest();
        
    }

    @isTest
    public static void testProcessRequestWithInvalidData() {
        // Create a test request body with invalid data
        String jsonBody = '[' +
                '{' +
                    '"visitDate": "2025-04-11",' +
                    '"visitId": "",' +
                    '"visitNumber": "20325512156",' +
                    '"customerAccountId": 3001,' +
                    '"visitType": "Corp",' +
                    '"patientType": "%المريض يسدد20",' +
                    '"patientPercent": 0,' +
                    '"companykey": 10,' +
                    '"branchId": 1011,' +
                    '"doctorAccountID": 100,' +
                    '"totalValue": 982,' +
                    '"patientValue": 196.4,' +
                    '"insuranceValue": 785.6,' +
                    '"discountValue": 0,' +
                    '"finalValue": 982,' +
                    '"finalPatientValue": 196.4,' +
                    '"finalInsuranceValue": 785.6,' +
                    '"service": [' +
                        '{' +
                            '"serviceTypeId": 1, "serviceId": "1", "profileService": null, "totalValue": 600, "patientValue": 120, "finalValue": 600, "insuranceValue": 480, "discountValue": 0, "finalPatientValue": 120, "finalInsuranceValue": 480, "quantity": 2}' +
                        ']' +
                '}' +
            ']' ;
        
        // Set up the mock request
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/visit';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        
        // Set the request in RestContext
        RestContext.request = req;
        
        // Call the method to test
        CreateUpdateVisitApiHelper.ResponseWrapper response = CreateUpdateVisitApiHelper.processRequest();
        
    
    }
}