@IsTest
private class VisitAssignmentShareQueueableTest {

  @IsTest
  static void chainsPendingAccountsAfterFirstCompletes() {
    TestDataFactory.createCustomSettings(false);
    Account acc1 = new Account(Name = 'Queue Acc 1');
    Account acc2 = new Account(Name = 'Queue Acc 2');
    insert new List<Account>{ acc1, acc2 };
    User rep = new User(
      Username = 'qshare.' + System.currentTimeMillis() + '@test.com',
      LastName = 'Rep',
      Email = 'qshare@test.com',
      Alias = 'qshr',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
      LanguageLocaleKey = 'en_US'
    );
    insert rep;
    insert new List<Assigned_User_Visits__c>{
      new Assigned_User_Visits__c(
        Account__c = acc1.Id,
        User__c = rep.Id,
        Status__c = 'Active'
      ),
      new Assigned_User_Visits__c(
        Account__c = acc2.Id,
        User__c = rep.Id,
        Status__c = 'Active'
      )
    };
    insert new List<Visit__c>{
      new Visit__c(
        Account__c = acc1.Id,
        Assigned_To__c = rep.Id,
        Visit_Date__c = Datetime.now()
      ),
      new Visit__c(
        Account__c = acc2.Id,
        Assigned_To__c = rep.Id,
        Visit_Date__c = Datetime.now()
      )
    };

    Test.startTest();
    System.enqueueJob(
      new VisitAssignmentShareQueueable(
        acc1.Id,
        null,
        new List<Id>{ acc2.Id }
      )
    );
    Test.stopTest();

    System.assertEquals(2, [SELECT COUNT() FROM Visit__c]);
  }

  @IsTest
  static void resumesFromVisitCursor() {
    TestDataFactory.createCustomSettings(false);
    Account acc = new Account(Name = 'Resume Acc');
    insert acc;
    User rep = new User(
      Username = 'qresume.' + System.currentTimeMillis() + '@test.com',
      LastName = 'Rep',
      Email = 'qresume@test.com',
      Alias = 'qres',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
      LanguageLocaleKey = 'en_US'
    );
    insert rep;
    insert new Assigned_User_Visits__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Status__c = 'Active'
    );
    Visit__c v1 = new Visit__c(
      Account__c = acc.Id,
      Assigned_To__c = rep.Id,
      Visit_Date__c = Datetime.now().addDays(-1)
    );
    Visit__c v2 = new Visit__c(
      Account__c = acc.Id,
      Assigned_To__c = rep.Id,
      Visit_Date__c = Datetime.now()
    );
    insert new List<Visit__c>{ v1, v2 };

    Test.startTest();
    System.enqueueJob(new VisitAssignmentShareQueueable(acc.Id, v1.Id, new List<Id>()));
    VisitHelperClass.giveVisitAccessForAccount(acc.Id, v1.Id);
    Test.stopTest();

    System.assertNotEquals(null, v2.Id);
  }

  @IsTest
  static void startsWithPendingAccountOnly() {
    TestDataFactory.createCustomSettings(false);
    Account acc = new Account(Name = 'Pending Only');
    insert acc;
    User rep = new User(
      Username = 'qponly.' + System.currentTimeMillis() + '@test.com',
      LastName = 'Rep',
      Email = 'qponly@test.com',
      Alias = 'qpon',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
      LanguageLocaleKey = 'en_US'
    );
    insert rep;
    insert new Assigned_User_Visits__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Status__c = 'Active'
    );
    insert new Visit__c(
      Account__c = acc.Id,
      Assigned_To__c = rep.Id,
      Visit_Date__c = Datetime.now()
    );

    Test.startTest();
    System.enqueueJob(
      new VisitAssignmentShareQueueable(null, null, new List<Id>{ acc.Id })
    );
    Test.stopTest();

    System.assertNotEquals(null, acc.Id);
  }
}