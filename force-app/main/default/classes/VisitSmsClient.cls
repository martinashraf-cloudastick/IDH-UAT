public with sharing class VisitSmsClient {
    public class VisitSmsException extends Exception {}

    public class SendRequest {
        public String phoneNumber;
        public String message;
        public Id visitId;
        public String visitNumber;
    }

    public static void sendSms(VisitOtpService.CheckInConfig config, SendRequest request) {
        if (config == null || request == null) {
            throw new VisitSmsException('SMS configuration is missing.');
        }

        if (config.testMode == true) {
            System.debug(
                LoggingLevel.INFO,
                'Visit OTP SMS (test mode) to ' + request.phoneNumber + ': ' + request.message
            );
            return;
        }

        validateConfig(config);

        String token = authenticate(config);
        postSms(config, token, request);
    }

    @TestVisible
    private static void validateConfig(VisitOtpService.CheckInConfig config) {
        if (String.isBlank(config.namedCredential)) {
            throw new VisitSmsException('SMS Named Credential is not configured.');
        }
        if (String.isBlank(config.authUsername) || String.isBlank(config.authPassword)) {
            throw new VisitSmsException('SMS authentication credentials are not configured.');
        }
        if (String.isBlank(config.callerSourceKey)) {
            throw new VisitSmsException('SMS Caller Source Key is not configured.');
        }
    }

    @TestVisible
    private static String authenticate(VisitOtpService.CheckInConfig config) {
        HttpRequest request = new HttpRequest();
        request.setMethod('POST');
        request.setEndpoint(resolveEndpoint(config, config.authEndpointPath));
        request.setHeader('Content-Type', 'application/json');
        applyCallerHeaders(request, config);
        request.setTimeout(20000);
        request.setBody(JSON.serialize(new Map<String, Object>{
            'username' => config.authUsername,
            'password' => config.authPassword,
            'companyID' => config.companyId
        }));

        HttpResponse response = new Http().send(request);
        if (response.getStatusCode() < 200 || response.getStatusCode() >= 300) {
            throw new VisitSmsException(
                'Unable to authenticate with SMS service. ' + summarizeResponse(response)
            );
        }

        String token = extractToken(response.getBody());
        if (String.isBlank(token)) {
            throw new VisitSmsException('SMS authentication did not return a token.');
        }
        return token;
    }

    @TestVisible
    private static void postSms(
        VisitOtpService.CheckInConfig config,
        String token,
        SendRequest sendRequest
    ) {
        HttpRequest request = new HttpRequest();
        request.setMethod('POST');
        request.setEndpoint(resolveEndpoint(config, config.endpointPath));
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Authorization', 'Bearer ' + token);
        applyCallerHeaders(request, config);
        request.setTimeout(20000);
        request.setBody(JSON.serialize(new Map<String, Object>{
            'channelId' => config.channelId,
            'companyId' => config.companyId,
            'lang' => config.smsLang,
            'mobileNumber' => sendRequest.phoneNumber,
            'message' => sendRequest.message,
            'visitId' => sendRequest.visitId != null ? String.valueOf(sendRequest.visitId) : '0',
            'visitNumber' => String.isNotBlank(sendRequest.visitNumber) ? sendRequest.visitNumber : '1'
        }));

        HttpResponse response = new Http().send(request);
        if (response.getStatusCode() < 200 || response.getStatusCode() >= 300) {
            throw new VisitSmsException(
                'Unable to send OTP SMS. ' + summarizeResponse(response)
            );
        }
    }

    @TestVisible
    private static void applyCallerHeaders(HttpRequest request, VisitOtpService.CheckInConfig config) {
        request.setHeader('CallerSource', config.callerSource);
        request.setHeader('CallerSourceKey', config.callerSourceKey);
        request.setHeader('CallerUserName', config.callerUserName);
    }

    @TestVisible
    private static String resolveEndpoint(VisitOtpService.CheckInConfig config, String path) {
        String normalizedPath = String.isBlank(path) ? '' : path.trim();
        if (!normalizedPath.startsWith('/')) {
            normalizedPath = '/' + normalizedPath;
        }
        return 'callout:' + config.namedCredential + normalizedPath;
    }

    @TestVisible
    private static String extractToken(String responseBody) {
        if (String.isBlank(responseBody)) {
            return null;
        }

        Object parsed = JSON.deserializeUntyped(responseBody);
        if (!(parsed instanceof Map<String, Object>)) {
            return null;
        }

        Map<String, Object> body = (Map<String, Object>) parsed;
        for (String key : new List<String>{ 'token', 'Token', 'access_token', 'accessToken' }) {
            Object value = body.get(key);
            if (value != null && String.isNotBlank(String.valueOf(value))) {
                return String.valueOf(value);
            }
        }
        return null;
    }

    @TestVisible
    private static String summarizeResponse(HttpResponse response) {
        String body = response.getBody();
        if (String.isBlank(body)) {
            return 'Status ' + response.getStatusCode() + ' ' + response.getStatus();
        }
        return 'Status ' + response.getStatusCode() + ': ' + body.left(255);
    }
}
