@IsTest
private class VisitPlanApprovalVisitQueueableTest {

  @IsTest
  static void execute_inactiveRep_usesManagerAsOwnerWithoutFailing() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrinactive' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrinactive' + token + '@test.com',
      External_Id__c = 'MGRINACT_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repinactive' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repinactive' + token + '@test.com',
      External_Id__c = 'REPINACT_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Inactive Rep Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'REPINACT_ACC_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;

    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Approved',
      Approved_By__c = manager.Id,
      Approved_Date__c = System.now()
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = Datetime.newInstanceGmt(2026, 10, 15, 9, 0, 0)
    );

    rep.IsActive = false;
    update rep;

    Test.startTest();
    new VisitPlanApprovalVisitQueueable(plan.Id).execute(null);
    Test.stopTest();

    List<Visit__c> visits = [
      SELECT OwnerId, Assigned_To__c
      FROM Visit__c
      WHERE Assigned_To__c = :rep.Id
    ];
    System.assertEquals(1, visits.size());
    System.assertEquals(manager.Id, visits[0].OwnerId);
    System.assertEquals(rep.Id, visits[0].Assigned_To__c);
  }

  @IsTest
  static void execute_noActiveOwner_skipsInsertWithoutError() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reponly' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reponly' + token + '@test.com',
      External_Id__c = 'REPONLY_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Approved',
      Approved_By__c = rep.Id,
      Approved_Date__c = System.now()
    );
    insert plan;

    rep.IsActive = false;
    update rep;

    Test.startTest();
    new VisitPlanApprovalVisitQueueable(plan.Id).execute(null);
    Test.stopTest();

    System.assertEquals(0, [SELECT COUNT() FROM Visit__c]);
  }
}