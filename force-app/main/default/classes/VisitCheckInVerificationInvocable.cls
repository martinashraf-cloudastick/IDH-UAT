public with sharing class VisitCheckInVerificationInvocable {
    public static final String ACTION_EVALUATE_GEOFENCE = 'EVALUATE_GEOFENCE';
    public static final String ACTION_SEND_OTP = 'SEND_OTP';
    public static final String ACTION_VALIDATE_OTP = 'VALIDATE_OTP';

    public class Request {
        @InvocableVariable(required=true label='Action')
        public String actionName;

        @InvocableVariable(required=true label='Visit Id')
        public Id visitId;

        @InvocableVariable(label='Distance from Calc (mi)')
        public Decimal distanceMi;

        @InvocableVariable(label='User Latitude')
        public Decimal userLatitude;

        @InvocableVariable(label='User Longitude')
        public Decimal userLongitude;

        @InvocableVariable(label='Phone Override')
        public String phoneOverride;

        @InvocableVariable(label='Entered OTP')
        public String enteredOtp;
    }

    public class Response {
        @InvocableVariable(label='Allowed')
        public Boolean allowed;

        @InvocableVariable(label='Otp Enabled')
        public Boolean otpEnabled;

        @InvocableVariable(label='Success')
        public Boolean success;

        @InvocableVariable(label='Otp Verified')
        public Boolean otpVerified;

        @InvocableVariable(label='Otp Skipped')
        public Boolean otpSkipped;

        @InvocableVariable(label='Message')
        public String message;

        @InvocableVariable(label='Phone Used')
        public String phoneUsed;

        @InvocableVariable(label='Stub OTP (UAT only)')
        public String stubOtp;

        @InvocableVariable(label='Distance (km)')
        public Decimal distanceKm;

        @InvocableVariable(label='Distance (mi)')
        public Decimal distanceMi;

        @InvocableVariable(label='Effective Radius (km)')
        public Decimal effectiveRadiusKm;
    }

    @InvocableMethod(
        label='Visit Check-In Verification'
        description='Evaluate geofence or send/validate SMS OTP during visit check-in.'
    )
    public static List<Response> invoke(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }

        for (Request request : requests) {
            Response response = new Response();
            response.allowed = true;
            response.success = true;
            response.otpVerified = false;
            response.otpSkipped = false;
            response.otpEnabled = false;
            response.message = '';

            if (request == null || request.visitId == null || String.isBlank(request.actionName)) {
                response.success = false;
                response.allowed = false;
                response.message = 'Visit Id and Action are required.';
                responses.add(response);
                continue;
            }

            String actionName = request.actionName.trim().toUpperCase();
            if (actionName == ACTION_EVALUATE_GEOFENCE) {
                VisitOtpService.GeofenceResult geo = VisitOtpService.evaluateGeofence(
                    request.visitId,
                    request.distanceMi,
                    request.userLatitude,
                    request.userLongitude
                );
                response.allowed = geo.allowed;
                response.otpEnabled = geo.otpEnabled;
                response.message = geo.message;
                response.distanceMi = geo.distanceMi;
                response.distanceKm = geo.distanceKm;
                response.effectiveRadiusKm = geo.effectiveRadiusKm;
                response.success = true;
            } else if (actionName == ACTION_SEND_OTP) {
                VisitOtpService.OtpResult otp = VisitOtpService.sendOtp(
                    request.visitId,
                    request.phoneOverride
                );
                response.success = otp.success;
                response.otpVerified = otp.otpVerified;
                response.otpSkipped = otp.otpSkipped;
                response.message = otp.message;
                response.phoneUsed = otp.phoneUsed;
                response.stubOtp = otp.stubOtp;
                response.otpEnabled = VisitOtpService.getConfig().otpEnabled;
                response.allowed = true;
            } else if (actionName == ACTION_VALIDATE_OTP) {
                VisitOtpService.OtpResult otp = VisitOtpService.validateOtp(
                    request.visitId,
                    request.enteredOtp
                );
                response.success = otp.success;
                response.otpVerified = otp.otpVerified;
                response.otpSkipped = otp.otpSkipped;
                response.message = otp.message;
                response.otpEnabled = VisitOtpService.getConfig().otpEnabled;
                response.allowed = true;
            } else {
                response.success = false;
                response.allowed = false;
                response.message = 'Unknown action: ' + request.actionName;
            }

            responses.add(response);
        }

        return responses;
    }
}