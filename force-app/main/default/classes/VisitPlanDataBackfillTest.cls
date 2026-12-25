@IsTest
private class VisitPlanDataBackfillTest {
  @IsTest
  static void backfillRepAndManager_setsUserAndManagerFromOwner() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrbf' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrbf' + token + '@test.com',
      External_Id__c = 'MGRBF_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repbf' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repbf' + token + '@test.com',
      External_Id__c = 'REPBF_' + token,
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      OwnerId = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Submitted'
    );
    insert plan;

    Test.startTest();
    VisitPlanDataBackfill.Result result = VisitPlanDataBackfill.backfillRepAndManager();
    Test.stopTest();

    System.assertEquals(1, result.updated);
    plan = [
      SELECT User__c, Manager__c
      FROM Visit_Plan__c
      WHERE Id = :plan.Id
    ];
    System.assertEquals(rep.Id, plan.User__c);
    System.assertEquals(manager.Id, plan.Manager__c);
  }
}
