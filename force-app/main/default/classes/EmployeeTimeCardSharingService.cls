/**
 * Grants manual read access on Employee_Time_Card__c to the employee user
 * (Employee__c) and that user's direct manager via User.ManagerId only.
 *
 * Declarative sharing rules cannot share records with a user referenced in a
 * lookup field. Unlike Assigned_User__c / Visit__c, time cards are limited to
 * the direct manager — not manager groups or the full manager chain — so
 * skip-level managers do not inherit access to unrelated employees.
 */
public without sharing class EmployeeTimeCardSharingService {

    public static void deleteManualShares(List<Employee_Time_Card__c> records) {
        Set<Id> parentIds = new Set<Id>();
        for (Employee_Time_Card__c etc : records) {
            if (etc.Id != null) {
                parentIds.add(etc.Id);
            }
        }
        if (parentIds.isEmpty()) {
            return;
        }

        List<Employee_Time_Card__Share> sharesToDelete = [
            SELECT Id
            FROM Employee_Time_Card__Share
            WHERE ParentId IN :parentIds
            AND RowCause = :Schema.Employee_Time_Card__Share.RowCause.Manual
        ];
        if (!sharesToDelete.isEmpty()) {
            Database.delete(sharesToDelete, false);
        }
    }

    public static void giveAccess(List<Employee_Time_Card__c> records) {
        giveAccess(records, null);
    }

    public static void giveAccess(
        List<Employee_Time_Card__c> records,
        Map<Id, Employee_Time_Card__c> oldMap
    ) {
        if (records == null || records.isEmpty()) {
            return;
        }

        List<Employee_Time_Card__c> work = new List<Employee_Time_Card__c>();
        Set<Id> employeeIds = new Set<Id>();

        for (Employee_Time_Card__c etc : records) {
            if (etc.Employee__c == null) {
                continue;
            }
            if (oldMap == null || etc.Employee__c != oldMap.get(etc.Id).Employee__c) {
                work.add(etc);
                employeeIds.add(etc.Employee__c);
            }
        }
        if (work.isEmpty()) {
            return;
        }

        Map<Id, User> usersMap = loadEmployeesAndDirectManagers(employeeIds);
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : usersMap.values()) {
            if (u.IsActive == true) {
                activeUserIds.add(u.Id);
            }
        }

        Map<String, Employee_Time_Card__Share> byKey = new Map<String, Employee_Time_Card__Share>();
        for (Employee_Time_Card__c etc : work) {
            Set<Id> granteeIds = new Set<Id>();
            collectGrantees(etc.Employee__c, usersMap, granteeIds);

            for (Id granteeId : granteeIds) {
                String prefix = String.valueOf(granteeId).substring(0, 3);
                if (prefix == '005' && !activeUserIds.contains(granteeId)) {
                    continue;
                }

                String key = etc.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    byKey.put(key, createShare(etc.Id, granteeId));
                }
            }
        }

        if (!byKey.isEmpty()) {
            Database.insert(byKey.values(), false);
        }
    }

    private static Map<Id, User> loadEmployeesAndDirectManagers(Set<Id> employeeIds) {
        Map<Id, User> usersMap = new Map<Id, User>([
            SELECT Id, IsActive, ManagerId
            FROM User
            WHERE Id IN :employeeIds
        ]);

        Set<Id> managerIds = new Set<Id>();
        for (User employee : usersMap.values()) {
            if (employee.ManagerId != null) {
                managerIds.add(employee.ManagerId);
            }
        }
        if (!managerIds.isEmpty()) {
            usersMap.putAll([
                SELECT Id, IsActive, ManagerId
                FROM User
                WHERE Id IN :managerIds
            ]);
        }
        return usersMap;
    }

    private static void collectGrantees(
        Id employeeUserId,
        Map<Id, User> usersMap,
        Set<Id> granteeIds
    ) {
        granteeIds.add(employeeUserId);

        User employee = usersMap.get(employeeUserId);
        if (employee != null && employee.ManagerId != null) {
            granteeIds.add(employee.ManagerId);
        }
    }

    private static Employee_Time_Card__Share createShare(Id parentId, Id userOrGroupId) {
        return new Employee_Time_Card__Share(
            ParentId = parentId,
            UserOrGroupId = userOrGroupId,
            AccessLevel = 'Read',
            RowCause = Schema.Employee_Time_Card__Share.RowCause.Manual
        );
    }
}