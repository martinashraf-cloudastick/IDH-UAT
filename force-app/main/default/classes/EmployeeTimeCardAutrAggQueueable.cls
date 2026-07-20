/**
 * Continues AUTR aggregation when a single Flow interview cannot scan all matching rows.
 * One pass per job; checkpoints on Employee_Time_Card__c between transactions.
 */
public class EmployeeTimeCardAutrAggQueueable implements Queueable {

    private final Id employeeTimeCardId;

    public EmployeeTimeCardAutrAggQueueable(Id employeeTimeCardId) {
        this.employeeTimeCardId = employeeTimeCardId;
    }

    public void execute(QueueableContext context) {
        try {
            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(employeeTimeCardId);
            if (
                result.outcome == ETCTargetAggregationRunner.Outcome.FAILED
                && String.isNotBlank(result.errorMessage)
            ) {
                EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                    employeeTimeCardId,
                    result.errorMessage
                );
            }
        } catch (Exception ex) {
            EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                employeeTimeCardId,
                formatException(ex)
            );
        }
    }

    @TestVisible
    private static String formatException(Exception ex) {
        if (ex == null) {
            return 'Unknown error during target calculation.';
        }
        String message = ex.getMessage();
        if (String.isBlank(message)) {
            message = ex.getTypeName();
        }
        return message;
    }
}