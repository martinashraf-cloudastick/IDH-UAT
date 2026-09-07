Account acc = [SELECT Id FROM Account LIMIT 1];
AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
  Account__c = acc.Id,
  Year__c = 2026,
  Month__c = 7,
  Type__c = 'Month',
  AlMokhtabarWalkInRevenue__c = 100
);
// dry-run compile only
System.debug(atr);
