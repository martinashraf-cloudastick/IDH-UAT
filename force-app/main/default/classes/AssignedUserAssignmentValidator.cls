/**
 * Builds TF_uniqueKey__c from Account/User External_Id__c (not Clean Region).
 * One-user-per-account-per-Title rules apply only on Assigned_User_Visits__c (AU Manager).
 */
public without sharing class AssignedUserAssignmentValidator {

    public static void validateBeforeSave(
        List<Assigned_User__c> records,
        Map<Id, Assigned_User__c> oldMap
    ) {
        if (records == null || records.isEmpty()) {
            return;
        }
        populateUniqueKeysFromExternalIds(records);
    }

  /**
   * Returns rows that fail validation (for batch upload). Valid rows are returned in validOut.
   */
    public static List<String> validateBatchScope(
        List<Assigned_User__c> scope,
        List<Assigned_User__c> validOut
    ) {
        if (validOut == null) {
            validOut = new List<Assigned_User__c>();
        }
        if (scope == null || scope.isEmpty()) {
            return new List<String>();
        }
        populateUniqueKeysFromExternalIds(scope);
        validOut.addAll(scope);
        return new List<String>();
    }

    public static Boolean isAccountExternalIdCleanRegionOnly(
        String accountExternalId,
        Map<String, Id> accountsByExternalId,
        Set<String> cleanRegionOnlyValues
    ) {
        if (String.isBlank(accountExternalId) || accountsByExternalId == null) {
            return false;
        }
        if (accountsByExternalId.containsKey(accountExternalId)) {
            return false;
        }
        return cleanRegionOnlyValues != null && cleanRegionOnlyValues.contains(accountExternalId);
    }

    private static void populateUniqueKeysFromExternalIds(List<Assigned_User__c> records) {
        Set<Id> accountIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (Assigned_User__c au : records) {
            if (au.Account__c != null) {
                accountIds.add(au.Account__c);
            }
            if (au.User__c != null) {
                userIds.add(au.User__c);
            }
        }
        Map<Id, Account> accounts = accountIds.isEmpty()
            ? new Map<Id, Account>()
            : new Map<Id, Account>([
                SELECT Id, External_Id__c FROM Account WHERE Id IN :accountIds
            ]);
        Map<Id, User> users = userIds.isEmpty()
            ? new Map<Id, User>()
            : new Map<Id, User>([
                SELECT Id, External_Id__c FROM User WHERE Id IN :userIds
            ]);

        for (Assigned_User__c au : records) {
            Account acc = accounts.get(au.Account__c);
            User usr = users.get(au.User__c);
            if (acc == null || usr == null || String.isBlank(au.Type__c)) {
                continue;
            }
            if (String.isBlank(acc.External_Id__c) || String.isBlank(usr.External_Id__c)) {
                au.TF_uniqueKey__c = au.Account__c + '-' + au.User__c + '-' + au.Type__c;
                continue;
            }
            au.TF_uniqueKey__c =
                acc.External_Id__c + '|' + usr.External_Id__c + '|' + au.Type__c;
        }
    }

    /**
     * @deprecated No longer enforced on Assigned_User__c; retained for packaged callers.
     */
    public static Boolean hasActiveTitleConflict(
        Id accountId,
        Id proposingUserId,
        String typeValue
    ) {
        return false;
    }

    public static String commissionTypeForUser(User targetUser) {
        if (targetUser == null) {
            return null;
        }
        String profileName = targetUser.Profile != null
            ? targetUser.Profile.Name
            : null;
        if (String.isBlank(profileName)) {
            return null;
        }
        for (Schema.PicklistEntry entry : Assigned_User__c.Type__c.getDescribe()
            .getPicklistValues()) {
            if (entry.isActive() && entry.getValue() == profileName) {
                return profileName;
            }
        }
        return profileName;
    }

    public static String accountTypeCompositeKey(Id accountId, String typeValue) {
        return String.valueOf(accountId) + '::' + typeValue;
    }
}