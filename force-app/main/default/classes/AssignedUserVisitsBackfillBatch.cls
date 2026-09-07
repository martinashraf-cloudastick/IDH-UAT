/**
 * One-time / scheduled backfill of Assigned_User_Visits__c from commission AUs.
 */
public class AssignedUserVisitsBackfillBatch implements Database.Batchable<SObject>, Database.Stateful {
  public Database.QueryLocator start(Database.BatchableContext bc) {
    return Database.getQueryLocator([
      SELECT Id, Account__c, User__c, Status__c, Company__c
      FROM Assigned_User__c
      WHERE Account__c != NULL AND User__c != NULL
    ]);
  }

  public void execute(Database.BatchableContext bc, List<Assigned_User__c> scope) {
    AssignedUserVisitsSyncService.syncFromAssignedUsers(scope);
  }

  public void finish(Database.BatchableContext bc) {
  }
}
