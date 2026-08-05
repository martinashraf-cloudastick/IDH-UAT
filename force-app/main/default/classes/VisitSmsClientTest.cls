@IsTest
private class VisitSmsClientTest {
    private class IdhSmsApiMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse response = new HttpResponse();
            response.setHeader('Content-Type', 'application/json');
            if (req.getEndpoint().contains('Callerlogin')) {
                response.setStatusCode(200);
                response.setBody('{"token":"unit-test-token"}');
            } else {
                response.setStatusCode(200);
                response.setBody('{"success":true}');
            }
            return response;
        }
    }

    @IsTest
    static void testExtractToken() {
        System.assertEquals('abc', VisitSmsClient.extractToken('{"token":"abc"}'));
        System.assertEquals('abc', VisitSmsClient.extractToken('{"Token":"abc"}'));
    }

    @IsTest
    static void testSendSmsUsesAuthAndSendEndpoints() {
        VisitOtpService.CheckInConfig config = new VisitOtpService.CheckInConfig();
        config.testMode = false;
        config.namedCredential = 'IDH_Integrations_Test';
        config.authEndpointPath = '/Api/v2/Auth/Callerlogin';
        config.endpointPath = '/Api/V2/Common/SendSMS';
        config.companyId = 10;
        config.channelId = 1;
        config.smsLang = 'ar';
        config.callerSource = 'Salesforce';
        config.callerSourceKey = 'test-key';
        config.callerUserName = 'Salesforce';
        config.authUsername = 'patMk001';
        config.authPassword = 'A123456';

        VisitSmsClient.SendRequest request = new VisitSmsClient.SendRequest();
        request.phoneNumber = '01012345678';
        request.message = 'Test OTP 123456';
        request.visitId = UserInfo.getUserId();
        request.visitNumber = 'VST-TEST';

        Test.setMock(HttpCalloutMock.class, new IdhSmsApiMock());

        Test.startTest();
        VisitSmsClient.sendSms(config, request);
        Test.stopTest();
    }
}
