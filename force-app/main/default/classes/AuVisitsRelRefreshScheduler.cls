/**
 * Schedules nightly refresh of commission AU → AU-for Visits relationships and sharing.
 */
global class AuVisitsRelRefreshScheduler implements Schedulable {

  global void execute(SchedulableContext sc) {
    List<AsyncApexJob> running = [
      SELECT Id
      FROM AsyncApexJob
      WHERE JobType = 'BatchApex'
        AND Status IN ('Processing', 'Preparing', 'Queued')
        AND ApexClass.Name = 'AuVisitsRelRefreshBatch'
    ];
    if (!running.isEmpty()) {
      return;
    }
    Database.executeBatch(new AuVisitsRelRefreshBatch(), 25);
  }
}