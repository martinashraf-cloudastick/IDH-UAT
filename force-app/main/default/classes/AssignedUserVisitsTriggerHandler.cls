public class AssignedUserVisitsTriggerHandler {

    public static void isAfterInsert(
        List<Assigned_User_Visits__c> newRecords
    ) {
        AssignedUserVisitsSharingHelper.giveAccess(newRecords);
        if (!AssignedUserVisitsSyncService.isBulkSyncActive()) {
            applyVisitAssignmentSideEffects(newRecords);
        }
    }

    public static void isAfterUpdate(
        List<Assigned_User_Visits__c> newRecords
    ) {
        AssignedUserVisitsSharingHelper.giveAccess(newRecords);
        List<Assigned_User_Visits__c> shareRelevant = filterShareRelevantChanges(newRecords);
        revokeAccountSharesForChangedAssignments(shareRelevant);
        if (!AssignedUserVisitsSyncService.isBulkSyncActive()) {
            applyVisitAssignmentSideEffects(shareRelevant);
        }
    }

    public static void isAfterDelete(
        List<Assigned_User_Visits__c> oldRecords
    ) {
        revokeAccountSharesForAssignments(oldRecords);
    }

    private static void applyVisitAssignmentSideEffects(
        List<Assigned_User_Visits__c> rows
    ) {
        if (rows == null || rows.isEmpty()) {
            return;
        }
        AssignedUserHelperclass.giveAccountAccessFromVisitAssignments(rows);
        VisitHelperClass.giveVisitAccessFromAssignedUserVisits(rows);
    }

    private static List<Assigned_User_Visits__c> filterShareRelevantChanges(
        List<Assigned_User_Visits__c> newRecords
    ) {
        if (newRecords == null || newRecords.isEmpty()) {
            return new List<Assigned_User_Visits__c>();
        }
        if (!Trigger.isExecuting || !Trigger.isUpdate || Trigger.oldMap == null) {
            return newRecords;
        }
        List<Assigned_User_Visits__c> filtered = new List<Assigned_User_Visits__c>();
        for (Assigned_User_Visits__c auv : newRecords) {
            Assigned_User_Visits__c old = (Assigned_User_Visits__c) Trigger.oldMap.get(auv.Id);
            if (old == null) {
                continue;
            }
            if (auv.User__c != old.User__c
                || auv.Account__c != old.Account__c
                || auv.Status__c != old.Status__c) {
                filtered.add(auv);
            }
        }
        return filtered;
    }

    private static void revokeAccountSharesForChangedAssignments(
        List<Assigned_User_Visits__c> newRecords
    ) {
        if (newRecords == null || newRecords.isEmpty()) {
            return;
        }
        Set<Id> accountIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : newRecords) {
            Assigned_User_Visits__c old = (Trigger.isExecuting && Trigger.oldMap != null)
                ? (Assigned_User_Visits__c) Trigger.oldMap.get(auv.Id)
                : null;
            if (old != null) {
                if (old.Account__c != null) {
                    accountIds.add(old.Account__c);
                }
                if (old.User__c != null) {
                    userIds.add(old.User__c);
                }
            }
            if (auv.Account__c != null) {
                accountIds.add(auv.Account__c);
            }
            if (auv.User__c != null) {
                userIds.add(auv.User__c);
            }
        }
        AssignedUserHelperclass.revokeStaleManualAccountShares(accountIds, userIds);
    }

    private static void revokeAccountSharesForAssignments(
        List<Assigned_User_Visits__c> records
    ) {
        if (records == null || records.isEmpty()) {
            return;
        }
        Set<Id> accountIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : records) {
            if (auv.Account__c != null) {
                accountIds.add(auv.Account__c);
            }
            if (auv.User__c != null) {
                userIds.add(auv.User__c);
            }
        }
        AssignedUserHelperclass.revokeStaleManualAccountShares(accountIds, userIds);
    }
}