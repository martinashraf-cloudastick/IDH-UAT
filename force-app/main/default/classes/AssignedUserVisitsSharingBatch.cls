/**
 * Rebuilds manual shares on Assigned_User_Visits__c and related visit access for those accounts.
 * Processes by Account (not per AUV row) so visit sharing runs once per account per chunk.
 *
 * AUV manual shares must cover every active assignment (Monthly Visit Planning is with sharing).
 * Visit__c sharing uses a 30-day lookback only.
 */
public without sharing class AssignedUserVisitsSharingBatch implements Database.Batchable<sObject> {

  /** Accounts per execute (each account's AUV rows + last-30-day visit shares in one pass). */
  public static final Integer SCOPE_SIZE = 10;

  private Id targetUserId;

  public AssignedUserVisitsSharingBatch() {
  }

  public AssignedUserVisitsSharingBatch(Id targetUserId) {
    this.targetUserId = targetUserId;
  }

  public Database.QueryLocator start(Database.BatchableContext bc) {
    if (targetUserId != null) {
      return Database.getQueryLocator([
        SELECT Id
        FROM Account
        WHERE Id IN (
          SELECT Account__c
          FROM Assigned_User_Visits__c
          WHERE User__c = :targetUserId
            AND Status__c = 'Active'
            AND User__r.IsActive = TRUE
            AND Account__c != NULL
        )
      ]);
    }

    return Database.getQueryLocator([
      SELECT Id
      FROM Account
      WHERE Id IN (
        SELECT Account__c
        FROM Assigned_User_Visits__c
        WHERE Status__c = 'Active'
          AND User__r.IsActive = TRUE
          AND User__c != NULL
          AND Account__c != NULL
      )
    ]);
  }

  public void execute(Database.BatchableContext bc, List<Account> scope) {
    if (scope == null || scope.isEmpty()) {
      return;
    }
    Set<Id> accountIds = new Set<Id>();
    for (Account acc : scope) {
      if (acc.Id != null) {
        accountIds.add(acc.Id);
      }
    }
    if (accountIds.isEmpty()) {
      return;
    }

    List<Assigned_User_Visits__c> auvScope = [
      SELECT Id, User__c, Account__c, Account__r.AccountType__c, Status__c
      FROM Assigned_User_Visits__c
      WHERE Account__c IN :accountIds
        AND Status__c = 'Active'
        AND User__c != NULL
        AND User__r.IsActive = TRUE
    ];
    if (targetUserId != null) {
      List<Assigned_User_Visits__c> userScoped = new List<Assigned_User_Visits__c>();
      for (Assigned_User_Visits__c auv : auvScope) {
        if (auv.User__c == targetUserId) {
          userScoped.add(auv);
        }
      }
      auvScope = userScoped;
    }
    if (auvScope.isEmpty()) {
      return;
    }

    AssignedUserVisitsSharingHelper.deleteManualShares(auvScope);
    AssignedUserVisitsSharingHelper.giveAccess(auvScope);

    DateTime lookbackStart = VisitHelperClass.bulkVisitSharingLookbackStart();
    Set<Id> visitShareAccountIds = new Set<Id>();
    for (Visit__c visit : [
      SELECT Account__c
      FROM Visit__c
      WHERE Account__c IN :accountIds
        AND Visit_Date__c >= :lookbackStart
        AND Account__c != NULL
    ]) {
      visitShareAccountIds.add(visit.Account__c);
    }
    if (!visitShareAccountIds.isEmpty()) {
      VisitHelperClass.giveVisitAccessFromAccounts(visitShareAccountIds);
    }
  }

  public void finish(Database.BatchableContext bc) {
  }
}