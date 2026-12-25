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
                // Run Assigned user Sharing Recalculation Batch
        Database.executeBatch(
            new AssignedUserRecordSharingBatch(),
            50
        );

        Database.executeBatch(
            new AssignedUserVisitsSharingBatch(),
            50
        );

        Database.executeBatch(
            new AccountActivitySharingRecalculationBatch(),
            50
        );
    }
}