/**
 * @description Trigger entry points for the director Category sharing rule.
 * Kept separate from the existing object triggers so their logic is untouched.
 */
public without sharing class DirectorCategorySharingTriggerHandler {

    /** @description Set to true to skip director sharing work (for example in data migrations). */
    public static Boolean bypass = false;

    /** Account after update: Category changed, so re-sync related records asynchronously. */
    public static void handleAccountUpdate(List<Account> newList, Map<Id, Account> oldMap) {
        if (bypass || newList == null) {
            return;
        }
        Set<Id> changed = new Set<Id>();
        for (Account acc : newList) {
            Account old = oldMap == null ? null : oldMap.get(acc.Id);
            if (old != null && acc.Category__c != old.Category__c) {
                changed.add(acc.Id);
            }
        }
        DirectorCategorySharingQueueable.run(changed);
    }

    /**
     * Covered object after insert / after update: share new records, and re-sync records
     * whose Account (or own Category, for Account and Lead) changed. The platform drops
     * manual shares on owner change, so for Manual-share objects (Account, Opportunity,
     * Lead) an owner change also re-syncs.
     */
    public static void handleRelatedRecords(String objectName, List<SObject> newList, Map<Id, SObject> oldMap) {
        if (bypass || newList == null) {
            return;
        }
        DirectorCategorySharingService.Target t = DirectorCategorySharingService.targetFor(objectName);
        if (t == null) {
            return;
        }
        Boolean hasAccountLookup = t.accountField != null && t.accountField != 'Id';
        Set<Id> recordIds = new Set<Id>();
        for (SObject rec : newList) {
            SObject old = oldMap == null ? null : oldMap.get(rec.Id);
            if (old == null
                || (hasAccountLookup && rec.get(t.accountField) != old.get(t.accountField))
                || (t.hasOwnCategory() && rec.get(t.categoryPath) != old.get(t.categoryPath))
                || (t.usesManualRowCause() && rec.get('OwnerId') != old.get('OwnerId'))) {
                recordIds.add(rec.Id);
            }
        }
        DirectorCategorySharingService.syncRecords(objectName, recordIds);
    }

    /** Mapping before insert / before update: trim, and validate the Category and role. */
    public static void validateMappings(List<Director_Category_Mapping__c> rows) {
        Map<String, String> picklist = DirectorCategorySharingService.getCategoryPicklistValues();
        Set<String> roleNames = new Set<String>();
        for (Director_Category_Mapping__c row : rows) {
            row.Director_Role__c = row.Director_Role__c == null ? null : row.Director_Role__c.trim();
            roleNames.add(row.Director_Role__c);
        }
        Set<String> existingRoles = new Set<String>();
        for (UserRole r : [SELECT DeveloperName FROM UserRole WHERE DeveloperName IN :roleNames]) {
            existingRoles.add(r.DeveloperName);
        }
        for (Director_Category_Mapping__c row : rows) {
            String canonical = picklist.get(DirectorCategorySharingService.normalize(row.Category__c));
            if (canonical == null) {
                row.Category__c.addError('"' + row.Category__c + '" is not an Account Category value.');
            } else {
                row.Category__c = canonical;
            }
            if (!existingRoles.contains(row.Director_Role__c)) {
                row.Director_Role__c.addError('Role "' + row.Director_Role__c + '" does not exist. Use the role API name.');
            }
        }
    }

    /** Mapping after insert / update / delete / undelete: re-sync the affected Categories. */
    public static void handleMappingChange(List<Director_Category_Mapping__c> newList,
                                           Map<Id, Director_Category_Mapping__c> oldMap) {
        if (bypass) {
            return;
        }
        Set<String> categories = new Set<String>();
        Set<String> roles = new Set<String>();
        if (newList != null) {
            for (Director_Category_Mapping__c row : newList) {
                categories.add(row.Category__c);
                roles.add(row.Director_Role__c);
            }
        }
        if (oldMap != null) {
            for (Director_Category_Mapping__c row : oldMap.values()) {
                categories.add(row.Category__c);
                roles.add(row.Director_Role__c);
            }
        }
        categories.remove(null);
        roles.remove(null);
        DirectorCategorySharingService.resetCache();
        DirectorCategorySharingBatch.runForCategories(categories, roles);
    }
}