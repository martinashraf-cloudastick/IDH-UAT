/**
 * Grants Account Read to reps (and managers) for AU-for Visits assignments that do not
 * have an active commission Assigned_User__c on the same account.
 */
public without sharing class AccountSharingFromVisitAssignmentsBatch implements Database.Batchable<sObject> {

  private Id targetUserId;

  public AccountSharingFromVisitAssignmentsBatch() {
  }

  public AccountSharingFromVisitAssignmentsBatch(Id targetUserId) {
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
            AND Account__c != NULL
        )
        AND Id NOT IN (
          SELECT Account__c
          FROM Assigned_User__c
          WHERE Status__c != 'Inactive'
            AND User__r.IsActive = TRUE
            AND Account__c != NULL
        )
    ]);
  }

  public void execute(Database.BatchableContext bc, List<Account> scope) {
    if (scope == null || scope.isEmpty()) {
      return;
    }
    Set<Id> scopeAccountIds = new Set<Id>();
    for (Account acc : scope) {
      if (acc.Id != null) {
        scopeAccountIds.add(acc.Id);
      }
    }
    List<Assigned_User_Visits__c> visitAssignments = [
      SELECT User__c, Account__c, Status__c, Account__r.AccountType__c
      FROM Assigned_User_Visits__c
      WHERE Account__c IN :scopeAccountIds
        AND Status__c = 'Active'
        AND User__c != NULL
        AND User__r.IsActive = TRUE
    ];
    if (targetUserId != null) {
      List<Assigned_User_Visits__c> userScoped = new List<Assigned_User_Visits__c>();
      for (Assigned_User_Visits__c auv : visitAssignments) {
        if (auv.User__c == targetUserId) {
          userScoped.add(auv);
        }
      }
      visitAssignments = userScoped;
    }
    if (visitAssignments.isEmpty()) {
      return;
    }
    AssignedUserHelperclass.deleteManualAccountSharesForAccountIds(scopeAccountIds);
    AssignedUserHelperclass.giveAccountAccessFromVisitAssignments(visitAssignments);
  }

  public void finish(Database.BatchableContext bc) {
  }
}