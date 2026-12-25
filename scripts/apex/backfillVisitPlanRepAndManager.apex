List<Visit_Plan__c> plans = [
  SELECT Id, Name, OwnerId, User__c, Manager__c, Status__c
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

System.debug(
  'BACKFILL scanned=' +
    plans.size() +
    ' updated=' +
    toUpdate.size()
);
