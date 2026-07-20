/**
 * Backfills manual shares on existing Employee_Time_Card__c records.
 */
public without sharing class EmployeeTimeCardSharingBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Employee__c
            FROM Employee_Time_Card__c
            WHERE Employee__c != NULL
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Employee_Time_Card__c> scope) {
        if (scope.isEmpty()) {
            return;
        }
        EmployeeTimeCardSharingService.deleteManualShares(scope);
        EmployeeTimeCardSharingService.giveAccess(scope);
    }

    public void finish(Database.BatchableContext bc) {
    }
}