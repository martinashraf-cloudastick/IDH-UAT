@isTest
private class GlobalAccessTokenTest {
    @TestSetup
    public static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    // Mock class for HTTP response
    class MockHttpResponseGenerator implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"access_token":"mocked_token_123"}');
            res.setStatusCode(200);
            return res;
        }
    }

    @isTest
    public static void testFetchAndSaveAccessToken() {
        Test.startTest();
        
        // Register the mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator());
        
        
        GlobalAccessToken.fetchAndSaveAccessToken();
        
        Test.stopTest();
        
    }

    @isTest
    public static void testGetSavedAccessToken() {
        String token = GlobalAccessToken.getSavedAccessToken();
       
    }
}