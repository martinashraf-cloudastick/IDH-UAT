@IsTest
private class VisitOtpServiceTest {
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

    @TestSetup
    static void makeData() {
        TestDataFactory.createCustomSettings(true);
        Visit_Verification_Settings__c settings = Visit_Verification_Settings__c.getOrgDefaults();
        settings.SetupOwnerId = UserInfo.getOrganizationId();
        settings.Otp_Enabled__c = true;
        settings.Geofence_Enabled__c = true;
        settings.Otp_Ttl_Minutes__c = 10;
        settings.Test_Mode__c = true;
        settings.Named_Credential__c = 'IDH_Integrations_Test';
        upsert settings;
    }

    private static String getSentOtp(Id visitId) {
        Visit__c visit = [SELECT OTP_Code__c FROM Visit__c WHERE Id = :visitId];
        return visit.OTP_Code__c;
    }

    @IsTest
    static void testSendAndValidateOtpSuccess() {
        Account doctor = new Account(Name = 'Dr OTP Ok', Mobile__c = '01012345678', Phone = '0221111111');
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.setMock(HttpCalloutMock.class, new IdhSmsApiMock());
        Test.startTest();
        VisitOtpService.OtpResult sent = VisitOtpService.sendOtp(visit.Id, null);
        System.assertEquals(true, sent.success, sent.message);
        System.assertEquals('01012345678', sent.phoneUsed);

        String otpCode = getSentOtp(visit.Id);
        System.assertNotEquals(null, otpCode);

        VisitOtpService.OtpResult validated = VisitOtpService.validateOtp(visit.Id, otpCode);
        Test.stopTest();

        System.assertEquals(true, validated.success);
        System.assertEquals(true, validated.otpVerified);
        visit = [SELECT FaultyVisit__c, OTP_Code__c, Doctor_mobile_number__c FROM Visit__c WHERE Id = :visit.Id];
        System.assertEquals(false, visit.FaultyVisit__c);
        System.assertEquals(null, visit.OTP_Code__c);
        System.assertEquals('01012345678', visit.Doctor_mobile_number__c);
    }

    @IsTest
    static void testInvalidOtpMarksFaultyVisit() {
        Account doctor = new Account(Name = 'Dr OTP Fail', Mobile__c = '01098765432');
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.setMock(HttpCalloutMock.class, new IdhSmsApiMock());
        Test.startTest();
        VisitOtpService.sendOtp(visit.Id, null);
        VisitOtpService.OtpResult validated = VisitOtpService.validateOtp(visit.Id, '000000');
        Test.stopTest();

        System.assertEquals(false, validated.success);
        System.assertEquals(false, validated.otpVerified);
        visit = [SELECT FaultyVisit__c FROM Visit__c WHERE Id = :visit.Id];
        System.assertEquals(true, visit.FaultyVisit__c);
    }

    @IsTest
    static void testPhoneOverridePreferred() {
        Account doctor = new Account(Name = 'Dr Override', Mobile__c = '01011112222');
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.setMock(HttpCalloutMock.class, new IdhSmsApiMock());
        Test.startTest();
        VisitOtpService.OtpResult sent = VisitOtpService.sendOtp(visit.Id, '01099998888');
        Test.stopTest();

        System.assertEquals(true, sent.success);
        System.assertEquals('01099998888', sent.phoneUsed);
    }

    @IsTest
    static void testGeofenceOutsideRadiusBlocked() {
        Account doctor = new Account(
            Name = 'Dr Far',
            ShippingLatitude = 30.1406367,
            ShippingLongitude = 31.3776263
        );
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.startTest();
        VisitOtpService.GeofenceResult geo = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            33.6844,
            73.0479
        );
        Test.stopTest();

        System.assertEquals(false, geo.allowed);
        System.assertEquals(true, geo.otpEnabled);
        System.assert(geo.distanceKm > 1000, 'Expected long-distance check-in to be blocked.');
    }

    @IsTest
    static void testGeofenceInsideRadiusAllowed() {
        Account doctor = new Account(
            Name = 'Dr Near',
            ShippingLatitude = 30.1406367,
            ShippingLongitude = 31.3776263
        );
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.startTest();
        VisitOtpService.GeofenceResult geo = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            30.1407,
            31.3777
        );
        Test.stopTest();

        System.assertEquals(true, geo.allowed);
    }

    @IsTest
    static void testGeofenceOutsideRadiusBlockedWithDistanceMi() {
        Account doctor = new Account(Name = 'Dr Far');
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        Test.startTest();
        // 2 miles ≈ 3.2 km > 0.5 km default radius
        VisitOtpService.GeofenceResult geo = VisitOtpService.evaluateGeofence(visit.Id, 2);
        Test.stopTest();

        System.assertEquals(false, geo.allowed);
        System.assertEquals(true, geo.otpEnabled);
    }

    @IsTest
    static void testInvocableSendAndValidate() {
        Account doctor = new Account(Name = 'Dr Invocable', Mobile__c = '01055556666');
        insert doctor;
        Visit__c visit = new Visit__c(Account__c = doctor.Id, Visit_Date__c = Date.today());
        insert visit;

        VisitCheckInVerificationInvocable.Request sendReq = new VisitCheckInVerificationInvocable.Request();
        sendReq.actionName = VisitCheckInVerificationInvocable.ACTION_SEND_OTP;
        sendReq.visitId = visit.Id;

        Test.setMock(HttpCalloutMock.class, new IdhSmsApiMock());
        Test.startTest();
        List<VisitCheckInVerificationInvocable.Response> sendRes =
            VisitCheckInVerificationInvocable.invoke(new List<VisitCheckInVerificationInvocable.Request>{ sendReq });
        System.assertEquals(true, sendRes[0].success);

        VisitCheckInVerificationInvocable.Request validateReq = new VisitCheckInVerificationInvocable.Request();
        validateReq.actionName = VisitCheckInVerificationInvocable.ACTION_VALIDATE_OTP;
        validateReq.visitId = visit.Id;
        validateReq.enteredOtp = getSentOtp(visit.Id);

        List<VisitCheckInVerificationInvocable.Response> validateRes =
            VisitCheckInVerificationInvocable.invoke(new List<VisitCheckInVerificationInvocable.Request>{ validateReq });
        Test.stopTest();

        System.assertEquals(true, validateRes[0].success);
        System.assertEquals(true, validateRes[0].otpVerified);
    }
}
