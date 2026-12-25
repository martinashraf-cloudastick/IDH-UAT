/**
 * Nightly job: materialize visits for approved visit plans still missing Visit__c rows.
 */
global class VisitPlanApprovedMaterializeSchedulable implements Schedulable {
  global void execute(SchedulableContext context) {
    List<AsyncApexJob> running = [
      SELECT Id
      FROM AsyncApexJob
      WHERE JobType = 'BatchApex'
        AND Status IN ('Processing', 'Preparing', 'Queued', 'Holding')
        AND ApexClass.Name = 'VisitPlanApprovedMaterializeBatch'
    ];
    if (!running.isEmpty()) {
      return;
    }
    Database.executeBatch(new VisitPlanApprovedMaterializeBatch(), 1);
  }
}