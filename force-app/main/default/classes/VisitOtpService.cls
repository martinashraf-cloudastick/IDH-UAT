public with sharing class VisitOtpService {
    private static final Integer OTP_LENGTH = 6;
    private static final Integer DEFAULT_EXPIRY_MINUTES = 10;
    private static final Decimal DEFAULT_GEOFENCE_RADIUS_KM = 0.5;
    private static final Decimal MILES_TO_KM = 1.609344;
    private static final String DEFAULT_MESSAGE_TEMPLATE =
        'Your IDH visit verification code is {0}. Valid for {1} minutes.';

    public class CheckInConfig {
        public Boolean otpEnabled;
        public Boolean geofenceEnabled;
        public Decimal geofenceRadiusKm;
        public Decimal geofenceToleranceKm;
        public Integer expiryMinutes;
        public String messageTemplate;
        public String namedCredential;
        public String authEndpointPath;
        public String endpointPath;
        public Boolean testMode;
        public Integer companyId;
        public Integer channelId;
        public String smsLang;
        public String callerSource;
        public String callerSourceKey;
        public String callerUserName;
        public String authUsername;
        public String authPassword;
    }

    public class GeofenceResult {
        @AuraEnabled public Boolean allowed;
        @AuraEnabled public Boolean otpEnabled;
        @AuraEnabled public String message;
        @AuraEnabled public Decimal distanceMi;
        @AuraEnabled public Decimal distanceKm;
        @AuraEnabled public Decimal effectiveRadiusKm;
    }

    public class OtpResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public Boolean otpVerified;
        @AuraEnabled public Boolean otpSkipped;
        @AuraEnabled public String message;
        @AuraEnabled public String phoneUsed;
        @AuraEnabled public String stubOtp;
    }

    public static CheckInConfig getConfig() {
        CheckInConfig config = buildDefaultConfig();
        applyCustomSettings(config, Visit_Verification_Settings__c.getOrgDefaults());
        return config;
    }

    @TestVisible
    private static CheckInConfig buildDefaultConfig() {
        CheckInConfig config = new CheckInConfig();
        config.otpEnabled = true;
        config.geofenceEnabled = true;
        config.geofenceRadiusKm = DEFAULT_GEOFENCE_RADIUS_KM;
        config.geofenceToleranceKm = 0;
        config.expiryMinutes = DEFAULT_EXPIRY_MINUTES;
        config.messageTemplate = DEFAULT_MESSAGE_TEMPLATE;
        config.authEndpointPath = '/Api/v2/Auth/Callerlogin';
        config.endpointPath = '/Api/V2/Common/SendSMS';
        config.testMode = true;
        config.companyId = 10;
        config.channelId = 1;
        config.smsLang = 'ar';
        config.callerSource = 'Salesforce';
        config.callerUserName = 'Salesforce';
        return config;
    }

    @TestVisible
    private static void applyCustomSettings(
        CheckInConfig config,
        Visit_Verification_Settings__c settings
    ) {
        if (settings == null) {
            return;
        }

        if (settings.Otp_Enabled__c != null) {
            config.otpEnabled = settings.Otp_Enabled__c;
        }
        if (settings.Geofence_Enabled__c != null) {
            config.geofenceEnabled = settings.Geofence_Enabled__c;
        }
        if (settings.Geofence_Radius_km__c != null) {
            config.geofenceRadiusKm = settings.Geofence_Radius_km__c;
        }
        if (settings.Geofence_Tolerance_km__c != null) {
            config.geofenceToleranceKm = settings.Geofence_Tolerance_km__c;
        }
        if (settings.Otp_Ttl_Minutes__c != null) {
            config.expiryMinutes = Integer.valueOf(settings.Otp_Ttl_Minutes__c.intValue());
        }
        if (String.isNotBlank(settings.Message_Template__c)) {
            config.messageTemplate = settings.Message_Template__c;
        }
        if (String.isNotBlank(settings.Named_Credential__c)) {
            config.namedCredential = settings.Named_Credential__c;
        }
        if (String.isNotBlank(settings.Auth_Endpoint_Path__c)) {
            config.authEndpointPath = settings.Auth_Endpoint_Path__c;
        }
        if (String.isNotBlank(settings.SMS_Endpoint_Path__c)) {
            config.endpointPath = settings.SMS_Endpoint_Path__c;
        }
        if (settings.Test_Mode__c != null) {
            config.testMode = settings.Test_Mode__c;
        }
        if (settings.Company_Id__c != null) {
            config.companyId = Integer.valueOf(settings.Company_Id__c.intValue());
        }
        if (settings.Channel_Id__c != null) {
            config.channelId = Integer.valueOf(settings.Channel_Id__c.intValue());
        }
        if (String.isNotBlank(settings.SMS_Lang__c)) {
            config.smsLang = settings.SMS_Lang__c;
        }
        if (String.isNotBlank(settings.Caller_Source__c)) {
            config.callerSource = settings.Caller_Source__c;
        }
        if (String.isNotBlank(settings.Caller_Source_Key__c)) {
            config.callerSourceKey = settings.Caller_Source_Key__c;
        }
        if (String.isNotBlank(settings.Caller_User_Name__c)) {
            config.callerUserName = settings.Caller_User_Name__c;
        }
        if (String.isNotBlank(settings.Auth_Username__c)) {
            config.authUsername = settings.Auth_Username__c;
        }
        if (String.isNotBlank(settings.Auth_Password__c)) {
            config.authPassword = settings.Auth_Password__c;
        }
    }

    public static GeofenceResult evaluateGeofence(Id visitId, Decimal distanceMi) {
        return evaluateGeofence(visitId, distanceMi, null, null);
    }

    public static GeofenceResult evaluateGeofence(
        Id visitId,
        Decimal distanceMi,
        Decimal userLatitude,
        Decimal userLongitude
    ) {
        CheckInConfig config = getConfig();
        GeofenceResult result = new GeofenceResult();
        result.otpEnabled = config.otpEnabled;
        result.allowed = true;
        result.message = '';

        Visit__c visit = [
            SELECT Id, Geofence_Bypass__c,
                   Account__r.ShippingLatitude, Account__r.ShippingLongitude
            FROM Visit__c
            WHERE Id = :visitId
            LIMIT 1
        ];

        Decimal baseRadiusKm = config.geofenceRadiusKm != null ? config.geofenceRadiusKm : 0;
        Decimal toleranceKm = config.geofenceToleranceKm != null ? config.geofenceToleranceKm : 0;
        result.effectiveRadiusKm = baseRadiusKm + toleranceKm;

        if (distanceMi == null && userLatitude != null && userLongitude != null) {
            Decimal accountLat = visit.Account__r == null ? null : visit.Account__r.ShippingLatitude;
            Decimal accountLon = visit.Account__r == null ? null : visit.Account__r.ShippingLongitude;
            if (accountLat != null && accountLon != null) {
                Location userLocation = Location.newInstance(userLatitude, userLongitude);
                Location accountLocation = Location.newInstance(accountLat, accountLon);
                distanceMi = Location.getDistance(userLocation, accountLocation, 'mi');
            }
        }

        if (distanceMi != null) {
            result.distanceMi = distanceMi;
            result.distanceKm = distanceMi * MILES_TO_KM;
        }

        Boolean geofenceOn = config.geofenceEnabled == true && baseRadiusKm > 0;
        if (!geofenceOn) {
            result.message = 'Geofence disabled.';
            return result;
        }
        if (visit.Geofence_Bypass__c == true) {
            result.message = 'Geofence bypassed for this visit.';
            return result;
        }

        if (distanceMi == null) {
            if (userLatitude == null || userLongitude == null) {
                result.allowed = false;
                result.message = 'Unable to retrieve location. Please enable location services.';
                return result;
            }
            result.message = 'Account location unavailable. Continuing check-in.';
            return result;
        }

        if (result.distanceKm > result.effectiveRadiusKm) {
            result.allowed = false;
            result.message = 'You are outside the allowed check-in radius ('
                + String.valueOf(result.effectiveRadiusKm.setScale(3))
                + ' km). Current distance: '
                + String.valueOf(result.distanceKm.setScale(3))
                + ' km.';
            return result;
        }

        result.message = 'Within allowed check-in radius.';
        return result;
    }

    public static OtpResult sendOtp(Id visitId, String phoneOverride) {
        OtpResult result = new OtpResult();
        result.success = false;
        result.otpVerified = false;
        result.otpSkipped = false;

        CheckInConfig config = getConfig();
        if (!config.otpEnabled) {
            result.success = true;
            result.otpSkipped = true;
            result.message = 'OTP verification is disabled.';
            return result;
        }

        Visit__c visit = queryVisit(visitId);
        String phoneNumber = resolvePhone(visit, phoneOverride);
        if (String.isBlank(phoneNumber)) {
            result.message = 'Doctor mobile number is required to send OTP.';
            return result;
        }

        String otpCode = generateOtpCode();
        Datetime expiresAt = System.now().addMinutes(config.expiryMinutes);
        String message = String.format(
            config.messageTemplate,
            new List<String>{ otpCode, String.valueOf(config.expiryMinutes) }
        );

        VisitSmsClient.SendRequest smsRequest = new VisitSmsClient.SendRequest();
        smsRequest.phoneNumber = phoneNumber;
        smsRequest.message = message;
        smsRequest.visitId = visitId;
        smsRequest.visitNumber = visit.Name;
        VisitSmsClient.sendSms(config, smsRequest);

        update new Visit__c(
            Id = visitId,
            Doctor_mobile_number__c = phoneNumber,
            OTP_Code__c = otpCode,
            OTP_Expires_At__c = expiresAt
        );

        result.success = true;
        result.phoneUsed = phoneNumber;
        result.message = 'OTP sent to ' + phoneNumber + '.';
        if (config.testMode == true) {
            result.stubOtp = otpCode;
            result.message += ' (Test mode — use code shown on screen.)';
        }
        return result;
    }

    public static OtpResult validateOtp(Id visitId, String enteredOtp) {
        OtpResult result = new OtpResult();
        result.success = false;
        result.otpVerified = false;
        result.otpSkipped = false;

        CheckInConfig config = getConfig();
        if (!config.otpEnabled) {
            result.success = true;
            result.otpSkipped = true;
            result.otpVerified = true;
            result.message = 'OTP verification is disabled.';
            return result;
        }

        Visit__c visit = queryVisit(visitId);

        if (String.isBlank(enteredOtp)) {
            markFaultyVisit(visitId, null);
            result.message = 'OTP code is required.';
            return result;
        }
        if (String.isBlank(visit.OTP_Code__c) || visit.OTP_Expires_At__c == null) {
            if (visit.FaultyVisit__c != true) {
                result.success = true;
                result.otpVerified = true;
                result.message = 'OTP already verified.';
                return result;
            }
            markFaultyVisit(visitId, null);
            result.message = 'No OTP has been sent for this visit. Please send OTP first.';
            return result;
        }
        if (System.now() > visit.OTP_Expires_At__c) {
            clearOtp(visitId);
            markFaultyVisit(visitId, null);
            result.message = 'OTP has expired. Visit marked as faulty.';
            return result;
        }
        if (visit.OTP_Code__c != enteredOtp.trim()) {
            markFaultyVisit(visitId, null);
            result.message = 'Invalid OTP. Visit marked as faulty.';
            return result;
        }

        update new Visit__c(
            Id = visitId,
            OTP_Code__c = null,
            OTP_Expires_At__c = null,
            FaultyVisit__c = false
        );

        result.success = true;
        result.otpVerified = true;
        result.message = 'OTP verified successfully.';
        return result;
    }

    public static void markFaultyVisit(Id visitId, String phoneNumber) {
        Visit__c visitUpdate = new Visit__c(
            Id = visitId,
            FaultyVisit__c = true,
            OTP_Code__c = null,
            OTP_Expires_At__c = null
        );
        String normalized = normalizePhone(phoneNumber);
        if (String.isNotBlank(normalized)) {
            visitUpdate.Doctor_mobile_number__c = normalized;
        }
        update visitUpdate;
    }

    @TestVisible
    private static Visit__c queryVisit(Id visitId) {
        return [
            SELECT Id, Name, Doctor_mobile_number__c, OTP_Code__c, OTP_Expires_At__c, FaultyVisit__c,
                   Account__r.Mobile__c, Account__r.Phone
            FROM Visit__c
            WHERE Id = :visitId
            LIMIT 1
        ];
    }

    @TestVisible
    private static String resolvePhone(Visit__c visit, String phoneOverride) {
        if (String.isNotBlank(phoneOverride)) {
            return normalizePhone(phoneOverride);
        }
        if (String.isNotBlank(visit.Doctor_mobile_number__c)) {
            return normalizePhone(visit.Doctor_mobile_number__c);
        }
        if (visit.Account__r != null && String.isNotBlank(visit.Account__r.Mobile__c)) {
            return normalizePhone(visit.Account__r.Mobile__c);
        }
        if (visit.Account__r != null && String.isNotBlank(visit.Account__r.Phone)) {
            return normalizePhone(visit.Account__r.Phone);
        }
        return '';
    }

    @TestVisible
    private static String normalizePhone(String phoneNumber) {
        if (String.isBlank(phoneNumber)) {
            return '';
        }
        return phoneNumber.replaceAll('[^0-9+]', '').trim();
    }

    @TestVisible
    private static String generateOtpCode() {
        Integer otpValue = Math.mod(
            Math.abs(Crypto.getRandomInteger()),
            Integer.valueOf(Math.pow(10, OTP_LENGTH).intValue())
        );
        return String.valueOf(otpValue).leftPad(OTP_LENGTH, '0');
    }

    @TestVisible
    private static void clearOtp(Id visitId) {
        update new Visit__c(
            Id = visitId,
            OTP_Code__c = null,
            OTP_Expires_At__c = null
        );
    }
}