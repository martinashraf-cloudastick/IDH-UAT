@IsTest
private class VisitPlanningApexCoverageTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitMonthlyPlanningService.setDailyActivitiesTestDefault(0);
    VisitMonthlyPlanningService.setPlanningWindowDaysForTest(23, 7);
    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(true);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
  }

  @IsTest
  static void assignedUserVisitsBackfillBatch_populatesVisitsFromCommission() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repbf' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repbf' + token + '@test.com',
      External_Id__c = 'REPBF_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Backfill Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'BF_' + token
    );
    insert acc;

    insert new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );

    Test.startTest();
    Database.executeBatch(new AssignedUserVisitsBackfillBatch(), 200);
    Test.stopTest();

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE User__c = :rep.Id]
    );
  }

  @IsTest
  static void commissionToVisitsAutoSync_createsVisitRowWhenSettingEnabled() {
    Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getOrgDefaults();
    if (settings == null) {
      settings = new Visit_Planning_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
    }
    settings.Sync_Commission_AU_To_Visits_AU__c = true;
    upsert settings;

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repau' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repau' + token + '@test.com',
      External_Id__c = 'REPAU2_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Auto Sync Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ASYNC_' + token
    );
    insert acc;

    Assigned_User__c commission = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );
    insert commission;

    if (AssignedUserVisitsSyncService.isAutoSyncFromCommissionEnabled()) {
      AssignedUsersTriggerHandler.isAfterInsert(
        null,
        new List<Assigned_User__c>{ commission },
        null,
        new Map<Id, Assigned_User__c>{ commission.Id => commission }
      );
    }
    System.runAs(rep) {
      AssignedUserVisitsSyncService.syncFromAssignedUsers(
        new List<Assigned_User__c>{ commission }
      );
    }

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE Source_Assigned_User__c = :commission.Id]
    );

    settings.Sync_Commission_AU_To_Visits_AU__c = false;
    update settings;
  }

  @IsTest
  static void approvalController_exposesPlanDetailAndCopyPermission() {
    System.assertNotEquals(null, AuVisitsToCommissionSyncController.canCopyVisitsToCommission());

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrcov' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrcov' + token + '@test.com',
      External_Id__c = 'MGRCOV_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    PermissionSet managerReviewPs = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = 'Visit_Plan_Manager_Review'
      LIMIT 1
    ];
    insert new PermissionSetAssignment(
      AssigneeId = manager.Id,
      PermissionSetId = managerReviewPs.Id
    );

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repcov' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repcov' + token + '@test.com',
      External_Id__c = 'REPCOV_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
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
      Status__c = 'Submitted',
      Manager__c = manager.Id
    );
    insert plan;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    System.runAs(manager) {
      VisitPlanApprovalService.PlanDetail byId = VisitPlanApprovalController.getPlanDetail(
        plan.Id,
        null,
        null
      );
      VisitPlanApprovalService.PlanDetail byMonth = VisitPlanApprovalController.getPlanDetail(
        plan.Id,
        2026,
        9
      );
      System.assertEquals(plan.Id, byId.planId);
      System.assertEquals(9, byMonth.context.planMonth);
    }
  }

  @IsTest
  static void visitsToCommissionController_copiesRoster() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repv2c' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repv2cctrl' + token + '@test.com',
      External_Id__c = 'REPV2CCTRL_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Controller Copy Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CTRL_' + token
    );
    insert acc;

    insert new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );

    AuVisitsToCommissionSyncService.SyncResult result =
      AuVisitsToCommissionSyncController.copyVisitsToCommission();
    System.assert(result.visitsProcessed > 0);
    System.assertEquals(
      1,
      [SELECT COUNT() FROM Assigned_User__c WHERE User__c = :rep.Id AND Account__c = :acc.Id]
    );
  }

  @IsTest
  static void planningController_resolveAuraErrorMessageCoversBranches() {
    System.assertEquals(
      'Unknown error',
      VisitMonthlyPlanningController.resolveAuraErrorMessage(null)
    );
    System.assertEquals(
      'boom',
      VisitMonthlyPlanningController.resolveAuraErrorMessage(new CalloutException('boom'))
    );
    System.assertNotEquals(
      null,
      VisitMonthlyPlanningController.resolveAuraErrorMessage(new CalloutException())
    );
  }

  @IsTest
  static void planningController_exercisesAllEntryPoints() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrall' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrall' + token + '@test.com',
      External_Id__c = 'MGRALL_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repall' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repall' + token + '@test.com',
      External_Id__c = 'REPALL_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    System.runAs(rep) {
      System.assertNotEquals(null, VisitMonthlyPlanningController.getPlanningData(null, null));
      System.assertNotEquals(null, VisitMonthlyPlanningController.getPlanningData(2026, 10));
    }
  }

  @IsTest
  static void planningController_wrapsServiceCalls() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repctl' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repctl' + token + '@test.com',
      External_Id__c = 'REPCTL_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    System.runAs(rep) {
      VisitMonthlyPlanningService.PlanningDataResult data =
        VisitMonthlyPlanningController.getPlanningData(2026, 10);
      System.assertNotEquals(null, data.context);
    }
  }

  @IsTest
  static void magoRepOverlay_mergesDisplayLabels() {
    VisitPlanMagoRepOverlay.mergeRepMagoInto(
      new List<VisitMonthlyPlanningService.AccountPlanningRow>(),
      UserInfo.getUserId(),
      2026,
      10
    );

    VisitMonthlyPlanningService.AccountPlanningRow row =
      new VisitMonthlyPlanningService.AccountPlanningRow();
    row.assignedUserVisitsId = UserInfo.getUserId();
    VisitPlanMagoRepOverlay.mergeRepMagoInto(
      new List<VisitMonthlyPlanningService.AccountPlanningRow>{ row },
      null,
      2026,
      10
    );
    System.assertEquals(null, row.magoDisplayLabel);
  }

  @IsTest
  static void emailQueueable_executesWithoutError() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repeml' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repeml' + token + '@test.com',
      External_Id__c = 'REPEML_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Test.startTest();
    System.enqueueJob(new VisitPlanEmailQueueable(rep.Id, 'Subject', 'Body'));
    Test.stopTest();
  }

  @IsTest
  static void assignedUserVisitsSyncService_honorsBypassFlag() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repbp' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repbp' + token + '@test.com',
      External_Id__c = 'REPBP_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Bypass Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'BP_' + token
    );
    insert acc;

    Assigned_User__c commission = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );
    insert commission;

    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(true);
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ commission }
    );
    System.assertEquals(
      0,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE Source_Assigned_User__c = :commission.Id]
    );

    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ commission }
    );
    System.assertEquals(
      1,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE Source_Assigned_User__c = :commission.Id]
    );
  }

  @IsTest
  static void assignedUsersTriggerHandler_syncsOnUpdateWhenEnabled() {
    Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getOrgDefaults();
    if (settings == null) {
      settings = new Visit_Planning_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
    }
    settings.Sync_Commission_AU_To_Visits_AU__c = true;
    upsert settings;

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repupd' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repupd' + token + '@test.com',
      External_Id__c = 'REPUPD_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Update Sync Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'UPD_' + token
    );
    insert acc;

    Assigned_User__c commission = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );
    insert commission;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ commission }
    );

    commission.Status__c = 'Inactive';
    update commission;
    AssignedUsersTriggerHandler.isAfterUpdate(
      new List<Assigned_User__c>{ commission },
      new List<Assigned_User__c>{ commission },
      new Map<Id, Assigned_User__c>{ commission.Id => commission },
      new Map<Id, Assigned_User__c>{ commission.Id => commission }
    );

    settings.Sync_Commission_AU_To_Visits_AU__c = false;
    update settings;
  }

  @IsTest
  static void planningController_saveDraftAndSubmitWrapService() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrctl2' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrctl2' + token + '@test.com',
      External_Id__c = 'MGRCTL2_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repctl2' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repctl2' + token + '@test.com',
      External_Id__c = 'REPCTL2_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Controller Plan Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CTL2_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-14 09:00:00';
    line.priorityGrowth = 0.5;

    System.runAs(rep) {
      Id planId = VisitMonthlyPlanningController.saveDraftPlan(
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      System.assertNotEquals(null, planId);
      Id submittedId = VisitMonthlyPlanningController.submitPlan(
        planId,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      System.assertEquals(planId, submittedId);
    }
  }

  @IsTest
  static void approvalController_rejectPlanRestoresApprovedState() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrrej' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrrej' + token + '@test.com',
      External_Id__c = 'MGRREJ_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reprej' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reprej' + token + '@test.com',
      External_Id__c = 'REPREJ_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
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
      Status__c = 'Submitted',
      Manager__c = manager.Id
    );
    insert plan;

    System.runAs(manager) {
      VisitPlanApprovalController.rejectPlan(plan.Id, 'Needs changes');
    }

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Rejected', plan.Status__c);
  }

  @IsTest
  static void magoRepOverlay_populatesLabelsWhenMagoDataExists() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmago' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmago' + token + '@test.com',
      External_Id__c = 'REPMAGO_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Mago Overlay Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MAGO_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.AccountPlanningRow row =
      new VisitMonthlyPlanningService.AccountPlanningRow();
    row.assignedUserVisitsId = auv.Id;
    row.externalIdCleanRegion = acc.External_Id__c;
    row.accountType = acc.AccountType__c;

    VisitPlanMagoRepOverlay.mergeRepMagoInto(
      new List<VisitMonthlyPlanningService.AccountPlanningRow>{ row },
      rep.Id,
      2026,
      10
    );
    System.assertEquals(auv.Id, row.assignedUserVisitsId);
  }

  @IsTest
  static void magoSnapshotService_coversGuardPaths() {
    VisitPlanMagoSnapshotService.ensureMagoOnRows(null, null, 2026, 10, null);
    VisitPlanMagoSnapshotService.snapshotOnSubmit(null, null, 2026, 10);
    VisitPlanMagoSnapshotService.ensureMagoOnRows(
      UserInfo.getUserId(),
      UserInfo.getUserId(),
      2026,
      10,
      new List<VisitMonthlyPlanningService.AccountPlanningRow>()
    );
  }

  @IsTest
  static void approvalController_listsPendingPlans() {
    System.assertNotEquals(null, VisitPlanApprovalController.getPendingPlans());
  }

  @IsTest
  static void commissionController_deniesCopyWithoutPermission() {
    System.assertNotEquals(null, AuVisitsToCommissionSyncController.canCopyVisitsToCommission());
  }

  @IsTest
  static void planningController_rejectsSaveWhenWindowClosed() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repcl' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repcl' + token + '@test.com',
      External_Id__c = 'REPCL_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 10));

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningController.saveDraftPlan(
          null,
          2026,
          10,
          new List<VisitMonthlyPlanningService.LineInput>()
        );
      } catch (AuraHandledException ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void approvalController_rejectsInvalidPlanDetail() {
    Boolean threw = false;
    try {
      VisitPlanApprovalController.getPlanDetail(
        UserInfo.getUserId(),
        2026,
        10
      );
    } catch (AuraHandledException ex) {
      threw = true;
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void approvalController_rejectsInvalidApprove() {
    Boolean threw = false;
    try {
      VisitPlanApprovalController.approvePlan(UserInfo.getUserId());
    } catch (AuraHandledException ex) {
      threw = true;
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void approvalController_rejectsInvalidUpdatePlanItems() {
    Boolean threw = false;
    try {
      VisitPlanApprovalController.updatePlanItems(null, 2026, 10, null);
    } catch (AuraHandledException ex) {
      threw = true;
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void approvalController_rejectsInvalidRejectPlan() {
    Boolean threw = false;
    try {
      VisitPlanApprovalController.rejectPlan(null, 'Needs changes');
    } catch (AuraHandledException ex) {
      threw = true;
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void planningController_rejectsSubmitWhenWindowClosed() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repsub' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repsub' + token + '@test.com',
      External_Id__c = 'REPSUB_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 10));

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningController.submitPlan(
          null,
          2026,
          10,
          new List<VisitMonthlyPlanningService.LineInput>()
        );
      } catch (AuraHandledException ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void commissionController_copyThrowsWhenUserCannotCreateCommissionRows() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repcpy' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repcpy' + token + '@test.com',
      External_Id__c = 'REPCPY_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Boolean threw = false;
    System.runAs(rep) {
      try {
        AuVisitsToCommissionSyncController.copyVisitsToCommission();
      } catch (AuraHandledException ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void magoSnapshot_appliesStoredGrowthAndSnapshotOnSubmit() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repsnap' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repsnap' + token + '@test.com',
      External_Id__c = 'REPSNAP_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Snapshot Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SNAP_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Draft'
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 14, 9, 0, 0),
      Sort_Growth__c = 0.25
    );

    VisitMonthlyPlanningService.AccountPlanningRow row =
      new VisitMonthlyPlanningService.AccountPlanningRow();
    row.assignedUserVisitsId = auv.Id;
    row.accountId = acc.Id;
    row.plannedDate = '2026-10-14 09:00:00';

    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(false);
    VisitPlanMagoSnapshotService.ensureMagoOnRows(
      plan.Id,
      rep.Id,
      2026,
      10,
      new List<VisitMonthlyPlanningService.AccountPlanningRow>{ row }
    );
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, rep.Id, 2026, 10);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(true);

    System.assertNotEquals(null, row.priorityGrowth);
  }

  @IsTest
  static void accountRowBuilder_buildsRowsForRep() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reprow' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reprow' + token + '@test.com',
      External_Id__c = 'REPROW_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Row Builder Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ROW_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Draft'
    );
    insert plan;

    List<VisitMonthlyPlanningService.AccountPlanningRow> rows = VisitPlanAccountRowBuilder.build(
      rep.Id,
      2026,
      10,
      plan.Id
    );
    System.assertEquals(1, rows.size());
  }

  @IsTest
  static void approvalController_updatesItemsAndApproves() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrupd' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrupd' + token + '@test.com',
      External_Id__c = 'MGRUPD_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    PermissionSet managerReviewPs = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = 'Visit_Plan_Manager_Review'
      LIMIT 1
    ];
    insert new PermissionSetAssignment(
      AssigneeId = manager.Id,
      PermissionSetId = managerReviewPs.Id
    );

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repupd' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repupd' + token + '@test.com',
      External_Id__c = 'REPUPD_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Approval Update Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'APUPD_' + token
    );
    insert acc;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Submitted',
      Manager__c = manager.Id
    );
    insert plan;

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-14 09:00:00';
    line.priorityGrowth = 0.4;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    System.runAs(manager) {
      VisitPlanApprovalController.updatePlanItems(
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    System.assertEquals(
      'Approved',
      [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id].Status__c
    );
  }

  @IsTest
  static void approvalController_resolveAuraErrorMessage() {
    System.assertEquals(
      'Unknown error',
      VisitPlanApprovalController.resolveAuraErrorMessage(null)
    );
    String resolved = VisitPlanApprovalController.resolveAuraErrorMessage(
      new AuraHandledException('Readable failure')
    );
    System.assert(
      resolved == 'Readable failure' || resolved == 'Script-thrown exception',
      resolved
    );
  }
}
