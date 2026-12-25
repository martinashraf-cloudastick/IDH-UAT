Id repId = '005a3000000XXemAAG';

Map<Id, DateTime> visitDateByAccount = new Map<Id, DateTime>();
for (Visit__c visit : [
  SELECT Account__c, Visit_Date__c
  FROM Visit__c
  WHERE
    Assigned_To__c = :repId
    AND Visit_Type__c = 'Planned (Automatically)'
    AND Account__c != NULL
    AND Visit_Date__c != NULL
]) {
  visitDateByAccount.put(visit.Account__c, visit.Visit_Date__c);
}

List<Visit_Plan__c> plans = [
  SELECT Id, Plan_Year__c, Plan_Month__c
  FROM Visit_Plan__c
  WHERE OwnerId = :repId
];

Map<Id, Visit_Plan__c> planById = new Map<Id, Visit_Plan__c>(plans);
Set<Id> planIds = planById.keySet();

List<Visit_Plan_Item__c> toUpdate = new List<Visit_Plan_Item__c>();
for (Visit_Plan_Item__c item : [
  SELECT Id, Account__c, Planned_Date__c, Visit_Plan__c
  FROM Visit_Plan_Item__c
  WHERE Visit_Plan__c IN :planIds
]) {
  if (item.Account__c == null) {
    continue;
  }
  DateTime approvedDate = visitDateByAccount.get(item.Account__c);
  Visit_Plan__c plan = planById.get(item.Visit_Plan__c);
  if (approvedDate == null || plan == null) {
    if (item.Planned_Date__c != null) {
      item.Planned_Date__c = null;
      toUpdate.add(item);
    }
    continue;
  }
  Integer visitYear = approvedDate.yearGmt();
  Integer visitMonth = approvedDate.monthGmt();
  DateTime targetDate =
    plan.Plan_Year__c == visitYear && plan.Plan_Month__c == visitMonth
      ? approvedDate
      : null;
  if (item.Planned_Date__c != targetDate) {
    item.Planned_Date__c = targetDate;
    toUpdate.add(item);
  }
}

if (!toUpdate.isEmpty()) {
  update toUpdate;
}

System.debug(
  'Repaired ' +
  toUpdate.size() +
  ' plan items; materialized visits=' +
  visitDateByAccount.size()
);
