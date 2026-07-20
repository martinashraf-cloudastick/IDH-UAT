/**
 * Batch lock/unlock for all time cards whose start date falls in the selected calendar month.
 */
public without sharing class EmployeeTimeCardMonthLockBatch implements Database.Batchable<SObject> {

    private final Integer year;
    private final Integer month;
    private final Boolean lockRecords;
    private Integer totalProcessed = 0;

    public EmployeeTimeCardMonthLockBatch(Integer year, Integer month, Boolean lockRecords) {
        this.year = year;
        this.month = month;
        this.lockRecords = lockRecords == true;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator([
            SELECT Id
            FROM Employee_Time_Card__c
            WHERE CALENDAR_YEAR(Time_Card_Month_Start_Date__c) = :year
              AND CALENDAR_MONTH(Time_Card_Month_Start_Date__c) = :month
        ]);
    }

    public void execute(Database.BatchableContext context, List<SObject> scope) {
        List<Id> etcIds = new List<Id>();
        for (SObject record : scope) {
            etcIds.add(record.Id);
        }
        EmployeeTimeCardLockService.ProcessResult result =
            EmployeeTimeCardLockService.processScope(etcIds, year, month, lockRecords);
        totalProcessed += etcIds.size();
        if (!result.errorMessages.isEmpty()) {
            System.debug(LoggingLevel.WARN, 'EmployeeTimeCardMonthLockBatch errors: ' + String.join(result.errorMessages, '; '));
        }
    }

    public void finish(Database.BatchableContext context) {
        System.debug(
            LoggingLevel.INFO,
            'EmployeeTimeCardMonthLockBatch finished. year=' + year
                + ' month=' + month
                + ' lockRecords=' + lockRecords
                + ' etcProcessed=' + totalProcessed
        );
    }
}