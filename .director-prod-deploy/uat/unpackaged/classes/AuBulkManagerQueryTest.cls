@IsTest(SeeAllData=false)
private class AuBulkManagerQueryTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];
    User rep = new User(
      FirstName = 'Query',
      LastName = 'Rep',
      Email = 'query.rep@test.com',
      Username = 'query.rep.' + DateTime.now().getTime() + '@test.com',
      Alias = 'qryrep',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'QUERY-REP-001',
      IsActive = true
    );
    insert rep;

    Account acc = new Account(
      Name = 'Query Test Account',
      External_Id__c = 'QUERY-ACC-001',
      AccountType__c = 'Corporate Lead'
    );
    insert acc;

    Account acc2 = new Account(
      Name = 'Query Test Account Two',
      External_Id__c = 'QUERY-ACC-002',
      AccountType__c = 'Corporate Lead'
    );
    insert acc2;

    Assigned_User__c au = new Assigned_User__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );
    insert au;

    insert new Assigned_User_Visits__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Status__c = 'Active',
      Source_Assigned_User__c = au.Id
    );
  }

  @IsTest
  static void bulkQueryHelpers_coverMergePaths() {
    User rep = [SELECT Id FROM User WHERE Email = 'query.rep@test.com' LIMIT 1];
    Account acc = [SELECT Id FROM Account WHERE Name = 'Query Test Account' LIMIT 1];
    Set<Id> userIds = new Set<Id>{ rep.Id };
    Set<Id> accountIds = new Set<Id>{ acc.Id };

    Test.startTest();
    Assert.isTrue(AuBulkManagerQuery.mapAccountsByBulkKeys(new Set<String>()).isEmpty());
    Assert.isTrue(
      AuBulkManagerQuery.mapAccountsByBulkKeys(new Set<String>{ 'NO-MATCH-REGION' })
        .get('NO-MATCH-REGION')
        .isEmpty()
    );
    Assert.isTrue(
      AuBulkManagerQuery.mapSingleAccountByBulkKeys(new Set<String>()).isEmpty()
    );
    Assert.isFalse(
      AuBulkManagerQuery.mapSingleAccountByBulkKeys(
          new Set<String>{ 'NO-MATCH-REGION' }
        )
        .containsKey('NO-MATCH-REGION')
    );
    Account accFull = [
      SELECT External_Id_Clean_Region__c, External_Id_Clean__c
      FROM Account
      WHERE Name = 'Query Test Account'
      LIMIT 1
    ];
    if (String.isNotBlank(accFull.External_Id_Clean__c)) {
      Map<String, Account> byClean =
        AuBulkManagerQuery.mapSingleAccountByBulkKeys(
          new Set<String>{ accFull.External_Id_Clean__c.trim() }
        );
      Assert.areEqual(accFull.Id, byClean.get(accFull.External_Id_Clean__c.trim()).Id);
    }
    if (String.isNotBlank(accFull.External_Id_Clean_Region__c)) {
      Map<String, Account> byRegion =
        AuBulkManagerQuery.mapSingleAccountByBulkKeys(
          new Set<String>{ accFull.External_Id_Clean_Region__c.trim() }
        );
      Assert.areEqual(
        accFull.Id,
        byRegion.get(accFull.External_Id_Clean_Region__c.trim()).Id
      );
    }
    Map<Id, Map<Id, SObject>> auExisting =
      AuBulkManagerQuery.loadExistingAUsForUsers(userIds, accountIds, false);
    Map<Id, Map<Id, String>> statusMap =
      AuBulkManagerQuery.loadAssignmentStatusByUserAccount(userIds, accountIds, false);
    Map<Id, Map<Id, String>> auvStatusMap =
      AuBulkManagerQuery.loadAssignmentStatusByUserAccount(userIds, accountIds, true);
    Map<Id, Map<Id, SObject>> auvExisting =
      AuBulkManagerQuery.loadExistingAUsForUsers(userIds, accountIds, true);
    List<SObject> activeAus =
      AuBulkManagerQuery.loadActiveAUsByUsersAndAccounts(userIds, accountIds, false);
    List<SObject> activeAuvs =
      AuBulkManagerQuery.loadActiveAUsByUsersAndAccounts(userIds, accountIds, true);
    Test.stopTest();

    Assert.isTrue(auExisting.containsKey(rep.Id));
    Assert.areEqual(1, auExisting.get(rep.Id).size());
    Assert.isTrue(statusMap.containsKey(rep.Id));
    Assert.areEqual('Active', statusMap.get(rep.Id).get(acc.Id));
    Assert.isTrue(auvStatusMap.containsKey(rep.Id));
    Assert.areEqual('Active', auvStatusMap.get(rep.Id).get(acc.Id));
    Assert.isTrue(auvExisting.containsKey(rep.Id));
    Assert.areEqual(1, activeAus.size());
    Assert.areEqual(1, activeAuvs.size());
  }

  @IsTest
  static void mapSingleAccountByBulkKeys_resolvesExternalIdAndRegion() {
    Account acc = [
      SELECT External_Id__c, External_Id_Clean_Region__c
      FROM Account
      WHERE Name = 'Query Test Account'
      LIMIT 1
    ];
    Test.startTest();
    Map<String, Account> byExt = AuBulkManagerQuery.mapSingleAccountByBulkKeys(
      new Set<String>{ acc.External_Id__c }
    );
    Assert.areEqual(acc.Id, byExt.get(acc.External_Id__c).Id);
    if (String.isNotBlank(acc.External_Id_Clean_Region__c)) {
      Map<String, Account> byRegion = AuBulkManagerQuery.mapSingleAccountByBulkKeys(
        new Set<String>{ acc.External_Id_Clean_Region__c.trim() }
      );
      Assert.isTrue(byRegion.containsKey(acc.External_Id_Clean_Region__c.trim()));
    }
    User rep = [SELECT Id FROM User WHERE Email = 'query.rep@test.com' LIMIT 1];
    Map<String, Id> activeOnly =
      AuBulkManagerQuery.mapUserExternalIdsToIds(new Set<String>{ 'QUERY-REP-001' });
    Assert.areEqual(rep.Id, activeOnly.get('query-rep-001'));
    Test.stopTest();
  }

  @IsTest
  static void mapSingleAccountByBulkKeys_flagsAmbiguousRegion() {
    List<Account> accounts = [
      SELECT External_Id_Clean_Region__c
      FROM Account
      WHERE Name LIKE 'Query Test Account%'
    ];
    if (accounts.size() < 2) {
      return;
    }
    String region = accounts[0].External_Id_Clean_Region__c;
    if (
      String.isBlank(region) ||
      region != accounts[1].External_Id_Clean_Region__c
    ) {
      return;
    }
    Test.startTest();
    Map<String, Account> resolved = AuBulkManagerQuery.mapSingleAccountByBulkKeys(
      new Set<String>{ region.trim() }
    );
    Test.stopTest();
    Assert.isFalse(resolved.containsKey(region.trim()));
  }
}