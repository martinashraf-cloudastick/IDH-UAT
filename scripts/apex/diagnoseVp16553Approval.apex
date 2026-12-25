Id planId = [SELECT Id FROM Visit_Plan__c WHERE Name = 'VP-16553' LIMIT 1].Id;
Visit_Plan__c plan = [
  SELECT Id, Name, Status__c, OwnerId
  FROM Visit_Plan__c
  WHERE Id = :planId
];
Id repId = plan.OwnerId;

List<Visit_Plan_Item__c> items = [
  SELECT Account__c, Planned_Date__c
  FROM Visit_Plan_Item__c
  WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
];

Set<Id> accountIds = new Set<Id>();
for (Visit_Plan_Item__c item : items) {
  accountIds.add(item.Account__c);
}

Set<String> existingKeys = new Set<String>();
for (Visit__c v : [
  SELECT Account__c, Visit_Date__c
  FROM Visit__c
  WHERE Assigned_To__c = :repId AND Account__c IN :accountIds
]) {
  existingKeys.add(
    String.valueOf(v.Account__c) + '|' + String.valueOf(v.Visit_Date__c.dateGmt())
  );
}

Integer conflicts = 0;
for (Visit_Plan_Item__c item : items) {
  String key =
    String.valueOf(item.Account__c) + '|' + String.valueOf(item.Planned_Date__c.dateGmt());
  if (existingKeys.contains(key)) {
    conflicts++;
  }
}

User rep = [SELECT ManagerId, Name FROM User WHERE Id = :repId];
System.debug(
  'VP16553 items=' +
    items.size() +
    ' conflicts=' +
    conflicts +
    ' repManager=' +
    rep.ManagerId
);
