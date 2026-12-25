List<Id> planItemIds = new List<Id>{
  'a30NM00E6WKYfkaYUD',
  'a30NM00E6VSDMlgYUH',
  'a30NM00E6VizwtgYUA',
  'a30NM00E6Vd6uDsYUI',
  'a30NM00E6VfLN1wYUG',
  'a30NM00E6VXlQiKYUV',
  'a30NM00E6VoszZUYUY',
  'a30NM00E6VbYOs8YUG',
  'a30NM00E6Vmmv3UYUQ',
  'a30NM00E6VjTJuuYUG',
  'a30NM00E6VjCXKmYUO',
  'a30NM00E6Vi3CrEYUU',
  'a30NM00E6VennrgYUA',
  'a30NM00E6VhuoZAYUY',
  'a30NM00E6VfHAsuYUG',
  'a30NM00E6VmB9kCYUS',
  'a30NM00E6VkceOSYUY',
  'a30NM00E6Vfc9c4YUA',
  'a30NM00E6VqAiL6YUK',
  'a30NM00E6VfTlK0YUK',
  'a30NM00E6VdvFyGYUU',
  'a30NM00E6VptvkyYUA',
  'a30NM00E6VoTohIYUS',
  'a30NM00E6VfgLl6YUE',
  'a30NM00E6VmJY2GYUW',
  'a30NM00E6WAGtbgYUD',
  'a30NM00E6VnKUDkYUO',
  'a30NM00E6WGu5sqYUB',
  'a30NM00E6Ve3eGKYUY',
  'a30NM00E6W18RwKYUU',
  'a30NM00E6VnC5vgYUC',
  'a30NM00E6Vl1pGeYUI',
  'a30NM00E6VeOczUYUS',
  'a30NM00E6VrWdFkYUK',
  'a30NM00E6WJPLH2YUP',
  'a30NM00E6VjGjToYUK',
  'a30NM00E6WJg7rAYUR',
  'a30NM00E6VlMnzoYUC',
  'a30NM00E6VeSp8WYUS',
  'a30NM00E6VzExrQYUS',
  'a30NM00E6Vd2i4qYUA',
  'a30NM00E6VgDuvMYUS',
  'a30NM00E6VqqfnQYUQ',
  'a30NM00E6VclvUiYUI',
  'a30NM00E6VcV8uaYUC',
  'a30NM00E6VbLoR2YUK',
  'a30NM00E6WCdkhoYUB',
  'a30NM00E6VhAexoYUC',
  'a30NM00E6VhJ3FsYUK',
  'a30NM00E6VzRYIWYU4',
  'a30NM00E6VinMSaYUM',
  'a30NM00E6VlZOQuYUO',
  'a30NM00E6VdRsx2YUC',
  'a30NM00E6VeX1HYYU0',
  'a30NM00E6VplXSuYUM',
  'a30NM00Eq7kNL9IYEW',
  'a30NM00E6Vfok3AYUQ',
  'a30NM00E6VnX4eqYUC',
  'a30NM00Eot0yIAeYEM',
  'a30NM00E6VqZtDIYU0',
  'a30NM00E6VmaKcOYUU',
  'a30NM00E6VhiE84YUE',
  'a30NM00E6WInZxkYUF',
  'a30NM00E6VoHEGCYU4'
};
Set<Id> repIds = new Set<Id>();
Map<Id, Visit_Plan_Item__c> itemsById = new Map<Id, Visit_Plan_Item__c>([
  SELECT Id, Account__c, Planned_Date__c, Visit_Plan__c, Visit_Plan__r.OwnerId
  FROM Visit_Plan_Item__c
  WHERE Id IN :planItemIds
]);
Set<Id> accountIds = new Set<Id>();
for (Visit_Plan_Item__c item : itemsById.values()) {
  if (item.Account__c != null) {
    accountIds.add(item.Account__c);
  }
  if (item.Visit_Plan__r.OwnerId != null) {
    repIds.add(item.Visit_Plan__r.OwnerId);
  }
}
Map<String, Id> visitByKey = new Map<String, Id>();
for (Visit__c v : [
  SELECT Id, Account__c, Visit_Date__c, Assigned_To__c, Visit_Type__c, CreatedDate
  FROM Visit__c
  WHERE
    Assigned_To__c IN :repIds
    AND Account__c IN :accountIds
    AND Visit_Type__c = 'Planned (Automatically)'
]) {
  if (v.Account__c == null || v.Visit_Date__c == null) {
    continue;
  }
  String key =
    String.valueOf(v.Assigned_To__c) +
    '|' +
    String.valueOf(v.Account__c) +
    '|' +
    String.valueOf(v.Visit_Date__c.dateGmt());
  visitByKey.put(key, v.Id);
}
Integer missing = 0;
Integer hasVisit = 0;
for (Id itemId : planItemIds) {
  Visit_Plan_Item__c item = itemsById.get(itemId);
  if (item == null) {
    missing++;
    System.debug('MISSING_ITEM ' + itemId);
    continue;
  }
  Id repId = item.Visit_Plan__r.OwnerId;
  String key =
    String.valueOf(repId) +
    '|' +
    String.valueOf(item.Account__c) +
    '|' +
    String.valueOf(item.Planned_Date__c.dateGmt());
  if (visitByKey.containsKey(key)) {
    hasVisit++;
  } else {
    missing++;
    System.debug('NO_VISIT ' + itemId + ' account=' + item.Account__c + ' day=' + item.Planned_Date__c.dateGmt());
  }
}
System.debug('SUMMARY total=' + planItemIds.size() + ' withVisit=' + hasVisit + ' withoutVisit=' + missing);