/**
 * @description Grants director roles Read access to records whose Account Category
 * is mapped to them in Director_Category_Mapping__c.
 *
 * Design notes
 *  - Category-based access is independent of and additive to the Assigned User sharing:
 *    a director sees an Account in a mapped Category even with no AU / AU-Visit on it.
 *  - Access is granted to the role's Group (Type = 'Role'), never to named users, so
 *    moving a person into or out of a director role needs no change here.
 *  - New categories or a change of director are data changes (mapping rows), not code.
 *  - Custom objects use the dedicated 'Director_Category__c' Apex sharing reason. The
 *    existing recalculation batches only delete RowCause = Manual, so they never touch
 *    these shares. Standard objects (Account, Opportunity, Lead) cannot have Apex sharing
 *    reasons, so they use Manual shares identified by grantee (a director role group).
 *    The Assigned User Account share cleanup (AssignedUserHelperclass,
 *    OrphanedAccountShareCleanupBatch) excludes getDirectorGroupIds() so it keeps them.
 *  - sync() is a diff: it only inserts missing shares and deletes stale ones.
 *  - To cover another Account-related object, add one line to buildTargets() (plus a
 *    sharing reason and a two-line trigger if it is a custom object).
 */
public without sharing class DirectorCategorySharingService {

    public static final String APEX_ROW_CAUSE = 'Director_Category__c';
    public static final String MANUAL_ROW_CAUSE = 'Manual';
    public static final String ACCESS_LEVEL = 'Read';

    /**
     * @description Role API names whose groups must be treated as director grantees during
     * cleanup even though no mapping row references them any more (for example, a mapping
     * that was deleted or moved to another role). Only matters for Manual shares.
     */
    public static Set<String> extraDirectorRoles = new Set<String>();

    /** @description One object covered by the rule. */
    public class Target {
        public String objectName;
        /** Field holding the Account Id ('Id' for Account itself); null when the object has no Account (Lead). */
        public String accountField;
        /** Dotted path to the Category value, e.g. Account__r.Category__c, or Category__c on the record itself. */
        public String categoryPath;
        public String shareObject;
        public String parentField;
        public String accessField;
        public String rowCause;
        /** Extra share fields required by some share objects (AccountShare needs Opportunity/Case levels). */
        public Map<String, Object> extraShareValues = new Map<String, Object>();
        /** Optional dotted field path; records whose value is in excludedValues get no director access. */
        public String excludeField;
        public Set<String> excludedValues = new Set<String>();

        public Boolean usesManualRowCause() {
            return rowCause == MANUAL_ROW_CAUSE;
        }

        /** True when the Category is a field on the record itself rather than on a parent. */
        public Boolean hasOwnCategory() {
            return !categoryPath.contains('.');
        }

        public String getCategory(SObject rec) {
            Object value = readPath(rec, categoryPath);
            return value == null ? null : String.valueOf(value);
        }

        public Boolean isExcluded(SObject rec) {
            if (excludeField == null || excludedValues.isEmpty()) {
                return false;
            }
            Object value = readPath(rec, excludeField);
            return value != null && excludedValues.contains(normalize(String.valueOf(value)));
        }

        public String selectFields() {
            Set<String> fields = new Set<String>{ 'Id', categoryPath };
            if (accountField != null) {
                fields.add(accountField);
            }
            if (excludeField != null) {
                fields.add(excludeField);
            }
            return String.join(new List<String>(fields), ', ');
        }
    }

    /** @description Reads a dotted field path such as CreatedBy.Profile.Name from a queried record. */
    @TestVisible
    private static Object readPath(SObject rec, String path) {
        List<String> parts = path.split('\\.');
        SObject current = rec;
        for (Integer i = 0; i < parts.size() - 1; i++) {
            if (current == null) {
                return null;
            }
            current = current.getSObject(parts[i]);
        }
        return current == null ? null : current.get(parts[parts.size() - 1]);
    }

    /**
     * @description Profile names whose users' Opportunities are excluded from director access.
     * Comes from the Director_Sharing_Excluded_Creator_Profiles custom label (separated by
     * semicolons). By default it holds the integration profile that imports branch TRX
     * Opportunities, so only Opportunities created by Salesforce users are shared.
     */
    public static Set<String> getExcludedCreatorProfiles() {
        Set<String> values = new Set<String>();
        for (String part : System.Label.Director_Sharing_Excluded_Creator_Profiles.split(';')) {
            String v = normalize(part);
            if (String.isNotBlank(v) && v != '-') {
                values.add(v);
            }
        }
        return values;
    }

    private static List<Target> targetsCache;
    private static Map<String, Id> categoryToGroupCache;
    private static Set<Id> directorGroupIdsCache;

    public static List<Target> getTargets() {
        if (targetsCache == null) {
            targetsCache = buildTargets();
        }
        return targetsCache;
    }

    private static List<Target> buildTargets() {
        // Account itself. Standard object, so Manual shares identified by grantee. Maheen's
        // Assigned User share cleanup skips director role groups (see getDirectorGroupIds).
        Target account = target('Account', 'Id', 'Category__c', 'AccountShare', 'AccountId', 'AccountAccessLevel', MANUAL_ROW_CAUSE);
        account.extraShareValues.put('OpportunityAccessLevel', 'None');
        account.extraShareValues.put('CaseAccessLevel', 'None');

        Target opportunity = target('Opportunity', 'AccountId', 'Account.Category__c', 'OpportunityShare', 'OpportunityId', 'OpportunityAccessLevel', MANUAL_ROW_CAUSE);
        // Branch TRX Opportunities are imported by the integration user; directors only see
        // Opportunities created by Salesforce users.
        opportunity.excludeField = 'CreatedBy.Profile.Name';
        opportunity.excludedValues = getExcludedCreatorProfiles();

        return new List<Target>{
            account,
            target('Visit__c', 'Account__c', 'Account__r.Category__c', 'Visit__Share', 'ParentId', 'AccessLevel', APEX_ROW_CAUSE),
            target('Account_Activity__c', 'Account__c', 'Account__r.Category__c', 'Account_Activity__Share', 'ParentId', 'AccessLevel', APEX_ROW_CAUSE),
            target('Assigned_User__c', 'Account__c', 'Account__r.Category__c', 'Assigned_User__Share', 'ParentId', 'AccessLevel', APEX_ROW_CAUSE),
            target('Assigned_User_Visits__c', 'Account__c', 'Account__r.Category__c', 'Assigned_User_Visits__Share', 'ParentId', 'AccessLevel', APEX_ROW_CAUSE),
            target('AccountTargetRevenue__c', 'Account__c', 'Account__r.Category__c', 'AccountTargetRevenue__Share', 'ParentId', 'AccessLevel', APEX_ROW_CAUSE),
            opportunity,
            // Leads have no Account; they carry their own Category__c (same values as Account).
            target('Lead', null, 'Category__c', 'LeadShare', 'LeadId', 'LeadAccessLevel', MANUAL_ROW_CAUSE)
        };
    }

    private static Target target(String objectName, String accountField, String categoryPath,
                                 String shareObject, String parentField, String accessField, String rowCause) {
        Target t = new Target();
        t.objectName = objectName;
        t.accountField = accountField;
        t.categoryPath = categoryPath;
        t.shareObject = shareObject;
        t.parentField = parentField;
        t.accessField = accessField;
        t.rowCause = rowCause;
        return t;
    }

    public static Target targetFor(String objectName) {
        for (Target t : getTargets()) {
            if (t.objectName == objectName) {
                return t;
            }
        }
        return null;
    }

    // ------------------------------------------------------------------
    // Mapping resolution
    // ------------------------------------------------------------------

    public static String normalize(String value) {
        return value == null ? null : value.trim().toLowerCase();
    }

    /** @description Clears cached mappings, for example after mappings change in the same transaction. */
    public static void resetCache() {
        categoryToGroupCache = null;
        directorGroupIdsCache = null;
    }

    /** @return normalized Category -> role Group Id, for active mappings whose role exists. */
    public static Map<String, Id> getCategoryToGroup() {
        loadMappings();
        return categoryToGroupCache;
    }

    /** @return Group Ids of every role referenced by any mapping row (active or not) plus extraDirectorRoles. */
    public static Set<Id> getDirectorGroupIds() {
        loadMappings();
        return directorGroupIdsCache;
    }

    private static void loadMappings() {
        if (categoryToGroupCache != null) {
            return;
        }
        categoryToGroupCache = new Map<String, Id>();
        directorGroupIdsCache = new Set<Id>();

        List<Director_Category_Mapping__c> rows = [
            SELECT Director_Role__c, Category__c, Active__c
            FROM Director_Category_Mapping__c
        ];
        Set<String> roleNames = new Set<String>(extraDirectorRoles);
        for (Director_Category_Mapping__c row : rows) {
            roleNames.add(row.Director_Role__c);
        }
        Map<String, Id> groupByRole = getRoleGroupIds(roleNames);
        directorGroupIdsCache.addAll(groupByRole.values());

        for (Director_Category_Mapping__c row : rows) {
            Id groupId = groupByRole.get(row.Director_Role__c);
            if (row.Active__c && groupId != null) {
                categoryToGroupCache.put(normalize(row.Category__c), groupId);
            }
        }
    }

    /** @return role DeveloperName -> Id of the role's own Group (Type = 'Role'). */
    public static Map<String, Id> getRoleGroupIds(Set<String> roleNames) {
        Map<String, Id> result = new Map<String, Id>();
        if (roleNames == null || roleNames.isEmpty()) {
            return result;
        }
        Map<Id, String> roleNameById = new Map<Id, String>();
        for (UserRole r : [SELECT Id, DeveloperName FROM UserRole WHERE DeveloperName IN :roleNames]) {
            roleNameById.put(r.Id, r.DeveloperName);
        }
        if (roleNameById.isEmpty()) {
            return result;
        }
        for (Group g : [SELECT Id, RelatedId FROM Group WHERE Type = 'Role' AND RelatedId IN :roleNameById.keySet()]) {
            result.put(roleNameById.get(g.RelatedId), g.Id);
        }
        return result;
    }

    /** @return normalized picklist value -> exact picklist value, for Account.Category__c. */
    public static Map<String, String> getCategoryPicklistValues() {
        Map<String, String> values = new Map<String, String>();
        for (Schema.PicklistEntry pe : Account.Category__c.getDescribe().getPicklistValues()) {
            values.put(normalize(pe.getValue()), pe.getValue());
        }
        return values;
    }

    // ------------------------------------------------------------------
    // Share synchronisation
    // ------------------------------------------------------------------

    /** @description Re-syncs director shares on every covered record related to these Accounts. */
    public static void syncForAccounts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        for (Target t : getTargets()) {
            if (t.accountField == null) {
                continue; // not Account-related (Lead): handled by its own batch pass
            }
            String soql = 'SELECT ' + t.selectFields()
                + ' FROM ' + t.objectName
                + ' WHERE ' + t.accountField + ' IN :accountIds';
            sync(t, Database.query(soql));
        }
    }

    /** @description Re-syncs director shares on specific records of one covered object. */
    public static void syncRecords(String objectName, Set<Id> recordIds) {
        Target t = targetFor(objectName);
        if (t == null || recordIds == null || recordIds.isEmpty()) {
            return;
        }
        String soql = 'SELECT ' + t.selectFields()
            + ' FROM ' + t.objectName
            + ' WHERE Id IN :recordIds';
        sync(t, Database.query(soql));
    }

    @TestVisible
    private static void sync(Target t, List<SObject> records) {
        if (records == null || records.isEmpty()) {
            return;
        }
        Map<String, Id> categoryToGroup = getCategoryToGroup();
        Set<Id> directorGroupIds = getDirectorGroupIds();

        // Manual shares are only recognisable as ours by grantee, so with no director role
        // there is nothing to grant or clean. Apex-reason shares are always ours, so those
        // still get cleaned up even when every mapping has been removed.
        if (directorGroupIds.isEmpty() && t.usesManualRowCause()) {
            return;
        }

        Set<Id> recordIds = new Set<Id>();
        Map<Id, Id> desiredGroupByRecord = new Map<Id, Id>();
        for (SObject rec : records) {
            recordIds.add(rec.Id);
            if (t.isExcluded(rec)) {
                continue; // no desired share, so any existing director share is removed below
            }
            String category = t.getCategory(rec);
            Id groupId = category == null ? null : categoryToGroup.get(normalize(category));
            if (groupId != null) {
                desiredGroupByRecord.put(rec.Id, groupId);
            }
        }

        String shareSoql = 'SELECT Id, ' + t.parentField + ', UserOrGroupId'
            + ' FROM ' + t.shareObject
            + ' WHERE ' + t.parentField + ' IN :recordIds'
            + ' AND RowCause = \'' + String.escapeSingleQuotes(t.rowCause) + '\'';
        if (t.usesManualRowCause()) {
            shareSoql += ' AND UserOrGroupId IN :directorGroupIds';
        }

        List<SObject> toDelete = new List<SObject>();
        Set<Id> alreadyShared = new Set<Id>();
        for (SObject share : Database.query(shareSoql)) {
            Id parentId = (Id) share.get(t.parentField);
            Id granteeId = (Id) share.get('UserOrGroupId');
            if (desiredGroupByRecord.get(parentId) == granteeId) {
                alreadyShared.add(parentId);
            } else {
                toDelete.add(share);
            }
        }

        List<SObject> toInsert = new List<SObject>();
        for (Id recordId : desiredGroupByRecord.keySet()) {
            if (alreadyShared.contains(recordId)) {
                continue;
            }
            SObject share = (SObject) Type.forName(t.shareObject).newInstance();
            share.put(t.parentField, recordId);
            share.put('UserOrGroupId', desiredGroupByRecord.get(recordId));
            share.put(t.accessField, ACCESS_LEVEL);
            for (String field : t.extraShareValues.keySet()) {
                share.put(field, t.extraShareValues.get(field));
            }
            if (!t.usesManualRowCause()) {
                share.put('RowCause', t.rowCause);
            }
            toInsert.add(share);
        }

        if (!toDelete.isEmpty()) {
            logErrors(t.shareObject + ' delete', Database.delete(toDelete, false));
        }
        if (!toInsert.isEmpty()) {
            logErrors(t.shareObject + ' insert', Database.insert(toInsert, false));
        }
    }

    private static void logErrors(String context, List<Database.SaveResult> results) {
        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                for (Database.Error err : sr.getErrors()) {
                    System.debug(LoggingLevel.ERROR, 'DirectorCategorySharingService ' + context + ': ' + err.getMessage());
                }
            }
        }
    }

    private static void logErrors(String context, List<Database.DeleteResult> results) {
        for (Database.DeleteResult dr : results) {
            if (!dr.isSuccess()) {
                for (Database.Error err : dr.getErrors()) {
                    System.debug(LoggingLevel.ERROR, 'DirectorCategorySharingService ' + context + ': ' + err.getMessage());
                }
            }
        }
    }
}