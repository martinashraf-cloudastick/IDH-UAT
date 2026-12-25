@IsTest(SeeAllData=false)
private class AuBulkManagerTransferBatchTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];

    User fromUser = new User(
      FirstName = 'BatchFrom',
      LastName = 'Rep',
      Email = 'batch.from@test.com',
      Username = 'batch.from.' + DateTime.now().getTime() + '@test.com',
      Alias = 'btfrom',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'BATCH-FROM',
      IsActive = true
    );
    insert fromUser;

    User toUser = new User(
      FirstName = 'BatchTo',
      LastName = 'Rep',
      Email = 'batch.to@test.com',
      Username = 'batch.to.' + DateTime.now().getTime() + '@test.com',
      Alias = 'btto',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'BATCH-TO',
      IsActive = true
    );
    insert toUser;

    Account acc = new Account(
      Name = 'Batch Transfer Account',
      External_Id__c = 'BATCH-ACC',
      AccountType__c = 'Corporate Lead'
    );
    insert acc;

    insert new Assigned_User__c(
      Account__c = acc.Id,
      User__c = fromUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );
  }

  @IsTest
  static void transferBatch_movesActiveAu() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = [SELECT Id FROM User WHERE Email = 'batch.from@test.com' LIMIT 1];
    User toUser = [SELECT Id FROM User WHERE Email = 'batch.to@test.com' LIMIT 1];
    Account acc = [SELECT Id FROM Account WHERE Name = 'Batch Transfer Account' LIMIT 1];
    Assigned_User__c au = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc.Id
      LIMIT 1
    ];

    Test.startTest();
    AuBulkManagerTransferBatch batch = new AuBulkManagerTransferBatch(
      fromUser.Id,
      toUser.Id,
      false,
      new List<Id>{ au.Id }
    );
    Database.executeBatch(batch, 1);
    Test.stopTest();

    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Assigned_User__c
        WHERE User__c = :fromUser.Id AND Account__c = :acc.Id AND Status__c = 'Active'
      ]
    );
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Assigned_User__c
        WHERE User__c = :toUser.Id AND Account__c = :acc.Id AND Status__c = 'Active'
      ]
    );
  }

  @IsTest
  static void transferBatch_movesActiveAuv() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = [SELECT Id FROM User WHERE Email = 'batch.from@test.com' LIMIT 1];
    User toUser = [SELECT Id FROM User WHERE Email = 'batch.to@test.com' LIMIT 1];
    Account acc = [SELECT Id FROM Account WHERE Name = 'Batch Transfer Account' LIMIT 1];
    Assigned_User__c au = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c visit = new Assigned_User_Visits__c(
      Account__c = acc.Id,
      User__c = fromUser.Id,
      Status__c = 'Active',
      Source_Assigned_User__c = au.Id
    );
    insert visit;

    Test.startTest();
    Database.executeBatch(
      new AuBulkManagerTransferBatch(
        fromUser.Id,
        toUser.Id,
        true,
        new List<Id>{ visit.Id }
      ),
      1
    );
    Test.stopTest();

    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Assigned_User_Visits__c
        WHERE Id = :visit.Id AND Status__c = 'Active'
      ]
    );
  }
}