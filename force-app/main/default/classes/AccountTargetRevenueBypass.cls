/**
 * @description Static flag used by AccountTargetRevenueHelper to suppress its own
 *              after-update trigger invocations while performing programmatic DMLs
 *              on AccountTargetRevenue__c. Without this, the rollup/hierarchy DMLs
 *              re-fire the trigger and consume SOQL/DML per recursive re-entry
 *              (root cause of the 101-SOQL LimitException at line 524 of the old
 *              handleTargetTotalChange).
 *
 *              Callers wrap their DML in a try/finally and toggle skipRollup around
 *              the update so an exception still resets the flag.
 *
 * @author      Tony
 * @date        2026-04-20
 */
public class AccountTargetRevenueBypass {

    /**
     * @description When true, AccountTargetRevenueTriggerHandler.isAfterUpdate
     *              short-circuits and does nothing. Callers MUST reset to false
     *              in a finally block after the DML they are wrapping.
     */
    public static Boolean skipRollup = false;
}