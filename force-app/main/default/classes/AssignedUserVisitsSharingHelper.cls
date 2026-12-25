/**
 * Manual sharing for Assigned_User_Visits__c (AU-for Visits) — same manager chain as commission AU records.
 */
public without sharing class AssignedUserVisitsSharingHelper {

    public static void deleteManualShares(List<Assigned_User_Visits__c> rows) {
        Set<Id> parentIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : rows) {
            if (auv.Id != null) {
                parentIds.add(auv.Id);
            }
        }
        if (parentIds.isEmpty()) {
            return;
        }
        List<Assigned_User_Visits__Share> toDelete = [
            SELECT Id
            FROM Assigned_User_Visits__Share
            WHERE ParentId IN :parentIds
            AND RowCause = :Schema.Assigned_User_Visits__Share.RowCause.Manual
        ];
        if (!toDelete.isEmpty()) {
            Database.delete(toDelete, false);
        }
    }

    public static void giveAccess(List<Assigned_User_Visits__c> newList) {
        if (newList == null || newList.isEmpty()) {
            return;
        }

        if (Trigger.isExecuting && Trigger.isUpdate && Trigger.oldMap != null) {
            List<Assigned_User_Visits__c> filtered = new List<Assigned_User_Visits__c>();
            for (Assigned_User_Visits__c auv : newList) {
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
            if (filtered.isEmpty()) {
                return;
            }
            newList = filtered;
        }

        Set<Id> userIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : newList) {
            if (auv.User__c != null) {
                userIds.add(auv.User__c);
            }
        }
        if (userIds.isEmpty()) {
            return;
        }

        Set<Id> rowIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : newList) {
            if (auv.Id != null) {
                rowIds.add(auv.Id);
            }
        }
        if (!rowIds.isEmpty()) {
            newList = [
                SELECT Id, User__c, Account__c, Account__r.AccountType__c, Status__c
                FROM Assigned_User_Visits__c
                WHERE Id IN :rowIds
            ];
        }

        Map<Id, User> allUsersMap = AssignedUserHelperclass.fetchManagerChainUsers(userIds);
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : allUsersMap.values()) {
            if (u.IsActive == true) {
                activeUserIds.add(u.Id);
            }
        }
        Map<Id, Id> userToManagerGroupIdMap = new Map<Id, Id>();
        if (!allUsersMap.isEmpty()) {
            for (Group g : [
                SELECT Id, RelatedId
                FROM Group
                WHERE Type = 'Manager' AND RelatedId IN :allUsersMap.keySet()
            ]) {
                userToManagerGroupIdMap.put(g.RelatedId, g.Id);
            }
        }

        Map<String, Assigned_User_Visits__Share> byKey = new Map<String, Assigned_User_Visits__Share>();
        for (Assigned_User_Visits__c auv : newList) {
            if (auv.Status__c == 'Inactive') {
                continue;
            }
            User assignedUser = allUsersMap.get(auv.User__c);
            if (assignedUser == null) {
                continue;
            }
            String accountType = (auv.Account__r != null) ? auv.Account__r.AccountType__c : null;
            Set<Id> granteeIds = new Set<Id>();
            AssignedUserHelperclass.collectManagerGroupGrantees(
                assignedUser.Id,
                accountType,
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
            Set<Id> filteredGrantees = AssignedUserHelperclass.filterActiveGrantees(
                granteeIds,
                activeUserIds
            );
            for (Id granteeId : filteredGrantees) {
                String key = auv.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    Assigned_User_Visits__Share s = new Assigned_User_Visits__Share();
                    s.ParentId = auv.Id;
                    s.UserOrGroupId = granteeId;
                    s.AccessLevel = 'Read';
                    s.RowCause = Schema.Assigned_User_Visits__Share.RowCause.Manual;
                    byKey.put(key, s);
                }
            }
        }
        if (!byKey.isEmpty()) {
            Database.insert(byKey.values(), false);
        }
    }
}