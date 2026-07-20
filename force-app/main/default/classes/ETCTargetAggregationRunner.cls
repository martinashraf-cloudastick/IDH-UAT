/**
 * Runs one AUTR aggregation pass per transaction and schedules continuation when needed.
 */
public without sharing class ETCTargetAggregationRunner {

    public enum Outcome {
        COMPLETE,
        QUEUED,
        FAILED
    }

    public class RunResult {
        public Outcome outcome;
        public String errorMessage;

        public RunResult(Outcome outcome) {
            this.outcome = outcome;
        }

        public RunResult(Outcome outcome, String errorMessage) {
            this.outcome = outcome;
            this.errorMessage = errorMessage;
        }
    }

    @TestVisible
    private static Boolean skipScheduleForTest = false;
    @TestVisible
    private static Boolean forceScheduleFailureForTest = false;

    public static RunResult runForTimeCard(Id employeeTimeCardId) {
        if (employeeTimeCardId == null) {
            return new RunResult(Outcome.FAILED, 'Employee time card id is required.');
        }

        List<Employee_Time_Card__c> cards = [
            SELECT Id, Employee__c, Time_Card_Month_Start_Date__c
            FROM Employee_Time_Card__c
            WHERE Id = :employeeTimeCardId
            LIMIT 1
        ];
        if (cards.isEmpty()) {
            return new RunResult(Outcome.FAILED, 'Employee time card not found.');
        }

        Employee_Time_Card__c card = cards[0];
        if (card.Employee__c == null) {
            return new RunResult(Outcome.FAILED, 'Employee is required on the time card.');
        }
        if (card.Time_Card_Month_Start_Date__c == null) {
            return new RunResult(Outcome.FAILED, 'Time card month start date is required.');
        }

        Date monthStart = card.Time_Card_Month_Start_Date__c;
        Integer month = monthStart.month();
        Integer year = monthStart.year();

        ETCTargetAggCheckpointService.LoadedCheckpoint checkpoint =
            ETCTargetAggCheckpointService.load(employeeTimeCardId);

        EmployeeTimeCardTargetAutrAggregator.AggregationState state =
            EmployeeTimeCardTargetAutrAggregator.continueByAssignedUser(
                card.Employee__c,
                month,
                year,
                employeeTimeCardId,
                checkpoint.lastAutrId,
                checkpoint.partial
            );

        if (state.completionStatus == EmployeeTimeCardTargetAutrAggregator.STATUS_COMPLETE) {
            String incompleteMessage = validateAggregationComplete(
                card.Employee__c,
                month,
                year,
                state.result
            );
            if (incompleteMessage != null) {
                EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                    employeeTimeCardId,
                    incompleteMessage,
                    state.result,
                    state.lastAutrId
                );
                return new RunResult(Outcome.FAILED, incompleteMessage);
            }

            ETCTargetAggCheckpointService.clear(employeeTimeCardId);
            EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(
                employeeTimeCardId,
                state.result
            );
            return new RunResult(Outcome.COMPLETE);
        }

        try {
            ETCTargetAggCheckpointService.save(
                employeeTimeCardId,
                state.lastAutrId,
                state.result
            );
        } catch (ETCTargetAggCheckpointService.PassCountExceededException ex) {
            ETCTargetAggCheckpointService.clear(employeeTimeCardId);
            EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                employeeTimeCardId,
                ex.getMessage(),
                state.result,
                state.lastAutrId
            );
            return new RunResult(Outcome.FAILED, ex.getMessage());
        }

        if (!scheduleContinuation(employeeTimeCardId)) {
            ETCTargetAggCheckpointService.LoadedCheckpoint checkpointAfterSave =
                ETCTargetAggCheckpointService.load(employeeTimeCardId);
            String scheduleError =
                'Could not enqueue async target calculation continuation (platform job limits).';
            EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                employeeTimeCardId,
                scheduleError,
                checkpointAfterSave.partial,
                checkpointAfterSave.lastAutrId
            );
            return new RunResult(Outcome.FAILED, scheduleError);
        }
        return new RunResult(Outcome.QUEUED);
    }

    @TestVisible
    public static String validateAggregationComplete(
        Id employeeUserId,
        Integer month,
        Integer year,
        EmployeeTimeCardTargetAutrAggregator.Result totals
    ) {
        Integer expectedCount = EmployeeTimeCardTargetAutrAggregator.countAutrInScopeForEmployee(
            employeeUserId,
            month,
            year
        );
        Integer processedCount = totals == null || totals.autrRecordsProcessed == null
            ? 0
            : totals.autrRecordsProcessed;
        if (expectedCount == processedCount) {
            return null;
        }
        return 'AUTR aggregation incomplete: processed '
            + processedCount
            + ' of '
            + expectedCount
            + ' Month-type records.';
    }

    public static Boolean scheduleContinuation(Id employeeTimeCardId) {
        if (employeeTimeCardId == null) {
            return false;
        }
        if (Test.isRunningTest() && skipScheduleForTest) {
            return true;
        }
        if (Test.isRunningTest() && forceScheduleFailureForTest) {
            return false;
        }

        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            try {
                System.enqueueJob(new EmployeeTimeCardAutrAggQueueable(employeeTimeCardId));
                return true;
            } catch (Exception ex) {
                if (!isQueueableLimitException(ex)) {
                    throw ex;
                }
            }
        }

        try {
            Database.executeBatch(
                new EmployeeTimeCardTargetCalcBatch(new List<Id>{ employeeTimeCardId }),
                1
            );
            return true;
        } catch (Exception ex) {
            if (!isQueueableLimitException(ex) && !isBatchLimitException(ex)) {
                throw ex;
            }
        }
        return false;
    }

    @TestVisible
    private static Boolean isQueueableLimitException(Exception ex) {
        return ex.getMessage() != null
            && ex.getMessage().contains('Too many queueable jobs');
    }

    @TestVisible
    private static Boolean isBatchLimitException(Exception ex) {
        return ex.getMessage() != null
            && ex.getMessage().contains('batch jobs');
    }
}