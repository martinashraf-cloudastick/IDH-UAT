/**
 * Processes Employee Time Cards flagged Target_Calculation_Pending__c (or explicit Ids).
 * One AUTR aggregation pass per execute(); chains in finish() when more work remains.
 */
public class EmployeeTimeCardTargetCalcBatch implements Database.Batchable<SObject>, Database.Stateful {

    private class BatchSchedulingException extends Exception {
    }

    @TestVisible
    private static Boolean forceExceptionForTest = false;
    @TestVisible
    private static Boolean forceFinishBatchLimitForTest = false;
    @TestVisible
    private static Boolean allowFinishForTest = false;

    private final List<Id> explicitTimeCardIds;
    private Set<Id> needsContinuation = new Set<Id>();

    public EmployeeTimeCardTargetCalcBatch() {
        this.explicitTimeCardIds = null;
    }

    public EmployeeTimeCardTargetCalcBatch(List<Id> timeCardIds) {
        this.explicitTimeCardIds = timeCardIds == null ? null : new List<Id>(timeCardIds);
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        if (explicitTimeCardIds != null && !explicitTimeCardIds.isEmpty()) {
            return Database.getQueryLocator([
                SELECT Id
                FROM Employee_Time_Card__c
                WHERE Id IN :explicitTimeCardIds
            ]);
        }
        return Database.getQueryLocator([
            SELECT Id
            FROM Employee_Time_Card__c
            WHERE Target_Calculation_Pending__c = TRUE
               OR Target_Agg_Pass_Count__c > 0
        ]);
    }

    public void execute(Database.BatchableContext context, List<SObject> scope) {
        for (SObject record : scope) {
            processTimeCard(record.Id);
        }
    }

    public void finish(Database.BatchableContext context) {
        if (needsContinuation == null || needsContinuation.isEmpty()) {
            return;
        }
        if (Test.isRunningTest() && !allowFinishForTest) {
            return;
        }
        try {
            if (forceFinishBatchLimitForTest) {
                throw new BatchSchedulingException('Org has reached the limit of batch jobs');
            }
            Database.executeBatch(
                new EmployeeTimeCardTargetCalcBatch(new List<Id>(needsContinuation)),
                1
            );
        } catch (Exception ex) {
            if (isBatchLimitException(ex) || forceFinishBatchLimitForTest) {
                for (Id timeCardId : needsContinuation) {
                    ETCTargetAggCheckpointService.LoadedCheckpoint checkpoint =
                        ETCTargetAggCheckpointService.load(timeCardId);
                    EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                        timeCardId,
                        'Could not chain target calculation batch (platform batch job limit).',
                        checkpoint.partial,
                        checkpoint.lastAutrId
                    );
                }
                return;
            }
            throw ex;
        }
    }

    @TestVisible
    private static void processTimeCard(Id timeCardId) {
        EmployeeTimeCardTargetCalcBatch batchInstance = new EmployeeTimeCardTargetCalcBatch();
        batchInstance.processTimeCardInstance(timeCardId);
    }

    private void processTimeCardInstance(Id timeCardId) {
        try {
            if (Test.isRunningTest() && forceExceptionForTest) {
                throw new IllegalArgumentException('Simulated batch failure.');
            }

            ETCTargetAggregationRunner.RunResult result =
                ETCTargetAggregationRunner.runForTimeCard(timeCardId);

            if (result.outcome == ETCTargetAggregationRunner.Outcome.QUEUED) {
                needsContinuation.add(timeCardId);
            } else if (
                result.outcome == ETCTargetAggregationRunner.Outcome.FAILED
                && String.isNotBlank(result.errorMessage)
            ) {
                EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                    timeCardId,
                    result.errorMessage
                );
            }
        } catch (Exception ex) {
            EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                timeCardId,
                formatException(ex)
            );
        }
    }

    @TestVisible
    static void testFinishContinuationFailure(Set<Id> timeCardIds) {
        EmployeeTimeCardTargetCalcBatch batch = new EmployeeTimeCardTargetCalcBatch();
        batch.needsContinuation = timeCardIds == null ? new Set<Id>() : new Set<Id>(timeCardIds);
        EmployeeTimeCardTargetCalcBatch.allowFinishForTest = true;
        EmployeeTimeCardTargetCalcBatch.forceFinishBatchLimitForTest = true;
        try {
            batch.finish(null);
        } finally {
            EmployeeTimeCardTargetCalcBatch.allowFinishForTest = false;
            EmployeeTimeCardTargetCalcBatch.forceFinishBatchLimitForTest = false;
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

    private static Boolean isBatchLimitException(Exception ex) {
        return ex.getMessage() != null
            && ex.getMessage().contains('batch jobs');
    }
}