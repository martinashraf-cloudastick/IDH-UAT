@isTest
private class LMS_CreateProductApiTest {
    
    @testSetup
    static void setup() {
        // Ensure Standard Pricebook is active
        Id pricebookId = Test.getStandardPricebookId();
        update new Pricebook2(Id = pricebookId, IsActive = true);
        
        // Insert sample service category data
        List<Service_Category_Id__c> categories = new List<Service_Category_Id__c>{
            new Service_Category_Id__c(codeId__c = 1, name = 'Radiology'),
                new Service_Category_Id__c(codeId__c = 2, name = 'Laboratory')
                };
                    insert categories;
        
    }
    @isTest
    static void testCreateRecords_withProvidedJson() {
        // Set up mock request with your provided JSON
        String jsonBody = '[{"serviceTypeId": 4, "serviceId": 13800, "MODALITYID": 2, "serviceName": "x ray arm (humerus)  one-view  ( AP) - Right ", "ServicCatgoryID": 1, "Active": "true"}]';
        
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.requestBody = Blob.valueOf(jsonBody);
        
        // Call the API
        LMS_CreateProductApi.ResponseWrapper response = LMS_CreateProductApi.createRecords();
        


        
    }
}