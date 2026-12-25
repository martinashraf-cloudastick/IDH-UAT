/**
 * Sync user–account links from commission AU to AU-for Visits, then chain AUV sharing batch.
 */
public class AuVisitsRelRefreshBatch implements Database.Batchable<sObject> {

  public Database.QueryLocator start(Database.BatchableContext bc) {
    return Database.getQueryLocator([
      SELECT Id, Account__c, User__c, Status__c, Company__c
      FROM Assigned_User__c
      WHERE Account__c != NULL
        AND User__c != NULL
        AND Status__c = 'Active'
    ]);
  }

  public void execute(Database.BatchableContext bc, List<Assigned_User__c> scope) {
  AssignedUserVisitsSyncService.enterBulkSync();
    try {
      AssignedUserVisitsSyncService.syncFromAssignedUsers(scope);
    } finally {
      AssignedUserVisitsSyncService.exitBulkSync();
    }
  }

  public void finish(Database.BatchableContext bc) {
    // Sharing is handled by SharingRecalculationScheduler (weekly) and AUV triggers on insert/update.
    // Do not chain another org-wide AssignedUserVisitsSharingBatch here (caused duplicate 9k+ chunk jobs).
  }
}