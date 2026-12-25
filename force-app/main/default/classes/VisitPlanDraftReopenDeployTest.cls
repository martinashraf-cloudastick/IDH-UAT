@IsTest
private class VisitPlanDraftReopenDeployTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(true);
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(true);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
  }

  @IsTest
  static void helpers_detectPriorApprovalAndAddOnlyMode() {
    Visit_Plan__c prior = new Visit_Plan__c(
      Status__c = 'Draft',
      Approved_Date__c = System.now()
    );
    Visit_Plan__c approved = new Visit_Plan__c(Status__c = 'Approved');
    Visit_Plan__c fresh = new Visit_Plan__c(Status__c = 'Draft');

    System.assert(VisitMonthlyPlanningService.planHasPriorApproval(prior));
    System.assert(VisitMonthlyPlanningService.isAddOnlyPlan(prior));
    System.assert(VisitMonthlyPlanningService.isAddOnlyPlan(approved));
    System.assertEquals(false, VisitMonthlyPlanningService.planHasPriorApproval(fresh));
    System.assertEquals(false, VisitMonthlyPlanningService.isAddOnlyPlan(fresh));
  }

  @IsTest
  static void syncPlanHeader_leavesSubmittedPlanAlone() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('sps' + token).left(8),
      Email = 'sps' + token + '@test.com',
      LastName = 'RepSps',
      ProfileId = p.Id,
      Username = 'sps' + token + '@test.com',
      External_Id__c = 'SPS_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Submitted',
      Approved_Date__c = System.now()
    );
    insert plan;

    VisitMonthlyPlanningService.syncPlanHeaderForPendingItems(plan, rep.Id);
    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Submitted', plan.Status__c);
  }

  @IsTest
  static void syncPlanHeader_keepsApprovedWhenOnlyUnmaterializedLegacyLinesExist() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('skp' + token).left(8),
      Email = 'skp' + token + '@test.com',
      LastName = 'RepSkp',
      ProfileId = p.Id,
      Username = 'skp' + token + '@test.com',
      External_Id__c = 'SKP_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Skp Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SKPACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Draft'
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 12, 9, 0, 0)
    );

    plan.Status__c = 'Approved';
    plan.Approved_Date__c = System.now();
    update plan;

    VisitMonthlyPlanningService.syncPlanHeaderForPendingItems(plan, rep.Id);
    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);
  }

  @IsTest
  static void syncPlanHeader_reopensApprovedPlanWithPendingLine() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('srp' + token).left(8),
      Email = 'srp' + token + '@test.com',
      LastName = 'RepSrp',
      ProfileId = p.Id,
      Username = 'srp' + token + '@test.com',
      External_Id__c = 'SRP_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Srp Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SRPACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert plan;
    plan.Approved_Date__c = System.now().addMinutes(-10);
    plan.Approved_By__c = UserInfo.getUserId();
    update plan;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Type__c = 'Territory Manager',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ au }
    );
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 12, 9, 0, 0)
    );

    VisitMonthlyPlanningService.syncPlanHeaderForPendingItems(plan, rep.Id);
    plan = [
      SELECT Status__c, Approved_Date__c, Approved_By__c
      FROM Visit_Plan__c
      WHERE Id = :plan.Id
    ];
    System.assertEquals('Draft', plan.Status__c);
    System.assertNotEquals(null, plan.Approved_Date__c);
    System.assertNotEquals(null, plan.Approved_By__c);
  }

  @IsTest
  static void loadPlanningData_submittedAdditionStaysPendingNotApproved() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(true);
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 11, 25));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('pad' + token).left(8),
      Email = 'pad' + token + '@test.com',
      LastName = 'RepPad',
      ProfileId = p.Id,
      Username = 'pad' + token + '@test.com',
      External_Id__c = 'PAD_' + token,
      ManagerId = UserInfo.getUserId(),
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account approvedAcc = new Account(
      Name = 'Pad Ok ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PADOK_' + token
    );
    Account pendingAcc = new Account(
      Name = 'Pad New ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PADNEW_' + token
    );
    insert new List<Account>{ approvedAcc, pendingAcc };

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 12,
      Status__c = 'Approved',
      Approved_Date__c = System.now(),
      Approved_By__c = UserInfo.getUserId()
    );
    insert plan;

    List<Assigned_User__c> aus = new List<Assigned_User__c>{
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = approvedAcc.Id,
        Status__c = 'Active',
        Type__c = 'Territory Manager',
        Company__c = 'Al Mokhtabar'
      ),
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = pendingAcc.Id,
        Status__c = 'Active',
        Type__c = 'Territory Manager',
        Company__c = 'Al Mokhtabar'
      )
    };
    insert aus;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(aus);
    Map<Id, Id> auvByAccount = new Map<Id, Id>();
    for (Assigned_User_Visits__c auv : [
      SELECT Id, Account__c
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c IN :aus
    ]) {
      auvByAccount.put(auv.Account__c, auv.Id);
    }

    DateTime approvedPlanned = DateTime.newInstanceGmt(2026, 12, 5, 9, 0, 0);
    DateTime pendingPlanned = DateTime.newInstanceGmt(2026, 12, 15, 9, 0, 0);
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auvByAccount.get(approvedAcc.Id),
      Account__c = approvedAcc.Id,
      Planned_Date__c = approvedPlanned
    );
    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = approvedAcc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = approvedPlanned,
      Duration__c = 30
    );

    plan.Status__c = 'Approved';
    plan.Approved_Date__c = System.now().addHours(-2);
    plan.Approved_By__c = UserInfo.getUserId();
    update plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auvByAccount.get(pendingAcc.Id),
      Account__c = pendingAcc.Id,
      Planned_Date__c = pendingPlanned
    );

    plan.Status__c = 'Submitted';
    plan.Submitted_Date__c = System.now();
    plan.Manager__c = UserInfo.getUserId();
    update plan;

    Test.startTest();
    VisitMonthlyPlanningService.PlanningDataResult data =
      VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 12);
    Test.stopTest();

    String approvedKey = VisitPlanApprovalService.plannedVisitKey(
      approvedAcc.Id,
      approvedPlanned.dateGmt()
    );
    String pendingKey = VisitPlanApprovalService.plannedVisitKey(
      pendingAcc.Id,
      pendingPlanned.dateGmt()
    );
    System.assertEquals('Submitted', data.planStatus);
    System.assertEquals(false, data.context.canEdit);
    System.assertEquals(false, data.context.addOnly);
    System.assert(
      data.context.materializedVisitKeys.contains(approvedKey),
      'Lines from before manager approval should show as approved'
    );
    System.assert(
      !data.context.materializedVisitKeys.contains(pendingKey),
      'Lines added after approval should stay pending until manager re-approves'
    );
    System.assert(data.context.pendingPlanVisitKeys.contains(pendingKey));
  }

  @IsTest
  static void loadPlanningData_draftWithPriorApprovalShowsCommittedLinesAsApproved() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('dg' + token).left(8),
      Email = 'dg' + token + '@test.com',
      LastName = 'RepDg',
      ProfileId = p.Id,
      Username = 'dg' + token + '@test.com',
      External_Id__c = 'DG_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Dg Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'DGACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 12,
      Status__c = 'Draft'
    );
    insert plan;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Type__c = 'Territory Manager',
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
    DateTime planned = DateTime.newInstanceGmt(2026, 12, 11, 9, 0, 0);
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = planned
    );

    plan.Approved_Date__c = System.now();
    plan.Approved_By__c = UserInfo.getUserId();
    update plan;

    VisitMonthlyPlanningService.PlanningDataResult data =
      VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 12);

    String expectedKey = VisitPlanApprovalService.plannedVisitKey(acc.Id, planned.dateGmt());
    System.assertEquals('Draft', data.planStatus);
    System.assert(data.context.materializedVisitKeys.contains(expectedKey));
  }

  @IsTest
  static void reconcileApprovedHeader_setsApprovedWhenAllLinesMaterialized() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rac' + token).left(8),
      Email = 'rac' + token + '@test.com',
      LastName = 'RepRac',
      ProfileId = p.Id,
      Username = 'rac' + token + '@test.com',
      External_Id__c = 'RAC_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Rac Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'RACACC_' + token
    );
    insert acc;

    DateTime planned = DateTime.newInstanceGmt(2026, 12, 8, 9, 0, 0);
    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = new Visit_Plan__c(
        User__c = rep.Id,
        Plan_Year__c = 2026,
        Plan_Month__c = 12,
        Status__c = 'Draft',
        Approved_Date__c = System.now().addMinutes(-30)
      );
      insert plan;

      insert new Visit_Plan_Item__c(
        Visit_Plan__c = plan.Id,
        Account__c = acc.Id,
        Planned_Date__c = planned
      );

      insert new Visit__c(
        OwnerId = rep.Id,
        Assigned_To__c = rep.Id,
        Account__c = acc.Id,
        Visit_Type__c = 'Planned (Automatically)',
        Visit_Date__c = planned,
        Duration__c = 30
      );
    }

    VisitPlanApprovalService.reconcileApprovedHeaderIfFullyMaterialized(plan.Id);
    System.assertEquals(
      'Approved',
      [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id].Status__c
    );
  }

  @IsTest
  static void reconcileUnmaterializedVisitPlans_reopensApprovedHeader() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rec' + token).left(8),
      Email = 'rec' + token + '@test.com',
      LastName = 'RepRec',
      ProfileId = p.Id,
      Username = 'rec' + token + '@test.com',
      External_Id__c = 'REC_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Rec Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'RECACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 12,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;

    Assigned_User__c au = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Type__c = 'Territory Manager',
      Company__c = 'Al Mokhtabar'
    );
    insert au;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ au }
    );
    Assigned_User_Visits__c auv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :au.Id
      LIMIT 1
    ];

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 12, 5, 9, 0, 0)
    );

    VisitMonthlyPlanningService.UnmaterializedVisitPlanReport dryRun =
      VisitMonthlyPlanningService.reconcileUnmaterializedVisitPlans(false);
    System.assertEquals(1, dryRun.approvedScanned);

    VisitMonthlyPlanningService.UnmaterializedVisitPlanReport applied =
      VisitMonthlyPlanningService.reconcileUnmaterializedVisitPlans(true);
    System.assertEquals(1, applied.approvedReopenedToDraft);

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Draft', plan.Status__c);
  }
}