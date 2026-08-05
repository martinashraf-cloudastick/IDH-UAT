public with sharing class VisitOtpController {
    @AuraEnabled(cacheable=true)
    public static String getDefaultPhone(Id visitId) {
        if (visitId == null) {
            return '';
        }

        try {
            List<Visit__c> visits = [
                SELECT Id, Doctor_mobile_number__c, Account__r.Mobile__c, Account__r.Phone
                FROM Visit__c
                WHERE Id = :visitId
                LIMIT 1
            ];
            visits = (List<Visit__c>) Security.stripInaccessible(
                AccessType.READABLE,
                visits
            ).getRecords();
            if (visits.isEmpty()) {
                return '';
            }

            Visit__c visit = visits[0];
            if (visit.Account__r != null && String.isNotBlank(visit.Account__r.Mobile__c)) {
                return visit.Account__r.Mobile__c.trim();
            }
            if (String.isNotBlank(visit.Doctor_mobile_number__c)) {
                return visit.Doctor_mobile_number__c.trim();
            }
            if (visit.Account__r != null && String.isNotBlank(visit.Account__r.Phone)) {
                return visit.Account__r.Phone.trim();
            }
            return '';
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static VisitOtpService.OtpResult sendOtp(Id visitId, String phoneNumber) {
        try {
            return VisitOtpService.sendOtp(visitId, phoneNumber);
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static VisitOtpService.OtpResult validateOtp(Id visitId, String otpCode) {
        try {
            return VisitOtpService.validateOtp(visitId, otpCode);
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static VisitOtpService.GeofenceResult evaluateGeofenceForCheckIn(
        Id visitId,
        Decimal userLatitude,
        Decimal userLongitude
    ) {
        try {
            return VisitOtpService.evaluateGeofence(
                visitId,
                null,
                userLatitude,
                userLongitude
            );
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static void markFaultyVisit(Id visitId, String phoneNumber) {
        try {
            VisitOtpService.markFaultyVisit(visitId, phoneNumber);
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }
}
