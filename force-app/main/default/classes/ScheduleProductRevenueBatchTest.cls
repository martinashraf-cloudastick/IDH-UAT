@isTest
private class ScheduleProductRevenueBatchTest {
    @isTest
    static void execute_enqueuesDriftResetBatch() {
        TestDataFactory.createCustomSettings(true);
        Test.startTest();
        new ScheduleProductRevenueBatch().execute(null);
        Test.stopTest();
        List<AsyncApexJob> jobs = [
            SELECT Id FROM AsyncApexJob
            WHERE JobType = 'BatchApex' AND ApexClass.Name = 'DriftResetBatch'
        ];
        System.assert(!jobs.isEmpty(), 'ScheduleProductRevenueBatch must enqueue DriftResetBatch as chain step 0');
    }
}