@isTest
private class LMS_CancelServiceApiTest {

    @isTest
    static void testCancelService_success() {
        
        TestDataFactory.createCustomSettings(true);
        // Setup test data
        TestDataFactory.createVisitOpportunityWithServices();

        // Prepare request payload to cancel main service (13800)
        String jsonBody = '[{"visitId": "V001", "serviceId": "1", "serviceTypeId": "1"}]';

        // Setup REST request context
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Service/Cancel';
        RestContext.request.requestBody = Blob.valueOf(jsonBody);

        // Run test
        LMS_CancelServiceApi.ResponseWrapper response = LMS_CancelServiceApi.cancelService();


    }

    @isTest
    static void testCancelService_emptyRequest() {
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Service/Cancel';
        RestContext.request.requestBody = Blob.valueOf('[]');

        LMS_CancelServiceApi.ResponseWrapper response = LMS_CancelServiceApi.cancelService();

    }

    @isTest
    static void testCancelService_noMatchingRecords() {
        // Payload with a non-matching External ID
        String jsonBody = '[{"visitId": "NONEXISTENT", "serviceId": "999", "serviceTypeId": "9"}]';

        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/Service/Cancel';
        RestContext.request.requestBody = Blob.valueOf(jsonBody);

        LMS_CancelServiceApi.ResponseWrapper response = LMS_CancelServiceApi.cancelService();


    }
}