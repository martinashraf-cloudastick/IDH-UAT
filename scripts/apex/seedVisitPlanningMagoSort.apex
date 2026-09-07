Id johnId = [SELECT Id FROM User WHERE Username = 'johnnaguib8@gmail.com.devm' LIMIT 1].Id;

List<Account> accounts = [
  SELECT Id, Name, External_Id__c, External_Id_Clean_Region__c
  FROM Account
  WHERE Id IN (SELECT Account__c FROM Assigned_User_Visits__c WHERE User__c = :johnId)
  ORDER BY Name
];

Integer index = 1;
List<Account> accountsToUpdate = new List<Account>();
for (Account acc : accounts) {
  String suffix = index < 10 ? '0' : '';
  String extId = 'MAGOSORT' + suffix + String.valueOf(index) + '_SORT';
  accountsToUpdate.add(new Account(Id = acc.Id, External_Id__c = extId));
  index++;
}
update accountsToUpdate;

accounts = [
  SELECT Id, Name, External_Id__c, External_Id_Clean__c, External_Id_Clean_Region__c
  FROM Account
  WHERE Id IN (SELECT Account__c FROM Assigned_User_Visits__c WHERE User__c = :johnId)
  ORDER BY External_Id__c
];

String revenueField = 'AlMokhtabar_Revenue__c';

Integer priorMonth = 7;
Integer currentMonth = 8;
Integer planYear = 2026;
Decimal priorBase = 200;

List<AccountTargetRevenue__c> atrToUpsert = new List<AccountTargetRevenue__c>();
index = 1;
for (Account acc : accounts) {
  Decimal growthRatio = 0.25 + (index - 1) * 0.08;
  Decimal currentRevenue = priorBase * growthRatio;

  Map<String, AccountTargetRevenue__c> existingByKey = new Map<String, AccountTargetRevenue__c>();
  for (AccountTargetRevenue__c existing : [
    SELECT Id, Month__c, Year__c, Type__c
    FROM AccountTargetRevenue__c
    WHERE
      Account__c = :acc.Id
      AND Type__c = 'Month'
      AND Year__c = :planYear
      AND Month__c IN (:priorMonth, :currentMonth)
  ]) {
    existingByKey.put(String.valueOf(existing.Month__c), existing);
  }

  AccountTargetRevenue__c priorAtr = existingByKey.containsKey(String.valueOf(priorMonth))
    ? existingByKey.get(String.valueOf(priorMonth))
    : new AccountTargetRevenue__c(
        Account__c = acc.Id,
        Year__c = planYear,
        Month__c = priorMonth,
        Type__c = 'Month'
      );
  priorAtr.put(revenueField, priorBase);

  AccountTargetRevenue__c currentAtr = existingByKey.containsKey(String.valueOf(currentMonth))
    ? existingByKey.get(String.valueOf(currentMonth))
    : new AccountTargetRevenue__c(
        Account__c = acc.Id,
        Year__c = planYear,
        Month__c = currentMonth,
        Type__c = 'Month'
      );
  currentAtr.put(revenueField, currentRevenue);

  atrToUpsert.add(priorAtr);
  atrToUpsert.add(currentAtr);
  index++;
}

upsert atrToUpsert;

VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 6));
VisitMonthlyPlanningService.PlanningDataResult result = VisitMonthlyPlanningService.loadPlanningData(
  johnId
);

System.debug('Expected sort order (lowest MAGO% growth ratio first):');
for (VisitMonthlyPlanningService.AccountPlanningRow row : result.accounts) {
  System.debug(
    row.accountName +
      ' | ext=' +
      row.externalId +
      ' | growth=' +
      row.priorityGrowth +
      ' | region=' +
      row.externalIdCleanRegion
  );
}
