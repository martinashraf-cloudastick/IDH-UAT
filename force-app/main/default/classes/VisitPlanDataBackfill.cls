/**
 * One-time style backfill for Visit_Plan__c rep/manager lookups on legacy rows.
 */
public without sharing class VisitPlanDataBackfill {
  public class Result {
    @AuraEnabled public Integer scanned { get; set; }
    @AuraEnabled public Integer updated { get; set; }
  }

  public static Result backfillRepAndManager() {
    List<Visit_Plan__c> plans = [
      SELECT Id, OwnerId, User__c, Manager__c, Status__c
      FROM Visit_Plan__c
      WHERE Status__c IN ('Draft', 'Submitted', 'Approved', 'Rejected')
    ];

    Set<Id> repIds = new Set<Id>();
    for (Visit_Plan__c plan : plans) {
      Id repId = plan.User__c != null ? plan.User__c : plan.OwnerId;
      if (repId != null) {
        repIds.add(repId);
      }
    }

    Map<Id, User> repsById = new Map<Id, User>(
      [SELECT Id, ManagerId FROM User WHERE Id IN :repIds]
    );

    List<Visit_Plan__c> toUpdate = new List<Visit_Plan__c>();
    for (Visit_Plan__c plan : plans) {
      Id repId = plan.User__c != null ? plan.User__c : plan.OwnerId;
      if (repId == null) {
        continue;
      }
      Boolean changed = false;
      if (plan.User__c == null) {
        plan.User__c = repId;
        changed = true;
      }
      if (plan.Manager__c == null && repsById.containsKey(repId)) {
        Id managerId = repsById.get(repId).ManagerId;
        if (managerId != null) {
          plan.Manager__c = managerId;
          changed = true;
        }
      }
      if (changed) {
        toUpdate.add(plan);
      }
    }

    if (!toUpdate.isEmpty()) {
      update toUpdate;
    }

    Result result = new Result();
    result.scanned = plans.size();
    result.updated = toUpdate.size();
    return result;
  }
}
