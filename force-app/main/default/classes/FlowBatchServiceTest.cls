/**
 * @description Test class for FlowBatchService. Covers the InvocableMethod
 *              dispatch for both 'Revenue' and 'Commission' action types,
 *              plus the no-op fall-through path for unrecognized actions.
 * @author      Tony
 * @date        2026-04-26
 */
@isTest
public class FlowBatchServiceTest {

    /**
     * @description Verifies the 'Revenue' branch enqueues
     *              AllocateUserRevenueFromAccountBatch. Safe to flush via
     *              Test.stopTest() because the batch's finish() does not chain
     *              when constructed without a remainingMonths queue.
     */
    @isTest
    static void testExecuteProcess_Revenue() {
        System.debug('testExecuteProcess_Revenue START');

        FlowBatchService.BatchRequest req = new FlowBatchService.BatchRequest();
        req.actionType = 'Revenue';
        req.year = 2026;
        req.month = 2;

        Test.startTest();
        try {
            FlowBatchService.executeProcess(new List<FlowBatchService.BatchRequest>{ req });
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'testExecuteProcess_Revenue ERROR: '
                + e.getMessage() + ' | ' + e.getStackTraceString());
            throw e;
        }
        Test.stopTest();

        Integer revenueJobs = [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'AllocateUserRevenueFromAccountBatch'
        ];
        System.assertEquals(1, revenueJobs,
            'Revenue branch should enqueue AllocateUserRevenueFromAccountBatch');
    }

    /**
     * @description Verifies the 'Commission' branch enqueues
     *              CommissionRateCalculationBatch. The queued job is aborted
     *              before Test.stopTest() runs it, because the batch's finish()
     *              calls Database.executeBatch on CommissionAmountUpdateBatch —
     *              letting it run would exceed the per-test executeBatch limit.
     *              Aborting prevents finish() from executing while still proving
     *              FlowBatchService dispatched correctly (AsyncApexJob row).
     */
    @isTest
    static void testExecuteProcess_Commission() {
        System.debug('testExecuteProcess_Commission START');

        FlowBatchService.BatchRequest req = new FlowBatchService.BatchRequest();
        req.actionType = 'Commission';
        req.year = 2026;
        req.month = 3;

        Test.startTest();
        try {
            FlowBatchService.executeProcess(new List<FlowBatchService.BatchRequest>{ req });
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'testExecuteProcess_Commission ERROR: '
                + e.getMessage() + ' | ' + e.getStackTraceString());
            throw e;
        }

        List<AsyncApexJob> queuedJobs = [
            SELECT Id
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'CommissionRateCalculationBatch'
            AND Status IN ('Queued', 'Preparing', 'Processing', 'Holding')
        ];
        for (AsyncApexJob job : queuedJobs) {
            System.abortJob(job.Id);
        }
        Test.stopTest();

        System.assertEquals(1, queuedJobs.size(),
            'Commission branch should enqueue CommissionRateCalculationBatch');
    }

    /**
     * @description Verifies that an unrecognized actionType is silently ignored
     *              (no batch enqueued). Covers the implicit else fall-through.
     */
    @isTest
    static void testExecuteProcess_UnknownAction() {
        System.debug('testExecuteProcess_UnknownAction START');

        FlowBatchService.BatchRequest req = new FlowBatchService.BatchRequest();
        req.actionType = 'NotAValidAction';
        req.year = 2026;
        req.month = 1;

        Test.startTest();
        try {
            FlowBatchService.executeProcess(new List<FlowBatchService.BatchRequest>{ req });
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'testExecuteProcess_UnknownAction ERROR: '
                + e.getMessage() + ' | ' + e.getStackTraceString());
            throw e;
        }
        Test.stopTest();

        Integer enqueued = [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE ApexClass.Name IN ('AllocateUserRevenueFromAccountBatch', 'CommissionRateCalculationBatch')
        ];
        System.assertEquals(0, enqueued,
            'Unknown action should not enqueue any batch');
    }
}