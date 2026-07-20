/**
 * Queueable lock/unlock for all time cards in a calendar month (typically under 1k).
 */
public without sharing class EmployeeTimeCardMonthLockQueueable implements Queueable {

    private final Integer year;
    private final Integer month;
    private final Boolean lockRecords;

    public EmployeeTimeCardMonthLockQueueable(Integer year, Integer month, Boolean lockRecords) {
        this.year = year;
        this.month = month;
        this.lockRecords = lockRecords == true;
    }

    public void execute(QueueableContext context) {
        List<Id> etcIds = EmployeeTimeCardLockService.queryMonthTimeCardIds(year, month);
        EmployeeTimeCardLockService.ProcessResult result =
            EmployeeTimeCardLockService.processScope(etcIds, year, month, lockRecords);

        if (!result.errorMessages.isEmpty()) {
            System.debug(
                LoggingLevel.WARN,
                'EmployeeTimeCardMonthLockQueueable errors: ' + String.join(result.errorMessages, '; ')
            );
        }
        System.debug(
            LoggingLevel.INFO,
            'EmployeeTimeCardMonthLockQueueable finished. year=' + year
                + ' month=' + month
                + ' lockRecords=' + lockRecords
                + ' etcProcessed=' + etcIds.size()
                + ' checkboxUpdated=' + result.etcCheckboxUpdated
        );
    }
}