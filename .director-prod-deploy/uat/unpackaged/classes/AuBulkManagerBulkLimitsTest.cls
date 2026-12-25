@IsTest(SeeAllData=false)
private class AuBulkManagerBulkLimitsTest {
  private static final Integer USER_COUNT = 15;
  private static final Integer ACCOUNT_COUNT = 6;
  private static final String USER_EXT_PREFIX = 'AU-LIMITS-';

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    // Limits are only meaningful with the real sharing trigger running, as in production.
    List<Trigger_Enabler__c> enablers = [
      SELECT Id
      FROM Trigger_Enabler__c
      WHERE Name IN ('Assigned_User__c', 'AssignedUserTargetRevenue__c')
    ];
    for (Trigger_Enabler__c enabler : enablers) {
      enabler.Is_After_Insert__c = true;
      enabler.Is_After_Update__c = true;
    }
    update enablers;

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];

    User manager = newUser(p.Id, 'MGR');
    insert manager;

    List<User> reps = new List<User>();
    for (Integer i = 0; i < USER_COUNT; i++) {
      User rep = newUser(p.Id, String.valueOf(i));
      rep.ManagerId = manager.Id;
      reps.add(rep);
    }
    insert reps;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < ACCOUNT_COUNT; i++) {
      accounts.add(
        new Account(
          Name = 'AU Limits Account ' + i,
          External_Id__c = 'AU-LIMITS-ACC-' + i,
          AccountType__c = 'Corporate Lead'
        )
      );
    }
    insert accounts;
  }

  private static User newUser(Id profileId, String suffix) {
    return new User(
      FirstName = 'AuLimits',
      LastName = suffix,
      Email = 'au.limits.' + suffix + '@test.com',
      Username = 'au.limits.' + suffix + '.' + DateTime.now().getTime() + '@test.com',
      Alias = 'aul' + suffix,
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = profileId,
      LanguageLocaleKey = 'en_US',
      External_Id__c = USER_EXT_PREFIX + suffix,
      IsActive = true
    );
  }

  private static List<User> reps() {
    return [
      SELECT Id
      FROM User
      WHERE External_Id__c LIKE 'AU-LIMITS-%' AND External_Id__c != 'AU-LIMITS-MGR'
    ];
  }

  private static List<Account> accounts() {
    return [SELECT Id FROM Account WHERE Name LIKE 'AU Limits Account%'];
  }

  private static List<AuBulkManagerService.AssignBatchItem> allPairs() {
    List<AuBulkManagerService.AssignBatchItem> work =
      new List<AuBulkManagerService.AssignBatchItem>();
    for (User rep : reps()) {
      for (Account acc : accounts()) {
        work.add(new AuBulkManagerService.AssignBatchItem(rep.Id, acc.Id));
      }
    }
    return work;
  }

  /** One chunk touching many users: the shape of file that failed in production. */
  @IsTest
  static void assignChunk_manyUsers_staysWithinSoqlLimit() {
    List<AuBulkManagerService.AssignBatchItem> work = allPairs();

    Test.startTest();
    new AuBulkManagerAssignBatch(false, work).execute(null, work);
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(
      work.size(),
      [SELECT COUNT() FROM Assigned_User__c WHERE Status__c = 'Active' AND User__c IN :reps()],
      'Every user/account pair should be assigned'
    );
    Assert.isTrue(
      queriesUsed < 40,
      'SOQL must not scale with users in the chunk, used ' + queriesUsed
    );
  }

  @IsTest
  static void deactivateChunk_manyUsers_staysWithinSoqlLimit() {
    List<AuBulkManagerService.AssignBatchItem> work = allPairs();
    List<Assigned_User__c> aus = new List<Assigned_User__c>();
    for (AuBulkManagerService.AssignBatchItem item : work) {
      aus.add(
        new Assigned_User__c(
          Account__c = item.accountId,
          User__c = item.userId,
          Type__c = 'Account Manager',
          Status__c = 'Active'
        )
      );
    }
    insert aus;

    Test.startTest();
    new AuBulkManagerDeactivateBatch(false, work).execute(null, work);
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Assigned_User__c WHERE Status__c = 'Active' AND User__c IN :reps()]
    );
    Assert.isTrue(
      queriesUsed < 40,
      'SOQL must not scale with users in the chunk, used ' + queriesUsed
    );
  }

  /** Bulk queries span users x accounts; only the requested pairs may change. */
  @IsTest
  static void assignPairs_onlyTouchesRequestedPairs() {
    List<User> users = reps();
    List<Account> accts = accounts();
    Assigned_User__c inactive = new Assigned_User__c(
      Account__c = accts[0].Id,
      User__c = users[0].Id,
      Type__c = 'Account Manager',
      Status__c = 'Inactive'
    );
    insert inactive;

    Test.startTest();
    Integer affected = AuBulkManagerService.assignPairs(
      new List<AuBulkManagerService.AssignBatchItem>{
        new AuBulkManagerService.AssignBatchItem(users[0].Id, accts[0].Id),
        new AuBulkManagerService.AssignBatchItem(users[1].Id, accts[1].Id)
      },
      false
    );
    Test.stopTest();

    Assert.areEqual(2, affected);
    Assert.areEqual(
      'Active',
      [SELECT Status__c FROM Assigned_User__c WHERE Id = :inactive.Id].Status__c,
      'Inactive assignment should be reactivated, not duplicated'
    );
    Assert.areEqual(2, [SELECT COUNT() FROM Assigned_User__c WHERE User__c IN :users]);
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Assigned_User__c WHERE User__c = :users[0].Id AND Account__c = :accts[1].Id]
    );
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Assigned_User__c WHERE User__c = :users[1].Id AND Account__c = :accts[0].Id]
    );
  }

  @IsTest
  static void assignPairs_auv_linksSourceAssignmentPerUser() {
    List<User> users = reps();
    List<Account> accts = accounts();
    List<Assigned_User__c> sources = new List<Assigned_User__c>{
      new Assigned_User__c(
        Account__c = accts[0].Id,
        User__c = users[0].Id,
        Type__c = 'Account Manager',
        Status__c = 'Active'
      ),
      new Assigned_User__c(
        Account__c = accts[0].Id,
        User__c = users[1].Id,
        Type__c = 'Account Manager',
        Status__c = 'Active'
      )
    };
    insert sources;

    Test.startTest();
    AuBulkManagerService.assignPairs(
      new List<AuBulkManagerService.AssignBatchItem>{
        new AuBulkManagerService.AssignBatchItem(users[0].Id, accts[0].Id),
        new AuBulkManagerService.AssignBatchItem(users[1].Id, accts[0].Id)
      },
      true
    );
    Test.stopTest();

    Assert.areEqual(
      sources[0].Id,
      [SELECT Source_Assigned_User__c FROM Assigned_User_Visits__c WHERE User__c = :users[0].Id]
        .Source_Assigned_User__c
    );
    Assert.areEqual(
      sources[1].Id,
      [SELECT Source_Assigned_User__c FROM Assigned_User_Visits__c WHERE User__c = :users[1].Id]
        .Source_Assigned_User__c
    );
  }

  @IsTest
  static void deactivatePairs_onlyTouchesRequestedPairs() {
    List<User> users = reps();
    List<Account> accts = accounts();
    Assigned_User__c requested = new Assigned_User__c(
      Account__c = accts[0].Id,
      User__c = users[0].Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );
    Assigned_User__c sameUserOtherAccount = requested.clone();
    sameUserOtherAccount.Account__c = accts[1].Id;
    Assigned_User__c otherUserSameAccount = requested.clone();
    otherUserSameAccount.User__c = users[1].Id;
    Assigned_User__c secondRequested = requested.clone();
    secondRequested.User__c = users[1].Id;
    secondRequested.Account__c = accts[1].Id;
    insert new List<Assigned_User__c>{
      requested,
      sameUserOtherAccount,
      otherUserSameAccount,
      secondRequested
    };

    Test.startTest();
    Integer affected = AuBulkManagerService.deactivatePairs(
      new List<AuBulkManagerService.AssignBatchItem>{
        new AuBulkManagerService.AssignBatchItem(users[0].Id, accts[0].Id),
        new AuBulkManagerService.AssignBatchItem(users[1].Id, accts[1].Id)
      },
      false
    );
    Test.stopTest();

    Assert.areEqual(2, affected);
    Map<Id, Assigned_User__c> after = new Map<Id, Assigned_User__c>(
      [SELECT Status__c FROM Assigned_User__c WHERE User__c IN :users]
    );
    Assert.areEqual('Inactive', after.get(requested.Id).Status__c);
    Assert.areEqual('Inactive', after.get(secondRequested.Id).Status__c);
    Assert.areEqual('Active', after.get(sameUserOtherAccount.Id).Status__c);
    Assert.areEqual('Active', after.get(otherUserSameAccount.Id).Status__c);
  }

  @IsTest
  static void syncLimits_auGoesToBatchFarEarlierThanAuv() {
    Assert.areEqual(200, AuBulkManagerService.syncAssignLimit(false));
    Assert.areEqual(4000, AuBulkManagerService.syncAssignLimit(true));
    Assert.areEqual(200, AuBulkManagerService.syncDeactivateLimit(false));
    Assert.areEqual(4000, AuBulkManagerService.syncDeactivateLimit(true));
    Assert.areEqual(150, AuBulkManagerService.syncTransferLimit(false));
    Assert.areEqual(1500, AuBulkManagerService.syncTransferLimit(true));
  }

  @IsTest
  static void batchSummary_reportsFailedChunks() {
    String clean = AuBulkManagerService.buildBatchSummary('Assign', 500, 0, 5, null);
    Assert.isTrue(clean.contains('Records saved: 500'));
    Assert.isFalse(clean.contains('NOT saved'));

    String failed = AuBulkManagerService.buildBatchSummary(
      'Assign',
      400,
      1,
      5,
      'Too many SOQL queries: 201'
    );
    Assert.isTrue(failed.contains('1 of 5 chunks failed'));
    Assert.isTrue(failed.contains('Too many SOQL queries: 201'));
  }

  @IsTest
  static void assignBatch_fullRun_savesEveryPair() {
    List<AuBulkManagerService.AssignBatchItem> work = allPairs();

    Test.startTest();
    Database.executeBatch(new AuBulkManagerAssignBatch(false, work), 100);
    Test.stopTest();

    Assert.areEqual(
      work.size(),
      [SELECT COUNT() FROM Assigned_User__c WHERE Status__c = 'Active' AND User__c IN :reps()]
    );
  }
}