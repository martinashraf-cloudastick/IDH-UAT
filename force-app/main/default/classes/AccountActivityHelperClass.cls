/**
 * Manual sharing for Account_Activity__c using the same manager hierarchy rules
 * as accounts, visits, and Assigned_User__c (AssignedUserHelperclass).
 */
public without sharing class AccountActivityHelperClass {

    public static void deleteManualAccountActivityShares(List<Account_Activity__c> records) {
        Set<Id> parentIds = new Set<Id>();
        for (Account_Activity__c aa : records) {
            if (aa.Id != null) {
                parentIds.add(aa.Id);
            }
        }
        if (parentIds.isEmpty()) {
            return;
        }

        List<Account_Activity__Share> sharesToDelete = [
            SELECT Id
            FROM Account_Activity__Share
            WHERE ParentId IN :parentIds
            AND RowCause = :Schema.Account_Activity__Share.RowCause.Manual
        ];
        if (!sharesToDelete.isEmpty()) {
            Database.delete(sharesToDelete, false);
        }
    }

    public static void giveAccountActivityAccess(List<Account_Activity__c> records) {
        giveAccountActivityAccess(records, null);
    }

    public static void giveAccountActivityAccess(
        List<Account_Activity__c> records,
        Map<Id, Account_Activity__c> oldMap
    ) {
        if (records == null || records.isEmpty()) {
            return;
        }

        Set<Id> ownerIds = new Set<Id>();
        List<Account_Activity__c> work = new List<Account_Activity__c>();
        for (Account_Activity__c aa : records) {
            if (aa.OwnerId == null) {
                continue;
            }
            Account_Activity__c prior = oldMap != null ? oldMap.get(aa.Id) : null;
            if (prior == null || aa.OwnerId != prior.OwnerId) {
                ownerIds.add(aa.OwnerId);
                work.add(aa);
            }
        }
        if (work.isEmpty()) {
            return;
        }

        Map<Id, User> allUsersMap = AssignedUserHelperclass.fetchManagerChainUsers(ownerIds);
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

        Map<String, Account_Activity__Share> byKey = new Map<String, Account_Activity__Share>();
        for (Account_Activity__c aa : work) {
            User owner = allUsersMap.get(aa.OwnerId);
            if (owner == null) {
                continue;
            }
            String accountType = (aa.Account__r != null) ? aa.Account__r.AccountType__c : null;

            Set<Id> granteeIds = new Set<Id>();
            AssignedUserHelperclass.collectManagerGroupGrantees(
                owner.Id,
                accountType,
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );

            for (Id granteeId : AssignedUserHelperclass.filterActiveGrantees(granteeIds, activeUserIds)) {
                String key = aa.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    byKey.put(key, createShare(aa.Id, granteeId));
                }
            }
        }

        if (!byKey.isEmpty()) {
            Database.insert(byKey.values(), false);
        }
    }

    private static Account_Activity__Share createShare(Id parentId, Id userOrGroupId) {
        return new Account_Activity__Share(
            ParentId = parentId,
            UserOrGroupId = userOrGroupId,
            AccessLevel = 'Read',
            RowCause = Schema.Account_Activity__Share.RowCause.Manual
        );
    }
}
