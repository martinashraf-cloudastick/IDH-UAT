/**
 * Persists AUTR aggregation checkpoints on Employee_Time_Card__c between async transactions.
 */
public without sharing class ETCTargetAggCheckpointService {

    @TestVisible
    private static final Integer MAX_PASSES = 1000;

    public class PassCountExceededException extends Exception {
    }

    public class LoadedCheckpoint {
        public Id lastAutrId;
        public EmployeeTimeCardTargetAutrAggregator.Result partial;
        public Integer passCount;
    }

    public static LoadedCheckpoint load(Id employeeTimeCardId) {
        LoadedCheckpoint loaded = new LoadedCheckpoint();
        loaded.partial = EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        loaded.passCount = 0;

        if (employeeTimeCardId == null) {
            return loaded;
        }

        List<Employee_Time_Card__c> cards = [
            SELECT Target_Agg_Last_AUTR_Id__c,
                   Target_Agg_Checkpoint__c,
                   Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :employeeTimeCardId
            LIMIT 1
        ];
        if (cards.isEmpty()) {
            return loaded;
        }

        Employee_Time_Card__c card = cards[0];
        loaded.passCount = card.Target_Agg_Pass_Count__c == null
            ? 0
            : card.Target_Agg_Pass_Count__c.intValue();
        loaded.lastAutrId = parseAutrId(card.Target_Agg_Last_AUTR_Id__c);
        loaded.partial = parseCheckpointJson(card.Target_Agg_Checkpoint__c);
        return loaded;
    }

    public static void save(
        Id employeeTimeCardId,
        Id lastAutrId,
        EmployeeTimeCardTargetAutrAggregator.Result partial
    ) {
        if (employeeTimeCardId == null) {
            return;
        }

        LoadedCheckpoint current = load(employeeTimeCardId);
        Integer nextPass = current.passCount + 1;
        if (nextPass > MAX_PASSES) {
            throw new PassCountExceededException(
                'Target aggregation did not complete within ' + MAX_PASSES + ' passes.'
            );
        }

        update new Employee_Time_Card__c(
            Id = employeeTimeCardId,
            Target_Calculation_Pending__c = true,
            Target_Calculation_Error__c = null,
            Target_Calculation_Status__c = EmployeeTimeCardTargetCalculationService.STATUS_IN_PROGRESS,
            Target_Agg_Last_AUTR_Id__c = lastAutrId == null ? null : String.valueOf(lastAutrId),
            Target_Agg_Checkpoint__c = toCheckpointJson(partial),
            Target_Agg_Pass_Count__c = nextPass
        );
    }

    public static Boolean hasInProgressCheckpoint(Id employeeTimeCardId) {
        if (employeeTimeCardId == null) {
            return false;
        }
        List<Employee_Time_Card__c> cards = [
            SELECT Target_Agg_Checkpoint__c, Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :employeeTimeCardId
            LIMIT 1
        ];
        if (cards.isEmpty()) {
            return false;
        }
        Employee_Time_Card__c card = cards[0];
        return String.isNotBlank(card.Target_Agg_Checkpoint__c)
            && card.Target_Agg_Pass_Count__c != null
            && card.Target_Agg_Pass_Count__c > 0;
    }

    public static void clear(Id employeeTimeCardId) {
        if (employeeTimeCardId == null) {
            return;
        }
        update buildClearRecord(employeeTimeCardId);
    }

    public static Employee_Time_Card__c buildClearRecord(Id employeeTimeCardId) {
        Employee_Time_Card__c rec = new Employee_Time_Card__c(Id = employeeTimeCardId);
        applyClearToRecord(rec);
        return rec;
    }

    public static void applyClearToRecord(Employee_Time_Card__c rec) {
        if (rec == null) {
            return;
        }
        rec.Target_Agg_Last_AUTR_Id__c = null;
        rec.Target_Agg_Checkpoint__c = null;
        rec.Target_Agg_Pass_Count__c = 0;
    }

    @TestVisible
    private static String toCheckpointJson(EmployeeTimeCardTargetAutrAggregator.Result partial) {
        if (partial == null) {
            return null;
        }
        return System.JSON.serialize(partial);
    }

    public static EmployeeTimeCardTargetAutrAggregator.Result parseCheckpointJson(String json) {
        if (String.isBlank(json)) {
            return EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        }
        try {
            return (EmployeeTimeCardTargetAutrAggregator.Result) System.JSON.deserialize(
                json,
                EmployeeTimeCardTargetAutrAggregator.Result.class
            );
        } catch (Exception ex) {
            return EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        }
    }

    @TestVisible
    private static Id parseAutrId(String rawId) {
        if (String.isBlank(rawId)) {
            return null;
        }
        try {
            return (Id) rawId;
        } catch (Exception ex) {
            return null;
        }
    }
}