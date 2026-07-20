public class EmployeeTimeCardTriggerHandler {

    public static void isAfterInsert(
        List<Employee_Time_Card__c> oldRecords,
        List<Employee_Time_Card__c> newRecords,
        Map<Id, Employee_Time_Card__c> oldMap,
        Map<Id, Employee_Time_Card__c> newMap
    ) {
        if (newRecords == null || newRecords.isEmpty()) {
            return;
        }
        EmployeeTimeCardSharingService.giveAccess(newRecords);
    }

    public static void isAfterUpdate(
        List<Employee_Time_Card__c> oldRecords,
        List<Employee_Time_Card__c> newRecords,
        Map<Id, Employee_Time_Card__c> oldMap,
        Map<Id, Employee_Time_Card__c> newMap
    ) {
        if (newRecords == null || newRecords.isEmpty() || oldMap == null) {
            return;
        }

        List<Employee_Time_Card__c> changed = new List<Employee_Time_Card__c>();
        for (Employee_Time_Card__c etc : newRecords) {
            Employee_Time_Card__c oldRecord = oldMap.get(etc.Id);
            if (oldRecord != null && etc.Employee__c != oldRecord.Employee__c) {
                changed.add(etc);
            }
        }
        if (changed.isEmpty()) {
            return;
        }

        EmployeeTimeCardSharingService.deleteManualShares(changed);
        EmployeeTimeCardSharingService.giveAccess(changed, oldMap);
    }
}