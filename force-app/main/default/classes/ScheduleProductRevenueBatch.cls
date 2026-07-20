public class ScheduleProductRevenueBatch implements Schedulable {
    public void execute(SchedulableContext sc) {
        System.debug('ScheduleProductRevenueBatch.execute START - enqueuing DriftResetBatch (chain step 0)');
        try {
            Id jobId = Database.executeBatch(new DriftResetBatch(), 100);
            System.debug('ScheduleProductRevenueBatch.execute - enqueued DriftResetBatch jobId=' + jobId);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR,
                'ScheduleProductRevenueBatch.execute ERROR: ' + e.getMessage() + ' | ' + e.getStackTraceString());
        }
    }
}