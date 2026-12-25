@IsTest(SeeAllData=false)
private class AuBulkManagerDeactivateBatchTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];

    User rep = new User(
      FirstName = 'DeactBatch',
      LastName = 'Rep',
      Email = 'deact.batch@test.com',
      Username = 'deact.batch.' + DateTime.now().getTime() + '@test.com',
      Alias = 'dactbt',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'DEACT-BATCH-REP',
      IsActive = true
    );
    insert rep;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 5; i++) {
      accounts.add(
        new Account(
          Name = 'Deact Batch Account ' + i,
          External_Id__c = 'DEACT-BATCH-ACC-' + i,
          AccountType__c = 'Corporate Lead'
        )
      );
    }
    insert accounts;

    List<Assigned_User__c> aus = new List<Assigned_User__c>();
    for (Account acc : accounts) {
      aus.add(
        new Assigned_User__c(
          Account__c = acc.Id,
          User__c = rep.Id,
          Type__c = 'Account Manager',
          Status__c = 'Active'
        )
      );
    }
    insert aus;
  }

  @IsTest
  static void deactivateBatch_deactivatesAuRecords() {
    User rep = [SELECT Id FROM User WHERE External_Id__c = 'DEACT-BATCH-REP' LIMIT 1];
    List<Account> accounts = [
      SELECT Id FROM Account WHERE Name LIKE 'Deact Batch Account%'
    ];
    List<AuBulkManagerService.AssignBatchItem> work =
      new List<AuBulkManagerService.AssignBatchItem>();
    for (Account acc : accounts) {
      work.add(new AuBulkManagerService.AssignBatchItem(rep.Id, acc.Id));
    }

    Test.startTest();
    Database.executeBatch(new AuBulkManagerDeactivateBatch(false, work), 100);
    Test.stopTest();

    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Assigned_User__c
        WHERE User__c = :rep.Id AND Status__c = 'Active'
      ]
    );
  }

  @IsTest
  static void deactivateBatch_deactivatesAuvRecords() {
    User rep = [SELECT Id FROM User WHERE External_Id__c = 'DEACT-BATCH-REP' LIMIT 1];
    Account acc = [
      SELECT Id FROM Account WHERE Name LIKE 'Deact Batch Account%' LIMIT 1
    ];
    Assigned_User__c sourceAu = [
      SELECT Id
      FROM Assigned_User__c
      WHERE User__c = :rep.Id AND Account__c = :acc.Id
      LIMIT 1
    ];
    insert new Assigned_User_Visits__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Status__c = 'Active',
      Source_Assigned_User__c = sourceAu.Id
    );

    List<AuBulkManagerService.AssignBatchItem> work = new List<AuBulkManagerService.AssignBatchItem>{
      new AuBulkManagerService.AssignBatchItem(rep.Id, acc.Id)
    };

    Test.startTest();
    Database.executeBatch(new AuBulkManagerDeactivateBatch(true, work), 100);
    Test.stopTest();

    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Assigned_User_Visits__c
        WHERE User__c = :rep.Id AND Account__c = :acc.Id AND Status__c = 'Active'
      ]
    );
  }
}