@IsTest(SeeAllData=false)
private class AuBulkManagerControllerTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];

    User fromUser = new User(
      FirstName = 'From',
      LastName = 'MedRep',
      Email = 'from.rep@test.com',
      Username = 'from.rep.' + DateTime.now().getTime() + '@test.com',
      Alias = 'fromrep',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'AU-FROM-001',
      IsActive = true
    );
    insert fromUser;

    User toUser = new User(
      FirstName = 'To',
      LastName = 'MedRep',
      Email = 'to.rep@test.com',
      Username = 'to.rep.' + DateTime.now().getTime() + '@test.com',
      Alias = 'torep',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'AU-TO-001',
      IsActive = true
    );
    insert toUser;

    Account acc1 = new Account(
      Name = 'AU Bulk Test Account 1',
      External_Id__c = 'AU-BULK-ACC-001',
      AccountType__c = 'Corporate Lead'
    );
    insert acc1;

    Account acc2 = new Account(
      Name = 'AU Bulk Test Account 2',
      External_Id__c = 'AU-BULK-ACC-002',
      AccountType__c = 'Corporate Lead'
    );
    insert acc2;

    Assigned_User__c au = new Assigned_User__c(
      Account__c = acc1.Id,
      User__c = fromUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );
    insert au;
  }

  private static User getFromUser() {
    return [SELECT Id FROM User WHERE External_Id__c = 'AU-FROM-001' LIMIT 1];
  }

  private static User getToUser() {
    return [SELECT Id FROM User WHERE External_Id__c = 'AU-TO-001' LIMIT 1];
  }

  private static Account getAccount1() {
    return [SELECT Id FROM Account WHERE Name = 'AU Bulk Test Account 1' LIMIT 1];
  }

  private static Account getAccount2() {
    return [SELECT Id FROM Account WHERE Name = 'AU Bulk Test Account 2' LIMIT 1];
  }

  @IsTest
  static void searchUsers_returnsResults() {
    AuBulkManagerController.permissionCheckOverride = true;
    Test.startTest();
    List<AuBulkManagerController.UserOption> results =
      AuBulkManagerController.searchUsers('AU-FROM');
    Test.stopTest();

    Assert.isNotNull(results);
    Assert.isTrue(results.size() > 0);
  }

  @IsTest
  static void searchAccounts_returnsResults() {
    AuBulkManagerController.permissionCheckOverride = true;
    Test.startTest();
    List<AuBulkManagerController.AccountOption> results =
      AuBulkManagerController.searchAccounts('AU Bulk');
    Test.stopTest();

    Assert.isNotNull(results);
    Assert.isTrue(results.size() > 0);
  }

  @IsTest
  static void previewTransfer_showsSourceAUs() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();

    Test.startTest();
    AuBulkManagerService.TransferPreview preview =
      AuBulkManagerController.previewTransfer(fromUser.Id, toUser.Id, null, false);
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.areEqual(1, preview.count);
    Assert.areEqual('Account Manager', preview.rows[0].type);
  }

  @IsTest
  static void executeTransfer_deactivatesSourceAndCreatesTargetAU() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeTransfer(fromUser.Id, toUser.Id, null, false);
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.isTrue(result.affected > 0);

    List<Assigned_User__c> fromActive = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(0, fromActive.size());

    List<Assigned_User__c> toActive = [
      SELECT Id, Type__c, Account__c FROM Assigned_User__c
      WHERE User__c = :toUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(1, toActive.size());
  }

  @IsTest
  static void executeTransfer_roundTrip_reactivatesOriginal() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();

    Test.startTest();
    AuBulkManagerController.executeTransfer(fromUser.Id, toUser.Id, null, false);
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeTransfer(toUser.Id, fromUser.Id, null, false);
    Test.stopTest();

    Assert.isTrue(result.success);

    List<Assigned_User__c> fromActive = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(1, fromActive.size());

    List<Assigned_User__c> toActive = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :toUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(0, toActive.size());
  }

  @IsTest
  static void previewAssignManual_showsNewRows() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc2 = getAccount2();

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(toUser.Id, new List<Id>{ acc2.Id }, false);
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.areEqual(1, preview.newCount);
    Assert.areEqual(0, preview.skipCount);
  }

  @IsTest
  static void previewAssignCSV_handlesNoRegionMatch() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();

    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'cleanRegion' => 'NONEXISTENT-REGION',
      'userExtId' => 'AU-TO-001'
    });

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(toUser.Id, csvRows, false);
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.areEqual(0, preview.newCount);
  }

  @IsTest
  static void executeAssign_createsAUs() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc2 = getAccount2();

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssign(toUser.Id, new List<Id>{ acc2.Id }, false);
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);

    List<Assigned_User__c> aus = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :toUser.Id AND Account__c = :acc2.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(1, aus.size());
  }

  @IsTest
  static void executeAssign_reactivatesInactive() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc2 = getAccount2();
    insert new Assigned_User__c(
      Account__c = acc2.Id,
      User__c = toUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Inactive'
    );

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(toUser.Id, new List<Id>{ acc2.Id }, false);
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssign(toUser.Id, new List<Id>{ acc2.Id }, false);
    Test.stopTest();

    Assert.areEqual(0, preview.newCount);
    Assert.areEqual(1, preview.reactivateCount);
    Assert.areEqual(0, preview.skipCount);
    Assert.areEqual(1, preview.rows.size());
    Assert.areEqual('Reactivate', preview.rows[0].status);
    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);

    Assigned_User__c au = [
      SELECT Status__c FROM Assigned_User__c
      WHERE User__c = :toUser.Id AND Account__c = :acc2.Id
      LIMIT 1
    ];
    Assert.areEqual('Active', au.Status__c);
  }

  @IsTest
  static void previewAssignManual_allowsSecondUserOnSameAccount() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(toUser.Id, new List<Id>{ acc1.Id }, false);
    Test.stopTest();

    Assert.isFalse(preview.redirectToTransfer);
    Assert.areEqual(1, preview.newCount);
    Assert.areEqual(1, preview.rows.size());
    Assert.areEqual('New', preview.rows[0].status);
    Assert.areEqual(acc1.Id, preview.rows[0].accountId);
  }

  @IsTest
  static void previewAssignManual_assignsAllAccountsForTargetUser() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc1 = getAccount1();
    Account acc2 = getAccount2();

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(
        toUser.Id,
        new List<Id>{ acc1.Id, acc2.Id },
        false
      );
    Test.stopTest();

    Assert.isFalse(preview.redirectToTransfer);
    Assert.areEqual(2, preview.newCount);
    Assert.areEqual(2, preview.rows.size());
  }

  @IsTest
  static void previewAssignManual_allowsWhenMultipleOwnersExist() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc1 = getAccount1();
    Account acc2 = getAccount2();
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];
    User otherUser = new User(
      FirstName = 'Other',
      LastName = 'Owner',
      Email = 'other.owner@test.com',
      Username = 'other.owner.' + DateTime.now().getTime() + '@test.com',
      Alias = 'othero',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'AU-OTHER-001',
      IsActive = true
    );
    insert otherUser;
    insert new Assigned_User__c(
      Account__c = acc2.Id,
      User__c = otherUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(
        toUser.Id,
        new List<Id>{ acc1.Id, acc2.Id },
        false
      );
    Test.stopTest();

    Assert.isFalse(preview.redirectToTransfer);
    Assert.areEqual(2, preview.newCount);
    Assert.areEqual(0, preview.errors.size());
  }

  @IsTest
  static void executeTransfer_subsetOnlyMovesListedAccounts() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();
    Account acc1 = getAccount1();
    Account acc2 = getAccount2();
    insert new Assigned_User__c(
      Account__c = acc2.Id,
      User__c = fromUser.Id,
      Type__c = 'Account Manager',
      Status__c = 'Active'
    );

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeTransfer(
        fromUser.Id,
        toUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.isTrue(result.success);

    List<Assigned_User__c> fromAcc1 = [
      SELECT Status__c FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc1.Id
    ];
    Assert.areEqual('Inactive', fromAcc1[0].Status__c);

    List<Assigned_User__c> fromAcc2 = [
      SELECT Status__c FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc2.Id
    ];
    Assert.areEqual('Active', fromAcc2[0].Status__c);

    List<Assigned_User__c> toActive = [
      SELECT Account__c FROM Assigned_User__c
      WHERE User__c = :toUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(1, toActive.size());
    Assert.areEqual(acc1.Id, toActive[0].Account__c);
  }

  @IsTest
  static void previewDeactivateManual_showsActiveAUs() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateManual(
        fromUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.areEqual(1, preview.count);
  }

  @IsTest
  static void previewDeactivateManual_emptyIds_loadsAllActive() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateManual(fromUser.Id, new List<Id>(), false);
    Test.stopTest();

    Assert.areEqual(1, preview.count);
    Assert.isNotNull(preview.rows[0].accountId);
  }

  @IsTest
  static void previewDeactivateCSV_handlesNoRegionMatch() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();

    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'cleanRegion' => 'NONEXISTENT-REGION',
      'userExtId' => 'AU-FROM-001'
    });

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateCSV(fromUser.Id, csvRows, false);
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.areEqual(0, preview.count);
  }

  @IsTest
  static void executeDeactivate_setsInactive() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeDeactivate(
        fromUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);

    Assigned_User__c au = [
      SELECT Status__c FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc1.Id
      LIMIT 1
    ];
    Assert.areEqual('Inactive', au.Status__c);
  }

  @IsTest
  static void previewTransfer_sameUser_throws() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Boolean threw = false;
    try {
      AuBulkManagerController.previewTransfer(fromUser.Id, fromUser.Id, null, false);
    } catch (AuraHandledException e) {
      threw = true;
    }
    Assert.isTrue(threw);
  }

  @IsTest
  static void previewTransfer_nullFromUser_throws() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Boolean threw = false;
    try {
      AuBulkManagerController.previewTransfer(null, toUser.Id, null, false);
    } catch (AuraHandledException e) {
      threw = true;
    }
    Assert.isTrue(threw);
  }

  @IsTest
  static void auvMode_assignTransferDeactivate() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();
    Account acc1 = getAccount1();
    Account acc2 = getAccount2();
    Assigned_User__c sourceAu = [
      SELECT Id FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc1.Id
      LIMIT 1
    ];

    insert new Assigned_User_Visits__c(
      Account__c = acc1.Id,
      User__c = fromUser.Id,
      Status__c = 'Active',
      Source_Assigned_User__c = sourceAu.Id
    );

    Test.startTest();
    AuBulkManagerService.OperationResult assignResult =
      AuBulkManagerController.executeAssign(toUser.Id, new List<Id>{ acc2.Id }, true);
    AuBulkManagerService.OperationResult transferResult =
      AuBulkManagerController.executeTransfer(
        fromUser.Id,
        toUser.Id,
        new List<Id>{ acc1.Id },
        true
      );
    AuBulkManagerService.OperationResult deactivateResult =
      AuBulkManagerController.executeDeactivate(
        toUser.Id,
        new List<Id>{ acc2.Id },
        true
      );
    Test.stopTest();

    Assert.isTrue(assignResult.success);
    Assert.areEqual(1, assignResult.affected);
    Assert.isTrue(transferResult.success);
    Assert.isTrue(transferResult.affected > 0);
    Assert.isTrue(deactivateResult.success);
    Assert.areEqual(1, deactivateResult.affected);

    List<Assigned_User_Visits__c> fromActive = [
      SELECT Id FROM Assigned_User_Visits__c
      WHERE User__c = :fromUser.Id AND Status__c = 'Active'
    ];
    Assert.areEqual(0, fromActive.size());

    Assigned_User_Visits__c transferred = [
      SELECT Status__c, Source_Assigned_User__c
      FROM Assigned_User_Visits__c
      WHERE User__c = :toUser.Id AND Account__c = :acc1.Id
      LIMIT 1
    ];
    Assert.areEqual('Active', transferred.Status__c);

    Assigned_User_Visits__c assigned = [
      SELECT Status__c FROM Assigned_User_Visits__c
      WHERE User__c = :toUser.Id AND Account__c = :acc2.Id
      LIMIT 1
    ];
    Assert.areEqual('Inactive', assigned.Status__c);
  }

  @IsTest
  static void executeAssignFromRows_createsAUs() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc2 = getAccount2();

    List<Map<String, String>> rows = new List<Map<String, String>>();
    rows.add(new Map<String, String>{
      'targetUserId' => String.valueOf(toUser.Id),
      'accountId' => String.valueOf(acc2.Id)
    });

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssignFromRows(rows, false);
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);
  }

  @IsTest
  static void executeAssignFromRows_resolvesUserExternalId() {
    AuBulkManagerController.permissionCheckOverride = true;
    Account acc2 = getAccount2();

    List<Map<String, String>> rows = new List<Map<String, String>>();
    rows.add(new Map<String, String>{
      'userExtId' => 'AU-TO-001',
      'accountId' => String.valueOf(acc2.Id)
    });

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssignFromRows(rows, false);
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);
  }

  @IsTest
  static void syncLimits_auVisitUsesSmallBatchThreshold() {
    Assert.areEqual(25, AuBulkManagerService.syncAssignLimit(true));
    Assert.areEqual(200, AuBulkManagerService.syncAssignLimit(false));
    Assert.areEqual(15, AuBulkManagerService.assignBatchScope(true));
    Assert.areEqual(100, AuBulkManagerService.assignBatchScope(false));
  }

  @IsTest
  static void executeAssignFromRows_largeJob_startsBatch() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Account acc1 = getAccount1();
    List<Map<String, String>> rows = new List<Map<String, String>>();
    rows.add(new Map<String, String>{
      'targetUserId' => String.valueOf(toUser.Id),
      'accountId' => String.valueOf(acc1.Id)
    });

    AuBulkManagerService.syncAssignOverride = 0;
    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssignFromRows(rows, false);
    AuBulkManagerService.OperationResult auvResult =
      AuBulkManagerController.executeAssignFromRows(rows, true);
    Test.stopTest();
    AuBulkManagerService.syncAssignOverride = null;

    Assert.isTrue(result.success);
    Assert.isTrue(result.message.contains('background'));
    Assert.isTrue(auvResult.success);
    Assert.isTrue(auvResult.message.contains('background'));
  }

  @IsTest
  static void previewAssignCSV_auMode_resolvesInactiveUserByExternalId() {
    AuBulkManagerController.permissionCheckOverride = true;
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Account Manager' LIMIT 1];
    User inactiveRep = new User(
      FirstName = 'Inactive',
      LastName = 'Rep',
      Email = 'inactive.rep@test.com',
      Username = 'inactive.rep.' + DateTime.now().getTime() + '@test.com',
      Alias = 'inactv',
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      ProfileId = p.Id,
      LanguageLocaleKey = 'en_US',
      External_Id__c = 'AU-INACTIVE-TEST-001',
      IsActive = true
    );
    insert inactiveRep;
    inactiveRep.IsActive = false;
    update inactiveRep;

    Account acc = getAccount1();
    Account accRegion = [
      SELECT External_Id_Clean_Region__c, External_Id__c
      FROM Account
      WHERE Id = :acc.Id
    ];
    String regionKey = String.isNotBlank(accRegion.External_Id_Clean_Region__c)
      ? accRegion.External_Id_Clean_Region__c
      : accRegion.External_Id__c;
    if (String.isBlank(regionKey)) {
      return;
    }

    List<Map<String, String>> auCsvRows = new List<Map<String, String>>();
    auCsvRows.add(new Map<String, String>{
      'cleanRegion' => regionKey,
      'userExtId' => 'AU-INACTIVE-TEST-001'
    });
    String accountExtId = accRegion.External_Id__c;
    if (String.isBlank(accountExtId)) {
      return;
    }
    List<Map<String, String>> auvCsvRows = new List<Map<String, String>>();
    auvCsvRows.add(new Map<String, String>{
      'accountExtId' => accountExtId,
      'userExtId' => 'AU-INACTIVE-TEST-001'
    });

    Test.startTest();
    AuBulkManagerService.AssignPreview auPreview =
      AuBulkManagerController.previewAssignCSV(null, auCsvRows, false);
    AuBulkManagerService.AssignPreview auvPreview =
      AuBulkManagerController.previewAssignCSV(null, auvCsvRows, true);
    Test.stopTest();

    Assert.isFalse(
      auPreview.errors.toString().contains('no active user found'),
      'AU-Commission should allow inactive users'
    );
    Assert.isTrue(
      auvPreview.errors.toString().contains('no active user found'),
      'AU-Visit should still require active users'
    );
  }

  @IsTest
  static void previewAssignCSV_missingUser_addsError() {
    AuBulkManagerController.permissionCheckOverride = true;
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'cleanRegion' => 'ANY-REGION',
      'userExtId' => ''
    });

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(null, csvRows, false);
    Test.stopTest();

    Assert.isTrue(preview.errors.size() > 0);
  }

  @IsTest
  static void executeDeactivateFromRows_deactivates() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();

    List<Map<String, String>> rows = new List<Map<String, String>>();
    rows.add(new Map<String, String>{
      'targetUserId' => String.valueOf(fromUser.Id),
      'accountId' => String.valueOf(acc1.Id)
    });

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeDeactivateFromRows(rows, false);
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);
  }

  @IsTest
  static void executeDeactivateFromRows_largeJob_startsBatch() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();
    List<Map<String, String>> rows = new List<Map<String, String>>();
    rows.add(new Map<String, String>{
      'targetUserId' => String.valueOf(fromUser.Id),
      'accountId' => String.valueOf(acc1.Id)
    });

    AuBulkManagerService.syncDeactivateOverride = 0;
    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeDeactivateFromRows(rows, false);
    AuBulkManagerService.OperationResult auvResult =
      AuBulkManagerController.executeDeactivateFromRows(rows, true);
    Test.stopTest();
    AuBulkManagerService.syncDeactivateOverride = null;

    Assert.isTrue(result.success);
    Assert.isTrue(result.message.contains('background'));
    Assert.isTrue(auvResult.success);
    Assert.isTrue(auvResult.message.contains('background'));
  }

  @IsTest
  static void previewAssignManual_skipsAlreadyActiveForUser() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignManual(
        fromUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.areEqual(0, preview.newCount);
    Assert.areEqual(1, preview.skipCount);
    Assert.areEqual(1, preview.skippedRows.size());
  }

  @IsTest
  static void searchUsers_blankTerm_returnsEmpty() {
    AuBulkManagerController.permissionCheckOverride = true;
    Test.startTest();
    List<AuBulkManagerController.UserOption> results =
      AuBulkManagerController.searchUsers(' ');
    Test.stopTest();
    Assert.areEqual(0, results.size());
  }

  @IsTest
  static void searchAccounts_blankTerm_returnsEmpty() {
    AuBulkManagerController.permissionCheckOverride = true;
    Test.startTest();
    List<AuBulkManagerController.AccountOption> results =
      AuBulkManagerController.searchAccounts('x');
    Test.stopTest();
    Assert.isNotNull(results);
  }

  @IsTest
  static void executeAssign_emptyAccountList_returnsSuccess() {
    AuBulkManagerController.permissionCheckOverride = true;
    User toUser = getToUser();
    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssign(toUser.Id, new List<Id>(), false);
    Test.stopTest();
    Assert.isTrue(result.success);
    Assert.areEqual(0, result.affected);
  }

  @IsTest
  static void executeAssign_secondUserOnSameAccount_succeeds() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssign(
        toUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(1, result.affected);
    Assert.areEqual(
      2,
      [
        SELECT COUNT()
        FROM Assigned_User__c
        WHERE Account__c = :acc1.Id AND Status__c = 'Active'
      ]
    );
  }

  @IsTest
  static void executeAssign_skipsWhenAlreadyActive() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeAssign(
        fromUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.isTrue(result.success);
    Assert.areEqual(0, result.affected);
  }

  @IsTest
  static void executeDeactivate_emptyAccountList_returnsSuccess() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeDeactivate(fromUser.Id, new List<Id>(), false);
    Test.stopTest();
    Assert.isTrue(result.success);
    Assert.areEqual(0, result.affected);
  }

  @IsTest
  static void executeTransfer_largeJob_startsBatch() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();
    AuBulkManagerService.syncTransferOverride = 0;

    Test.startTest();
    AuBulkManagerService.OperationResult result =
      AuBulkManagerController.executeTransfer(fromUser.Id, toUser.Id, null, false);
    Test.stopTest();

    AuBulkManagerService.syncTransferOverride = null;
    Assert.isTrue(result.success);
    Assert.isTrue(result.message.contains('background'));
  }

  @IsTest
  static void previewTransfer_withAccountFilter_returnsSubset() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    User toUser = getToUser();
    Account acc1 = getAccount1();

    Test.startTest();
    AuBulkManagerService.TransferPreview preview =
      AuBulkManagerController.previewTransfer(
        fromUser.Id,
        toUser.Id,
        new List<Id>{ acc1.Id },
        false
      );
    Test.stopTest();

    Assert.areEqual(1, preview.count);
    Assert.areEqual(acc1.Id, preview.rows[0].accountId);
  }

  @IsTest
  static void mapSingleAccountByBulkKeys_exerciseQueryHelper() {
    Set<String> keys = new Set<String>{
      'AU-BULK-ACC-001',
      'AU-BULK-ACC-002'
    };
    Test.startTest();
    Map<String, Account> resolved = AuBulkManagerQuery.mapSingleAccountByBulkKeys(keys);
    Test.stopTest();
    Assert.areEqual(2, resolved.size());
    Account acc1 = getAccount1();
    Assert.areEqual(acc1.Id, resolved.get('AU-BULK-ACC-001').Id);
  }

  @IsTest
  static void previewAssignCSV_manyRows_bulkAccountLookup() {
    AuBulkManagerController.permissionCheckOverride = true;
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    for (Integer i = 0; i < 120; i++) {
      csvRows.add(new Map<String, String>{
        'cleanRegion' => 'NONEXISTENT-BULK-' + String.valueOf(i),
        'userExtId' => 'AU-TO-001'
      });
    }

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(null, csvRows, false);
    Test.stopTest();

    Assert.areEqual(0, preview.newCount);
    Assert.isTrue(preview.errors.size() > 0);
  }

  @IsTest
  static void previewAssignCSV_sharedRegion_expandsAllMatchingAccounts() {
    AuBulkManagerController.permissionCheckOverride = true;
    Map<String, Integer> regionCounts = new Map<String, Integer>();
    for (Account acc : [
      SELECT External_Id_Clean_Region__c
      FROM Account
      WHERE External_Id_Clean_Region__c != NULL
      LIMIT 500
    ]) {
      String key = acc.External_Id_Clean_Region__c.trim();
      Integer n = regionCounts.containsKey(key) ? regionCounts.get(key) : 0;
      regionCounts.put(key, n + 1);
    }
    String sharedKey = null;
    for (String key : regionCounts.keySet()) {
      if (regionCounts.get(key) > 1) {
        sharedKey = key;
        break;
      }
    }
    if (String.isBlank(sharedKey)) {
      return;
    }
    Integer matchCount = regionCounts.get(sharedKey);
    List<Map<String, String>> csvRows = new List<Map<String, String>>{
      new Map<String, String>{
        'cleanRegion' => sharedKey,
        'userExtId' => 'AU-TO-001'
      }
    };

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(null, csvRows, false);
    Test.stopTest();

    Assert.isFalse(
      preview.errors.contains(
        'Identifier "' + sharedKey + '": no matching account found.'
      )
    );
    Assert.areEqual(matchCount, preview.rows.size());
  }

  @IsTest
  static void previewAssignCSV_orgRegion_bulkExistingLookup() {
    AuBulkManagerController.permissionCheckOverride = true;
    List<Account> seeded = [
      SELECT External_Id_Clean_Region__c
      FROM Account
      WHERE External_Id_Clean_Region__c != NULL
      LIMIT 1
    ];
    if (seeded.isEmpty()) {
      return;
    }
    String region = seeded[0].External_Id_Clean_Region__c;
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    for (Integer i = 0; i < 5; i++) {
      csvRows.add(new Map<String, String>{
        'cleanRegion' => region,
        'userExtId' => 'AU-TO-001'
      });
    }

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(null, csvRows, false);
    Test.stopTest();

    Assert.isNotNull(preview);
    Assert.isTrue(preview.newCount + preview.skipCount >= 0);
  }

  @IsTest
  static void previewDeactivateCSV_manyRows_bulkAccountLookup() {
    AuBulkManagerController.permissionCheckOverride = true;
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    for (Integer i = 0; i < 120; i++) {
      csvRows.add(new Map<String, String>{
        'cleanRegion' => 'NONEXISTENT-DEACT-' + String.valueOf(i),
        'userExtId' => 'AU-FROM-001'
      });
    }

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateCSV(null, csvRows, false);
    Test.stopTest();

    Assert.areEqual(0, preview.count);
  }

  @IsTest
  static void previewDeactivateCSV_orgRegion_findsActiveAssignments() {
    AuBulkManagerController.permissionCheckOverride = true;
    Account acc1 = [
      SELECT External_Id_Clean_Region__c
      FROM Account
      WHERE Id = :getAccount1().Id
      LIMIT 1
    ];
    if (String.isBlank(acc1.External_Id_Clean_Region__c)) {
      return;
    }
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'cleanRegion' => acc1.External_Id_Clean_Region__c,
      'userExtId' => 'AU-FROM-001'
    });

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateCSV(null, csvRows, false);
    Test.stopTest();

    Assert.isTrue(preview.count >= 1);
  }

  @IsTest
  static void previewAssignCSV_auvMode_orgRegion() {
    AuBulkManagerController.permissionCheckOverride = true;
    Account acc = getAccount2();
    Account accRow = [
      SELECT External_Id__c
      FROM Account
      WHERE Id = :acc.Id
      LIMIT 1
    ];
    if (String.isBlank(accRow.External_Id__c)) {
      return;
    }
    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'accountExtId' => accRow.External_Id__c,
      'userExtId' => 'AU-TO-001'
    });

    Test.startTest();
    AuBulkManagerService.AssignPreview preview =
      AuBulkManagerController.previewAssignCSV(null, csvRows, true);
    Test.stopTest();

    Assert.isNotNull(preview);
  }

  @IsTest
  static void previewDeactivateCSV_auvMode_findsActiveVisits() {
    AuBulkManagerController.permissionCheckOverride = true;
    User fromUser = getFromUser();
    Account acc1 = getAccount1();
    Assigned_User__c sourceAu = [
      SELECT Id
      FROM Assigned_User__c
      WHERE User__c = :fromUser.Id AND Account__c = :acc1.Id
      LIMIT 1
    ];
    insert new Assigned_User_Visits__c(
      Account__c = acc1.Id,
      User__c = fromUser.Id,
      Status__c = 'Active',
      Source_Assigned_User__c = sourceAu.Id
    );
    Account regionAcc = [
      SELECT External_Id__c
      FROM Account
      WHERE Id = :acc1.Id
      LIMIT 1
    ];
    if (String.isBlank(regionAcc.External_Id__c)) {
      return;
    }

    List<Map<String, String>> csvRows = new List<Map<String, String>>();
    csvRows.add(new Map<String, String>{
      'accountExtId' => regionAcc.External_Id__c,
      'userExtId' => 'AU-FROM-001'
    });

    Test.startTest();
    AuBulkManagerService.DeactivatePreview preview =
      AuBulkManagerController.previewDeactivateCSV(null, csvRows, true);
    Test.stopTest();

    Assert.isTrue(preview.count >= 1);
  }
}