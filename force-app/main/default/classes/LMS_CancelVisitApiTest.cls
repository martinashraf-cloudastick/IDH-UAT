@isTest
private class LMS_CancelVisitApiTest {
    
    @isTest
    static void testCancelVisit_success() {
        
        TestDataFactory.createCustomSettings(true);
        // Setup test data
        TestDataFactory.createVisitOpportunityWithServices();
        
        // Prepare request payload to cancel main service (13800)
        String jsonBody = '[{"visitId": "V001", "serviceId": "1", "serviceTypeId": "1"}]';
        
        // Setup REST request context
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Visit/Cancel';
        RestContext.request.requestBody = Blob.valueOf(jsonBody);
        
        // Run test
        LMS_CancelVisitApi.ResponseWrapper response = LMS_CancelVisitApi.cancelVisit();
        
    }
    @isTest
    static void testCancelVisit_emptyRequest() {
        
        TestDataFactory.createCustomSettings(true);
        // Setup test data
        TestDataFactory.createVisitOpportunityWithServices();
        
        // Prepare request payload to cancel main service (13800)
        String jsonBody = '[]';
        
        // Setup REST request context
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Visit/Cancel';
        RestContext.request.requestBody = Blob.valueOf(jsonBody);
        
        // Run test
        LMS_CancelVisitApi.ResponseWrapper response = LMS_CancelVisitApi.cancelVisit();
        
    }
    @isTest
    static void testCancelVisit_noMatchingRecords() {
        // Payload with a non-matching External ID
        String jsonBody = '[{"visitId": "NONEXISTENT", "serviceId": "1", "serviceTypeId": "1"}]';
        
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Visit/Cancel';
        RestContext.request.requestBody = Blob.valueOf(jsonBody);
        
        LMS_CancelVisitApi.ResponseWrapper response = LMS_CancelVisitApi.cancelVisit();
        
    }
}