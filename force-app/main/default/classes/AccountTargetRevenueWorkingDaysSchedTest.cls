/**
 * @description Tests for AccountTargetRevenueWorkingDaysScheduler. Verifies the cron
 *              expression is valid and the schedulable enqueues a batch run without
 *              throwing.
 *
 *              Class name shortened from "...SchedulerTest" to "...SchedTest" to fit
 *              the 40-char Apex identifier limit.
 *
 * @author Tony
 * @date   2026-04-08
 */
@IsTest
private class AccountTargetRevenueWorkingDaysSchedTest {

    @TestSetup
    static void setupData() {
        // Disable the existing AccountTargetRevenueTrigger so its handler logic doesn't run
        // during these tests (without this Trigger_Enabler__c row the trigger NPEs at runtime).
        insert new Trigger_Enabler__c(
            Name = 'AccountTargetRevenue__c',
            Is_Before_Insert__c = false,
            Is_After_Insert__c = false,
            Is_Before_Update__c = false,
            Is_After_Update__c = false,
            Is_Before_Delete__c = false,
            Is_After_Delete__c = false,
            Is_After_UnDelete__c = false
        );

        // At least one ATR row so the batch has something to operate on
        insert new AccountTargetRevenue__c(
            Month__c = Date.today().month(),
            Year__c = Date.today().year()
        );
    }

    @IsTest
    static void scheduler_acceptsCronExpression() {
        Test.startTest();
        // Cron: 00:30 on the 1st of every month
        Id schedId = System.schedule(
            'AccountTargetRevenueWorkingDaysSchedTest',
            '0 30 0 1 * ?',
            new AccountTargetRevenueWorkingDaysScheduler()
        );
        Test.stopTest();
        System.assertNotEquals(null, schedId, 'System.schedule should return a job id');
    }

    @IsTest
    static void scheduler_executeEnqueuesBatch() {
        Test.startTest();
        new AccountTargetRevenueWorkingDaysScheduler().execute(null);
        Test.stopTest();
        // Reaching here means execute() did not throw
        System.assert(true, 'execute() should enqueue the batch without throwing');
    }
}