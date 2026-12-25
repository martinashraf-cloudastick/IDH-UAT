// Schedules two batch jobs, each with batch size 2000
global class SharingRecalculationScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {

        // Run Visit Sharing Recalculation Batch
        Database.executeBatch(
            new VisitSharingRecalculationbatch(),
            50
        );

        // Run Account Sharing Recalculation Batch
        Database.executeBatch(
            new AccountSharingRecalculationBatch(),
            35
        );

        Database.executeBatch(
            new AccountSharingFromVisitAssignmentsBatch(),
            35
        );
                // Run Assigned user Sharing Recalculation Batch
        Database.executeBatch(
            new AssignedUserRecordSharingBatch(),
            50
        );

        Database.executeBatch(
            new AssignedUserVisitsSharingBatch(),
            AssignedUserVisitsSharingBatch.SCOPE_SIZE
        );

        Database.executeBatch(
            new AccountActivitySharingRecalculationBatch(),
            50
        );
    }
}