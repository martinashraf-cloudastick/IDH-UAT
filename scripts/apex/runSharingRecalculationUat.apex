// One-time full hierarchy sharing rebuild in UAT (same jobs as SharingRecalculationScheduler).
// Run as admin once after View All / Private changes or before UAT sign-off.
// Setup → Apex Jobs: monitor Visit, Account (AU), Assigned User, Account Activity batches.
// Do not start a second run while batches are still Queued/Processing.

List<AsyncApexJob> running = [
    SELECT Id, ApexClass.Name, Status
    FROM AsyncApexJob
    WHERE JobType = 'BatchApex'
    AND Status IN ('Processing', 'Preparing', 'Queued')
    AND ApexClass.Name IN (
        'VisitSharingRecalculationbatch',
        'AccountSharingRecalculationBatch',
        'AssignedUserRecordSharingBatch',
        'AssignedUserVisitsSharingBatch',
        'AccountActivitySharingRecalculationBatch'
    )
];
if (!running.isEmpty()) {
    System.debug('Aborting: sharing recalculation batches already active: ' + running);
} else {
    Id visitJob = Database.executeBatch(new VisitSharingRecalculationbatch(), 50);
    Id accountJob = Database.executeBatch(new AccountSharingRecalculationBatch(), 35);
    Id auJob = Database.executeBatch(new AssignedUserRecordSharingBatch(), 50);
    Id auvJob = Database.executeBatch(new AssignedUserVisitsSharingBatch(), 50);
    Id aaJob = Database.executeBatch(new AccountActivitySharingRecalculationBatch(), 50);
    System.debug('Started visit=' + visitJob + ' account=' + accountJob + ' au=' + auJob + ' auv=' + auvJob + ' aa=' + aaJob);
}