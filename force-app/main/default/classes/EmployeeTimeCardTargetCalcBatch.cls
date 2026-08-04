/**
 * Processes Employee Time Cards flagged Target_Calculation_Pending__c (or explicit Ids).
 * Runs AUTR aggregation to completion without enqueueing from inside async work.
 */
public class EmployeeTimeCardTargetCalcBatch implements Database.Batchable<SObject> {

    private final List<Id> explicitTimeCardIds;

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
            WHERE
                Target_Calculation_Pending__c = TRUE
                AND Do_Not_Calculate_Targets__c = FALSE
        ]);
    }

    public void execute(Database.BatchableContext context, List<SObject> scope) {
        for (SObject record : scope) {
            processTimeCard(record.Id);
        }
    }

    public void finish(Database.BatchableContext context) {
    }

    @TestVisible
    private static void processTimeCard(Id timeCardId) {
        List<Employee_Time_Card__c> cards = [
            SELECT Id, Employee__c, Time_Card_Month_Start_Date__c
            FROM Employee_Time_Card__c
            WHERE Id = :timeCardId
            LIMIT 1
        ];
        if (cards.isEmpty() || cards[0].Employee__c == null || cards[0].Time_Card_Month_Start_Date__c == null) {
            return;
        }

        Employee_Time_Card__c etc = cards[0];
        Date monthStart = etc.Time_Card_Month_Start_Date__c;
        Integer month = monthStart.month();
        Integer year = monthStart.year();

        Id lastAutrId = null;
        EmployeeTimeCardTargetAutrAggregator.Result partial =
            EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        Integer guard = 0;

        while (guard < 200) {
            guard++;
            EmployeeTimeCardTargetAutrAggregator.AggregationState state =
                EmployeeTimeCardTargetAutrAggregator.continueByAssignedUser(
                    etc.Employee__c,
                    month,
                    year,
                    etc.Id,
                    lastAutrId,
                    partial
                );

            if (state.completionStatus == EmployeeTimeCardTargetAutrAggregator.STATUS_COMPLETE) {
                EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, state.result);
                return;
            }

            lastAutrId = state.lastAutrId;
            partial = state.result;
        }
    }
}