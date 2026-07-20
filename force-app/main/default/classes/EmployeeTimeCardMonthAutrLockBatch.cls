/**
 * Second-phase batch: approval lock/unlock Month AUTRs for the same calendar month.
 * Chained from EmployeeTimeCardMonthLockBatch.finish to stay under DML row limits.
 */
public without sharing class EmployeeTimeCardMonthAutrLockBatch implements Database.Batchable<SObject>, Database.Stateful {

    private final Integer year;
    private final Integer month;
    private final Boolean lockRecords;
    private Integer totalProcessed = 0;
    private Set<Id> activeEmployeeIds;

    public EmployeeTimeCardMonthAutrLockBatch(Integer year, Integer month, Boolean lockRecords) {
        this.year = year;
        this.month = month;
        this.lockRecords = lockRecords == true;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        Date monthStart = Date.newInstance(year, month, 1);
        Date monthEnd = monthStart.addMonths(1).addDays(-1);

        activeEmployeeIds = new Set<Id>();
        for (Employee_Time_Card__c etc : [
            SELECT Employee__c
            FROM Employee_Time_Card__c
            WHERE Time_Card_Month_Start_Date__c = :monthStart
              AND Time_Card_Month_End_Date__c = :monthEnd
              AND Employee__c != NULL
              AND Employee__r.IsActive = TRUE
        ]) {
            activeEmployeeIds.add(etc.Employee__c);
        }

        return Database.getQueryLocator([
            SELECT Id, Assigned_User__r.User__c
            FROM AssignedUserTargetRevenue__c
            WHERE Year__c = :year
              AND Month__c = :month
              AND Type__c = :EmployeeTimeCardLockService.AUTR_TYPE_MONTH
              AND Assigned_User__r.User__c != NULL
        ]);
    }

    public void execute(Database.BatchableContext context, List<SObject> scope) {
        List<Id> autrIds = new List<Id>();
        for (SObject record : scope) {
            AssignedUserTargetRevenue__c autr = (AssignedUserTargetRevenue__c) record;
            if (activeEmployeeIds != null && activeEmployeeIds.contains(autr.Assigned_User__r.User__c)) {
                autrIds.add(autr.Id);
            }
        }
        if (autrIds.isEmpty()) {
            return;
        }

        EmployeeTimeCardLockService.ProcessResult result =
            EmployeeTimeCardLockService.processAutrScope(autrIds, lockRecords);
        totalProcessed += autrIds.size();
        if (!result.errorMessages.isEmpty()) {
            System.debug(
                LoggingLevel.WARN,
                'EmployeeTimeCardMonthAutrLockBatch errors: ' + String.join(result.errorMessages, '; ')
            );
        }
    }

    public void finish(Database.BatchableContext context) {
        System.debug(
            LoggingLevel.INFO,
            'EmployeeTimeCardMonthAutrLockBatch finished. year=' + year
                + ' month=' + month
                + ' lockRecords=' + lockRecords
                + ' autrProcessed=' + totalProcessed
        );
    }
}