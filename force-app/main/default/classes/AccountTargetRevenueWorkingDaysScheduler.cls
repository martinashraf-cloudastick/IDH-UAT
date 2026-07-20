/**
 * @description Schedulable wrapper that recomputes AccountTargetRevenue__c.Working_Days__c
 *              and Holidays__c for the entire current calendar year. Designed to run on
 *              the 1st of every month so any newly-added (or newly-recurring) holidays
 *              propagate to all 12 months without manual intervention.
 *
 *              The standard Holiday object does not support Apex triggers, so this monthly
 *              schedule is the closest equivalent to "fire when a holiday is added".
 *
 *  Schedule from Anonymous Apex (admin action — not deployed):
 *
 *    System.schedule(
 *        'Account Target Revenue Working Days - Monthly',
 *        '0 30 0 1 * ?',
 *        new AccountTargetRevenueWorkingDaysScheduler()
 *    );
 *
 *  Cron `0 30 0 1 * ?` => 00:30 on the 1st day of every month.
 *
 * @author Tony
 * @date   2026-04-08
 */
public with sharing class AccountTargetRevenueWorkingDaysScheduler implements Schedulable {

    /**
     * @description Entry point invoked by the platform on schedule.
     *              Enqueues a single batch run that recomputes the entire current year.
     */
    public void execute(SchedulableContext sc) {
        System.debug('AccountTargetRevenueWorkingDaysScheduler.execute START');
        Integer year = Date.today().year();
        try {
            Id jobId = Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(year), 200);
            System.debug('AccountTargetRevenueWorkingDaysScheduler.execute - enqueued batch jobId=' + jobId + ' for year=' + year);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR,
                'AccountTargetRevenueWorkingDaysScheduler.execute ERROR: ' + e.getMessage() +
                ' | ' + e.getStackTraceString());
            throw e;
        }
    }
}