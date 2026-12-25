@IsTest(SeeAllData=false)
private class AuBulkManagerAssignBatchTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];

    User targetUser = new User(
      FirstName = 'AssignBatch',
      LastName = 'Target',
      Email = 'assign.batch.target@test.com',
      Username = 'assign.batch.' + DateTime.now().getTime() + '@test.com',
      Alias = 'asgbat',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'ASSIGN-BATCH-TGT',
      IsActive = true
    );
    insert targetUser;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 5; i++) {
      accounts.add(
        new Account(
          Name = 'Assign Batch Account ' + i,
          External_Id__c = 'ASSIGN-BATCH-ACC-' + i,
          AccountType__c = 'Corporate Lead'
        )
      );
    }
    insert accounts;
  }

  @IsTest
  static void assignBatch_createsAuRecords() {
    User targetUser = [SELECT Id FROM User WHERE External_Id__c = 'ASSIGN-BATCH-TGT' LIMIT 1];
    List<Account> accounts = [
      SELECT Id FROM Account WHERE Name LIKE 'Assign Batch Account%'
    ];
    List<AuBulkManagerService.AssignBatchItem> work =
      new List<AuBulkManagerService.AssignBatchItem>();
    for (Account acc : accounts) {
      work.add(new AuBulkManagerService.AssignBatchItem(targetUser.Id, acc.Id));
    }

    Test.startTest();
    Id jobId = Database.executeBatch(
      new AuBulkManagerAssignBatch(false, work),
      100
    );
    Test.stopTest();

    Assert.isNotNull(jobId);
    List<Assigned_User__c> created = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :targetUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(accounts.size(), created.size());
  }

  @IsTest
  static void assignBatch_createsAuvRecords() {
    User targetUser = [SELECT Id FROM User WHERE External_Id__c = 'ASSIGN-BATCH-TGT' LIMIT 1];
    Account acc = [
      SELECT Id FROM Account WHERE Name LIKE 'Assign Batch Account%' LIMIT 1
    ];
    Assigned_User__c sourceAu = new Assigned_User__c(
      Account__c = acc.Id,
      User__c = targetUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );
    insert sourceAu;

    List<AuBulkManagerService.AssignBatchItem> work = new List<AuBulkManagerService.AssignBatchItem>{
      new AuBulkManagerService.AssignBatchItem(targetUser.Id, acc.Id)
    };

    Test.startTest();
    Database.executeBatch(new AuBulkManagerAssignBatch(true, work), 100);
    Test.stopTest();

    List<Assigned_User_Visits__c> visits = [
      SELECT Id FROM Assigned_User_Visits__c
      WHERE User__c = :targetUser.Id AND Account__c = :acc.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(1, visits.size());
  }
}