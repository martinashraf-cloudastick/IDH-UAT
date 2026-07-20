@isTest
public class SharingRecalculationSchedulerTest {

    @isTest
    static void testSchedulerRunsBatches() {
 TestDataFactory.createCustomSettings(true);
        // Create minimal test data required by the batches
        // (Optional depending on your batch logic)
               Account testAccount = new Account(
            Name = 'Test Account',
            Status__c = '0',
            AccountType__c = 'Dr Lead'
        );
        insert testAccount;

        // Schedule execution time in the future
        String cronExp = '0 0 0 1 1 ? 2099';

        Test.startTest();

        // Schedule the scheduler class
        System.schedule(
            'Test_Sharing_Recalc_Scheduler',
            cronExp,
            new SharingRecalculationScheduler()
        );

        // The scheduled job runs here.
        Test.stopTest();

        // VALIDATION: ensure the scheduled class was queued
        CronTrigger ct = [
            SELECT Id, CronExpression, TimesTriggered
            FROM CronTrigger
            WHERE CronExpression = :cronExp
            LIMIT 1
        ];

        System.assertNotEquals(null, ct, 'Scheduler did not run.');
    }
}