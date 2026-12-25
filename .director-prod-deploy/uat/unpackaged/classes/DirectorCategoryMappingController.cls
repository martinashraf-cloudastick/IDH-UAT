/**
 * @description Backs the Director Categories tab in the AU Bulk Manager: list, add, edit,
 * delete and Excel import of Category to director role mappings.
 * Every method requires the Manage_Director_Categories custom permission.
 */
public with sharing class DirectorCategoryMappingController {

    public static final String PERMISSION = 'Manage_Director_Categories';

    public class RoleOption {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        @AuraEnabled public Integer userCount;
    }

    public class MappingRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String roleName;
        @AuraEnabled public String roleLabel;
        @AuraEnabled public Boolean roleFound;
        @AuraEnabled public Integer userCount;
        @AuraEnabled public String category;
        @AuraEnabled public Boolean active;
    }

    public class MappingData {
        @AuraEnabled public List<MappingRow> mappings;
        @AuraEnabled public List<RoleOption> roles;
        @AuraEnabled public List<String> categories;
        @AuraEnabled public List<String> unmappedCategories;
    }

    public class ImportRow {
        @AuraEnabled public Integer rowNumber;
        @AuraEnabled public String roleInput;
        @AuraEnabled public String categoryInput;
        @AuraEnabled public String roleName;
        @AuraEnabled public String roleLabel;
        @AuraEnabled public String category;
        @AuraEnabled public String currentRoleLabel;
        /** New, Update, Unchanged or Error */
        @AuraEnabled public String action;
        @AuraEnabled public String message;
    }

    // ------------------------------------------------------------------
    // Read
    // ------------------------------------------------------------------

    @AuraEnabled
    public static MappingData getMappingData() {
        checkPermission();
        return buildData();
    }

    // ------------------------------------------------------------------
    // Single-row maintenance
    // ------------------------------------------------------------------

    @AuraEnabled
    public static MappingData saveMapping(Id recordId, String roleName, String category, Boolean active) {
        checkPermission();
        Director_Category_Mapping__c row = new Director_Category_Mapping__c(
            Id = recordId,
            Director_Role__c = roleName,
            Category__c = category,
            Active__c = active != false
        );
        try {
            upsert row;
        } catch (DmlException e) {
            throw auraError(friendlyDmlMessage(e));
        }
        return buildData();
    }

    @AuraEnabled
    public static MappingData deleteMapping(Id recordId) {
        checkPermission();
        try {
            delete new Director_Category_Mapping__c(Id = recordId);
        } catch (DmlException e) {
            throw auraError(e.getDmlMessage(0));
        }
        return buildData();
    }

    // ------------------------------------------------------------------
    // Excel import (rows are {role, category}; role may be a role name or API name)
    // ------------------------------------------------------------------

    @AuraEnabled
    public static List<ImportRow> previewImport(List<Map<String, String>> rows) {
        checkPermission();
        return evaluateImport(rows);
    }

    @AuraEnabled
    public static MappingData applyImport(List<Map<String, String>> rows) {
        checkPermission();
        List<Director_Category_Mapping__c> toUpsert = new List<Director_Category_Mapping__c>();
        for (ImportRow r : evaluateImport(rows)) {
            if (r.action == 'New' || r.action == 'Update') {
                toUpsert.add(new Director_Category_Mapping__c(
                    Director_Role__c = r.roleName,
                    Category__c = r.category,
                    Active__c = true
                ));
            }
        }
        if (!toUpsert.isEmpty()) {
            try {
                Database.upsert(toUpsert, Director_Category_Mapping__c.Category__c, true);
            } catch (DmlException e) {
                throw auraError(e.getDmlMessage(0));
            }
        }
        return buildData();
    }

    /** @description Starts a full rebuild of director shares. Returns the batch job Id. */
    @AuraEnabled
    public static Id recalculateAll() {
        checkPermission();
        return DirectorCategorySharingBatch.runAll();
    }

    // ------------------------------------------------------------------
    // Internals
    // ------------------------------------------------------------------

    @TestVisible
    private static List<ImportRow> evaluateImport(List<Map<String, String>> rows) {
        List<ImportRow> result = new List<ImportRow>();
        if (rows == null) {
            return result;
        }
        Map<String, String> picklist = DirectorCategorySharingService.getCategoryPicklistValues();

        // Role lookup by API name or by label, case-insensitive.
        Map<String, UserRole> roleByKey = new Map<String, UserRole>();
        for (UserRole r : [SELECT DeveloperName, Name FROM UserRole]) {
            roleByKey.put(r.DeveloperName.toLowerCase(), r);
            roleByKey.put(r.Name.trim().toLowerCase(), r);
        }
        Map<String, UserRole> roleByName = new Map<String, UserRole>();
        for (UserRole r : roleByKey.values()) {
            roleByName.put(r.DeveloperName, r);
        }

        Map<String, Director_Category_Mapping__c> existingByCategory = new Map<String, Director_Category_Mapping__c>();
        for (Director_Category_Mapping__c m : [SELECT Id, Director_Role__c, Category__c, Active__c FROM Director_Category_Mapping__c]) {
            existingByCategory.put(DirectorCategorySharingService.normalize(m.Category__c), m);
        }

        Set<String> seenCategories = new Set<String>();
        Integer rowNumber = 1; // header is row 1 in the sheet
        for (Map<String, String> input : rows) {
            rowNumber++;
            ImportRow r = new ImportRow();
            r.rowNumber = rowNumber;
            r.roleInput = input == null ? null : trimToNull(input.get('role'));
            r.categoryInput = input == null ? null : trimToNull(input.get('category'));
            result.add(r);

            if (r.roleInput == null || r.categoryInput == null) {
                r.action = 'Error';
                r.message = 'Role and Category are both required.';
                continue;
            }
            UserRole role = roleByKey.get(r.roleInput.toLowerCase());
            if (role == null) {
                r.action = 'Error';
                r.message = 'Role "' + r.roleInput + '" does not exist in Salesforce.';
                continue;
            }
            r.roleName = role.DeveloperName;
            r.roleLabel = role.Name;

            String key = DirectorCategorySharingService.normalize(r.categoryInput);
            String canonical = picklist.get(key);
            if (canonical == null) {
                r.action = 'Error';
                r.message = '"' + r.categoryInput + '" is not an Account Category value.';
                continue;
            }
            r.category = canonical;

            if (seenCategories.contains(key)) {
                r.action = 'Error';
                r.message = 'Category appears more than once in the file. A Category can belong to one director only.';
                continue;
            }
            seenCategories.add(key);

            Director_Category_Mapping__c existing = existingByCategory.get(key);
            if (existing == null) {
                r.action = 'New';
            } else {
                UserRole currentRole = roleByName.get(existing.Director_Role__c);
                r.currentRoleLabel = currentRole == null ? existing.Director_Role__c : currentRole.Name;
                if (existing.Director_Role__c == role.DeveloperName && existing.Active__c) {
                    r.action = 'Unchanged';
                } else {
                    r.action = 'Update';
                    r.message = existing.Director_Role__c == role.DeveloperName
                        ? 'Reactivates this mapping.'
                        : 'Moves from ' + r.currentRoleLabel + '.';
                }
            }
        }
        return result;
    }

    private static MappingData buildData() {
        MappingData data = new MappingData();

        Map<Id, Integer> usersByRoleId = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT UserRoleId roleId, COUNT(Id) total
            FROM User
            WHERE IsActive = true AND UserRoleId != null
            GROUP BY UserRoleId
        ]) {
            usersByRoleId.put((Id) ar.get('roleId'), (Integer) ar.get('total'));
        }

        data.roles = new List<RoleOption>();
        Map<String, RoleOption> roleByName = new Map<String, RoleOption>();
        for (UserRole r : [SELECT Id, DeveloperName, Name FROM UserRole ORDER BY Name]) {
            RoleOption opt = new RoleOption();
            opt.value = r.DeveloperName;
            opt.label = r.Name;
            opt.userCount = usersByRoleId.containsKey(r.Id) ? usersByRoleId.get(r.Id) : 0;
            data.roles.add(opt);
            roleByName.put(r.DeveloperName, opt);
        }

        data.categories = new List<String>();
        for (Schema.PicklistEntry pe : Account.Category__c.getDescribe().getPicklistValues()) {
            if (pe.isActive()) {
                data.categories.add(pe.getValue());
            }
        }

        data.mappings = new List<MappingRow>();
        Set<String> mappedCategories = new Set<String>();
        for (Director_Category_Mapping__c m : [
            SELECT Id, Director_Role__c, Category__c, Active__c
            FROM Director_Category_Mapping__c
            ORDER BY Director_Role__c, Category__c
        ]) {
            MappingRow row = new MappingRow();
            RoleOption role = roleByName.get(m.Director_Role__c);
            row.id = m.Id;
            row.roleName = m.Director_Role__c;
            row.roleFound = role != null;
            row.roleLabel = role == null ? m.Director_Role__c : role.label;
            row.userCount = role == null ? 0 : role.userCount;
            row.category = m.Category__c;
            row.active = m.Active__c;
            data.mappings.add(row);
            if (m.Active__c) {
                mappedCategories.add(DirectorCategorySharingService.normalize(m.Category__c));
            }
        }

        data.unmappedCategories = new List<String>();
        for (String c : data.categories) {
            if (!mappedCategories.contains(DirectorCategorySharingService.normalize(c))) {
                data.unmappedCategories.add(c);
            }
        }
        return data;
    }

    private static void checkPermission() {
        if (!FeatureManagement.checkPermission(PERMISSION)) {
            throw auraError('You need the Manage Director Categories permission to use this tab.');
        }
    }

    private static String friendlyDmlMessage(DmlException e) {
        String msg = e.getDmlMessage(0);
        if (e.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
            return 'This Category is already mapped to a director. A Category can belong to one director only; edit the existing row instead.';
        }
        return msg;
    }

    private static String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String t = value.trim();
        return t.length() == 0 ? null : t;
    }

    private static AuraHandledException auraError(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}