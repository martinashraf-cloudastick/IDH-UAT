@isTest
private class VisitOtpServiceTest {
    private static final Decimal ACCOUNT_LAT = 30.5887445;
    private static final Decimal ACCOUNT_LON = 31.5058553;
    private static final Decimal NEAR_LAT = 30.5888;
    private static final Decimal NEAR_LON = 31.5059;
    private static final Decimal FAR_LAT = 30.078;
    private static final Decimal FAR_LON = 31.0127;

    @TestSetup
    static void makeData() {
        TestDataFactory.createCustomSettings(true);
        insert new Visit_Verification_Settings__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Geofence_Enabled__c = true,
            Geofence_Radius_km__c = 0.5,
            Geofence_Tolerance_km__c = 0,
            Otp_Enabled__c = false
        );
    }

    @IsTest
    static void evaluateGeofenceStoresDistanceWhenWithinRadius() {
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            NEAR_LAT,
            NEAR_LON
        );
        Test.stopTest();

        System.assertEquals(true, result.allowed, result.message);
        System.assertNotEquals(null, result.distanceKm);
        System.assert(result.distanceKm < 0.5, 'Expected within 0.5 km, was ' + result.distanceKm);
    }

    @IsTest
    static void evaluateGeofenceStoresDistanceWhenBypassed() {
        Visit__c visit = insertVisit(true);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            FAR_LAT,
            FAR_LON
        );
        Test.stopTest();

        System.assertEquals(true, result.allowed, result.message);
        System.assertNotEquals(null, result.distanceKm);
        System.assert(result.distanceKm > 0.5, 'Expected far distance on bypass, was ' + result.distanceKm);
    }

    @IsTest
    static void evaluateGeofenceBlocksOutsideRadiusAndStillStoresDistance() {
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            FAR_LAT,
            FAR_LON
        );
        Test.stopTest();

        System.assertEquals(false, result.allowed, result.message);
        System.assertNotEquals(null, result.distanceKm);
        System.assert(result.distanceKm > 0.5, 'Expected far distance when blocked, was ' + result.distanceKm);
    }

    @IsTest
    static void evaluateGeofenceBlocksWhenLocationMissing() {
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            null,
            null
        );
        Test.stopTest();

        System.assertEquals(false, result.allowed);
        System.assertEquals(null, result.distanceKm);
    }

    @IsTest
    static void evaluateGeofenceAllowsWhenAccountHasNoCoordinates() {
        Account acc = new Account(Name = 'No Geo Account');
        insert acc;
        Visit__c visit = insertVisitForAccount(acc.Id, false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            NEAR_LAT,
            NEAR_LON
        );
        Test.stopTest();

        System.assertEquals(true, result.allowed);
        System.assertEquals(null, result.distanceKm);
    }

    @IsTest
    static void evaluateGeofenceUsesProvidedDistanceMiles() {
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(visit.Id, 0.1);
        Test.stopTest();

        System.assertEquals(true, result.allowed);
        System.assertNotEquals(null, result.distanceKm);
    }

    @IsTest
    static void sendAndValidateOtpAreSkippedWhenDisabled() {
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.OtpResult sendResult = VisitOtpService.sendOtp(visit.Id, '01000000000');
        VisitOtpService.OtpResult validateResult = VisitOtpService.validateOtp(visit.Id, '123456');
        Test.stopTest();

        System.assertEquals(true, sendResult.otpSkipped);
        System.assertEquals(true, validateResult.otpSkipped);
        System.assertEquals(true, validateResult.otpVerified);
    }

    @IsTest
    static void evaluateGeofenceStoresDistanceWhenDisabled() {
        Visit_Verification_Settings__c settings = Visit_Verification_Settings__c.getOrgDefaults();
        settings.Geofence_Enabled__c = false;
        update settings;
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.GeofenceResult result = VisitOtpService.evaluateGeofence(
            visit.Id,
            null,
            FAR_LAT,
            FAR_LON
        );
        Test.stopTest();

        System.assertEquals(true, result.allowed, result.message);
        System.assertNotEquals(null, result.distanceKm);
    }

    @IsTest
    static void sendOtpRequiresPhoneWhenEnabled() {
        enableOtp();
        Account acc = new Account(Name = 'No Phone Account');
        insert acc;
        Visit__c visit = insertVisitForAccount(acc.Id, false);

        Test.startTest();
        VisitOtpService.OtpResult result = VisitOtpService.sendOtp(visit.Id, null);
        VisitOtpService.CheckInConfig config = VisitOtpService.getConfig();
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(true, config.otpEnabled);
    }

    @IsTest
    static void validateOtpCoversEnabledPaths() {
        enableOtp();
        Visit__c visit = insertVisit(false);

        Test.startTest();
        VisitOtpService.OtpResult alreadyVerified = VisitOtpService.validateOtp(visit.Id, '111111');
        VisitOtpService.OtpResult blank = VisitOtpService.validateOtp(visit.Id, '');

        visit.OTP_Code__c = null;
        visit.OTP_Expires_At__c = null;
        visit.FaultyVisit__c = true;
        update visit;
        VisitOtpService.OtpResult missing = VisitOtpService.validateOtp(visit.Id, '111111');

        visit.OTP_Code__c = '654321';
        visit.OTP_Expires_At__c = System.now().addMinutes(-1);
        visit.FaultyVisit__c = true;
        update visit;
        VisitOtpService.OtpResult expired = VisitOtpService.validateOtp(visit.Id, '654321');

        visit.OTP_Code__c = '654321';
        visit.OTP_Expires_At__c = System.now().addMinutes(10);
        visit.FaultyVisit__c = false;
        update visit;
        VisitOtpService.OtpResult invalid = VisitOtpService.validateOtp(visit.Id, '000000');

        visit.OTP_Code__c = '654321';
        visit.OTP_Expires_At__c = System.now().addMinutes(10);
        visit.FaultyVisit__c = false;
        update visit;
        VisitOtpService.OtpResult valid = VisitOtpService.validateOtp(visit.Id, '654321');
        Test.stopTest();

        System.assertEquals(true, alreadyVerified.otpVerified);
        System.assertEquals(false, blank.success);
        System.assertEquals(false, missing.success);
        System.assertEquals(false, expired.success);
        System.assertEquals(false, invalid.success);
        System.assertEquals(true, valid.otpVerified);
    }

    @IsTest
    static void helperMethodsAndInvocableAreCovered() {
        Visit__c visit = insertVisit(false);
        visit = VisitOtpService.queryVisit(visit.Id);

        Test.startTest();
        VisitOtpService.applyCustomSettings(VisitOtpService.buildDefaultConfig(), null);
        VisitOtpService.CheckInConfig populated = VisitOtpService.buildDefaultConfig();
        VisitOtpService.applyCustomSettings(
            populated,
            new Visit_Verification_Settings__c(
                Otp_Enabled__c = true,
                Geofence_Enabled__c = true,
                Geofence_Radius_km__c = 1,
                Geofence_Tolerance_km__c = 0.1,
                Otp_Ttl_Minutes__c = 12,
                Message_Template__c = 'Code {0} for {1}',
                Named_Credential__c = 'Visit_SMS',
                Auth_Endpoint_Path__c = '/auth',
                SMS_Endpoint_Path__c = '/sms',
                Test_Mode__c = true,
                Company_Id__c = 10,
                Channel_Id__c = 1,
                SMS_Lang__c = 'en',
                Caller_Source__c = 'Salesforce',
                Caller_Source_Key__c = 'key',
                Caller_User_Name__c = 'user',
                Auth_Username__c = 'auth',
                Auth_Password__c = 'secret'
            )
        );
        String phone = VisitOtpService.resolvePhone(visit, '010 111 2222');
        String fromAccount = VisitOtpService.resolvePhone(visit, null);
        visit.Doctor_mobile_number__c = '01234567890';
        String fromDoctor = VisitOtpService.resolvePhone(visit, null);
        VisitOtpService.markFaultyVisit(visit.Id, '+20 100-000-0000');
        String normalized = VisitOtpService.normalizePhone('abc');
        String otp = VisitOtpService.generateOtpCode();
        VisitOtpService.clearOtp(visit.Id);

        VisitCheckInVerificationInvocable.Request request = new VisitCheckInVerificationInvocable.Request();
        request.actionName = 'EVALUATE_GEOFENCE';
        request.visitId = visit.Id;
        request.userLatitude = NEAR_LAT;
        request.userLongitude = NEAR_LON;
        List<VisitCheckInVerificationInvocable.Response> responses =
            VisitCheckInVerificationInvocable.invoke(new List<VisitCheckInVerificationInvocable.Request>{ request });
        Test.stopTest();

        System.assertEquals('0101112222', phone);
        System.assertEquals('01234567890', fromDoctor);
        System.assertEquals('01000000000', fromAccount);
        System.assertEquals('', normalized);
        System.assertEquals(6, otp.length());
        System.assertEquals(1, responses.size());
        System.assertEquals(true, responses[0].allowed);
        System.assertNotEquals(null, responses[0].distanceKm);
    }

    private static void enableOtp() {
        Visit_Verification_Settings__c settings = Visit_Verification_Settings__c.getOrgDefaults();
        settings.Otp_Enabled__c = true;
        settings.Test_Mode__c = true;
        settings.Otp_Ttl_Minutes__c = 15;
        update settings;
    }

    private static Visit__c insertVisit(Boolean geofenceBypass) {
        Account acc = new Account(
            Name = 'Geofence Test Account',
            ShippingLatitude = ACCOUNT_LAT,
            ShippingLongitude = ACCOUNT_LON,
            Phone = '01000000000'
        );
        insert acc;
        return insertVisitForAccount(acc.Id, geofenceBypass);
    }

    private static Visit__c insertVisitForAccount(Id accountId, Boolean geofenceBypass) {
        String unique = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User assignedTo = new User(
            Username = 'geofence.visit.' + unique + '@example.com',
            LastName = 'Geofence',
            Email = 'geofence.visit.' + unique + '@example.com',
            Alias = unique.left(8),
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert assignedTo;

        if (geofenceBypass) {
            assignBypassPermission();
        }

        Visit__c visit = new Visit__c(
            Account__c = accountId,
            Assigned_To__c = assignedTo.Id,
            Visit_Date__c = Date.today(),
            Geofence_Bypass__c = geofenceBypass
        );
        insert visit;
        return visit;
    }

    private static void assignBypassPermission() {
        List<PermissionSet> permissionSets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'Visit_Geofence_Bypass_Manager'
            LIMIT 1
        ];
        if (permissionSets.isEmpty()) {
            return;
        }
        List<PermissionSetAssignment> existing = [
            SELECT Id
            FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
            AND PermissionSetId = :permissionSets[0].Id
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return;
        }
        insert new PermissionSetAssignment(
            AssigneeId = UserInfo.getUserId(),
            PermissionSetId = permissionSets[0].Id
        );
    }
}
