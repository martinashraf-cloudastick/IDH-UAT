@IsTest
private class VisitMonthlyPlanningTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
  }

  private static void resetPlanningTestState() {
    VisitMonthlyPlanningService.resetTestState();
  }

  @IsTest
  static void planningWindow_openOn25th() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 25));
    System.assertEquals(true, ctx.windowOpen);
    System.assertEquals(2026, ctx.planYear);
    System.assertEquals(10, ctx.planMonth);
    System.assertEquals(2, ctx.allowedPlanMonths.size());
    System.assertEquals(9, ctx.allowedPlanMonths[0].month);
    System.assertEquals(10, ctx.allowedPlanMonths[1].month);
  }

  @IsTest
  static void planningWindow_allowedMonths_earlyWrappedWindow() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 10, 5));
    System.assertEquals(true, ctx.windowOpen);
    System.assertEquals(2, ctx.allowedPlanMonths.size());
    System.assertEquals(9, ctx.allowedPlanMonths[0].month);
    System.assertEquals(10, ctx.allowedPlanMonths[1].month);
  }

  @IsTest
  static void planningWindow_closedMidMonthStillLoadsPlanMonth() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 8));
    System.assertEquals(false, ctx.windowOpen);
    System.assertEquals(2026, ctx.planYear);
    System.assertEquals(9, ctx.planMonth);
    System.assertEquals(false, ctx.canEdit);
    System.assertEquals(2, ctx.allowedPlanMonths.size());
    System.assertEquals(8, ctx.allowedPlanMonths[0].month);
    System.assertEquals(9, ctx.allowedPlanMonths[1].month);
  }

  @IsTest
  static void planningWindow_bypassAllowsEditMidMonth() {
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 8));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 8));

    System.assertEquals(true, ctx.windowBypassEnabled);
    System.assertEquals(true, ctx.windowOpen);
    System.assertEquals(true, ctx.canEdit);
    System.assertEquals(2026, ctx.planYear);
    System.assertEquals(9, ctx.planMonth);
  }

  @IsTest
  static void planningWindow_bypassReopensApprovedPlanForEdit() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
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
      Plan_Month__c = 9,
      Status__c = 'Approved'
    );
    insert plan;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 8));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id);
    }

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);
    System.assertEquals('Draft', result.planStatus);
    System.assertEquals(true, result.context.canEdit);

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        9,
        new List<VisitMonthlyPlanningService.LineInput>()
      );
    }

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Draft', plan.Status__c);
  }

  @IsTest
  static void loadPlanningData_isReadOnly() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Load Test Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'LOAD_' + token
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id);
    }

    System.assertEquals(null, result.planId);
    System.assertEquals(1, result.accounts.size());
    System.assertEquals(0, [SELECT COUNT() FROM Visit_Plan__c WHERE User__c = :rep.Id]);
  }

  @IsTest
  static void loadPlanningData_viewOtherMonthIsReadOnly() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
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
      Plan_Month__c = 7,
      Status__c = 'Approved'
    );
    insert plan;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 8));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 7);
    }

    System.assertEquals(2026, result.context.planYear);
    System.assertEquals(7, result.context.planMonth);
    System.assertEquals(false, result.context.isActivePlanningMonth);
    System.assertEquals(false, result.context.canEdit);
    System.assertEquals('Approved', result.planStatus);
    System.assertEquals(plan.Id, result.planId);
    System.assertNotEquals(null, result.context.browseablePlanMonths);
    System.assertEquals(9, result.context.browseablePlanMonths.size());
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 1));
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 6));
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 7));
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 8));
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 9));

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);
  }

  @IsTest
  static void getPlanningData_returnsSelectedMonth() {
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 8));

    VisitMonthlyPlanningService.PlanningDataResult result =
      VisitMonthlyPlanningController.getPlanningData(2026, 7);

    System.assertEquals(2026, result.context.planYear);
    System.assertEquals(7, result.context.planMonth);
    System.assertEquals(false, result.context.isActivePlanningMonth);
    System.assertEquals(true, hasPlanMonth(result.context.browseablePlanMonths, 2026, 6));
  }

  @IsTest
  static void getPlanningData_browsesMonthWithoutPlan() {
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 8));

    VisitMonthlyPlanningService.PlanningDataResult result =
      VisitMonthlyPlanningController.getPlanningData(2026, 6);

    System.assertEquals(2026, result.context.planYear);
    System.assertEquals(6, result.context.planMonth);
    System.assertEquals(false, result.context.isActivePlanningMonth);
    System.assertEquals(false, result.context.canEdit);
    System.assertEquals(null, result.planId);
    System.assertEquals('Draft', result.planStatus);
  }

  @IsTest
  static void controller_wrapsPlanningService() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr' + token + '@test.com',
      External_Id__c = 'MGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Controller Test Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CTRL_' + token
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
    line.plannedDate = '2026-10-15 09:00:00';
    line.priorityGrowth = 0.5;

    Id planId;
    System.runAs(rep) {
      VisitMonthlyPlanningController.getPlanningData(null, null);
      planId = VisitMonthlyPlanningController.saveDraftPlan(
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      planId = VisitMonthlyPlanningController.submitPlan(
        planId,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    Visit_Plan__c plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :planId];
    System.assertEquals('Submitted', plan.Status__c);
  }

  @IsTest
  static void planningWindow_usesCustomSettingsDays() {
    VisitMonthlyPlanningService.setPlanningWindowDaysForTest(1, 15);

    VisitMonthlyPlanningService.PlanningContext openCtx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 10));
    System.assertEquals(true, openCtx.windowOpen);
    System.assertEquals(1, openCtx.windowStartDay);
    System.assertEquals(15, openCtx.windowEndDay);
    System.assertEquals('1st through 15th', openCtx.windowLabel);

    VisitMonthlyPlanningService.PlanningContext closedCtx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 20));
    System.assertEquals(false, closedCtx.windowOpen);
    System.assertEquals(Date.newInstance(2026, 10, 1), Date.valueOf(closedCtx.nextWindowOpenDate));

    VisitMonthlyPlanningService.setPlanningWindowDaysForTest(null, null);
  }

  @IsTest
  static void parsePlannedDateTime_storesVisitTime() {
    DateTime planned = VisitMonthlyPlanningService.parsePlannedDateTime('2026-10-15 14:30:00');
    System.assertEquals(2026, planned.yearGmt());
    System.assertEquals(10, planned.monthGmt());
    System.assertEquals(15, planned.dayGmt());
    System.assertEquals(14, planned.hourGmt());
    System.assertEquals(30, planned.minuteGmt());
    System.assertEquals(
      '2026-10-15 14:30:00',
      VisitMonthlyPlanningService.formatPlannedDateTime(planned)
    );
  }

  @IsTest
  static void planningContext_setsEarliestPlanDateToTomorrow() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 25));
    System.assertEquals('2026-09-26', ctx.earliestPlanDate);
  }

  @IsTest
  static void submitPlan_rejectsPastAndTodayDates() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr' + token + '@test.com',
      External_Id__c = 'MGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Future Date Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'FUT_' + token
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 10, 5));

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-05 09:00:00';
    line.priorityGrowth = 0.5;

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningService.submitPlan(
          rep.Id,
          null,
          2026,
          10,
          new List<VisitMonthlyPlanningService.LineInput>{ line }
        );
      } catch (Exception e) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void syncAndSubmitApproveFlow() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr' + token + '@test.com',
      External_Id__c = 'MGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Planning Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PLAN_' + token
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
    System.assertNotEquals(null, auv);

    AccountTargetRevenue__c priorAtr = new AccountTargetRevenue__c(
      Account__c = acc.Id,
      Year__c = 2026,
      Month__c = 8,
      Type__c = 'Month',
      AlMokhtabar_Revenue__c = 100
    );
    AccountTargetRevenue__c currentAtr = new AccountTargetRevenue__c(
      Account__c = acc.Id,
      Year__c = 2026,
      Month__c = 9,
      Type__c = 'Month',
      AlMokhtabar_Revenue__c = 80
    );
    insert new List<AccountTargetRevenue__c>{ priorAtr, currentAtr };

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-15 09:00:00';
    line.priorityGrowth = 0.8;

    Visit_Plan__c draftPlan;
    System.runAs(rep) {
      draftPlan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      draftPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        draftPlan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    System.assertEquals('Submitted', draftPlan.Status__c);

    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(draftPlan.Id);
    }

    draftPlan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :draftPlan.Id];
    System.assertEquals('Approved', draftPlan.Status__c);

    List<Visit__c> visits = [
      SELECT Id, Account__c, Assigned_To__c, Visit_Type__c, Duration__c, Visit_Date__c
      FROM Visit__c
      WHERE Assigned_To__c = :rep.Id
    ];
    System.assertEquals(1, visits.size());
    System.assertEquals('Planned (Automatically)', visits[0].Visit_Type__c);
    System.assertEquals(30, visits[0].Duration__c);
    System.assertEquals(9, visits[0].Visit_Date__c.hourGmt());
  }

  @IsTest
  static void getPlanDetail_includesAllRepAccounts() {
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

    Account plannedAcc = new Account(
      Name = 'Planned Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PLN_' + token
    );
    Account unplannedAcc = new Account(
      Name = 'Unplanned Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'UPL_' + token
    );
    insert new List<Account>{ plannedAcc, unplannedAcc };

    insert new List<AccountTargetRevenue__c>{
      new AccountTargetRevenue__c(
        Account__c = plannedAcc.Id,
        Year__c = 2026,
        Month__c = 8,
        Type__c = 'Month',
        AlMokhtabar_Revenue__c = 100
      ),
      new AccountTargetRevenue__c(
        Account__c = plannedAcc.Id,
        Year__c = 2026,
        Month__c = 9,
        Type__c = 'Month',
        AlMokhtabar_Revenue__c = 80
      ),
      new AccountTargetRevenue__c(
        Account__c = unplannedAcc.Id,
        Year__c = 2026,
        Month__c = 8,
        Type__c = 'Month',
        AlMokhtabar_Revenue__c = 100
      ),
      new AccountTargetRevenue__c(
        Account__c = unplannedAcc.Id,
        Year__c = 2026,
        Month__c = 9,
        Type__c = 'Month',
        AlMokhtabar_Revenue__c = 80
      )
    };

    Assigned_User__c plannedAu = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = plannedAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c unplannedAu = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = unplannedAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ plannedAu, unplannedAu };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ plannedAu, unplannedAu }
    );
    Assigned_User_Visits__c plannedAuv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :plannedAu.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c unplannedAuv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :unplannedAu.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = plannedAuv.Id;
    line.accountId = plannedAcc.Id;
    line.plannedDate = '2026-10-15 09:00:00';
    line.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    VisitPlanApprovalService.PlanDetail detail;
    System.runAs(manager) {
      List<VisitPlanApprovalService.PlanSummary> pending =
        VisitPlanApprovalController.getPendingPlans();
      System.assert(!pending.isEmpty());
      detail = VisitPlanApprovalController.getPlanDetail(submittedPlan.Id);
    }

    System.assertEquals(2, detail.items.size());
    Map<Id, VisitMonthlyPlanningService.AccountPlanningRow> rowsByAuv =
      new Map<Id, VisitMonthlyPlanningService.AccountPlanningRow>();
    for (VisitMonthlyPlanningService.AccountPlanningRow row : detail.items) {
      rowsByAuv.put(row.assignedUserVisitsId, row);
    }
    System.assertNotEquals(null, rowsByAuv.get(plannedAuv.Id).plannedDate);
    System.assertEquals(null, rowsByAuv.get(unplannedAuv.Id).plannedDate);
    System.assertNotEquals(
      VisitPlanMagoService.getSortLastPlaceholder(),
      rowsByAuv.get(plannedAuv.Id).priorityGrowth
    );
    System.assertNotEquals(null, rowsByAuv.get(plannedAuv.Id).magoDisplayLabel);
    System.assertNotEquals(
      VisitPlanMagoService.getSortLastPlaceholder(),
      rowsByAuv.get(unplannedAuv.Id).priorityGrowth
    );
    System.assertNotEquals(null, rowsByAuv.get(unplannedAuv.Id).magoDisplayLabel);

    List<VisitMonthlyPlanningService.AccountPlanningRow> magoRows = VisitPlanAccountRowBuilder.build(
      rep.Id,
      Integer.valueOf(submittedPlan.Plan_Year__c),
      Integer.valueOf(submittedPlan.Plan_Month__c),
      submittedPlan.Id
    );
    Map<Id, VisitMonthlyPlanningService.AccountPlanningRow> magoByAuv =
      new Map<Id, VisitMonthlyPlanningService.AccountPlanningRow>();
    for (VisitMonthlyPlanningService.AccountPlanningRow row : magoRows) {
      magoByAuv.put(row.assignedUserVisitsId, row);
    }
    System.assertNotEquals(
      VisitPlanMagoService.getSortLastPlaceholder(),
      magoByAuv.get(unplannedAuv.Id).priorityGrowth
    );
    System.assertNotEquals(null, magoByAuv.get(unplannedAuv.Id).magoDisplayLabel);
  }

  @IsTest
  static void updatePlanItems_allowsManagerToAddUnplannedAccount() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgradd' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgradd' + token + '@test.com',
      External_Id__c = 'MGRADD_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repadd' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repadd' + token + '@test.com',
      External_Id__c = 'REPADD_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account plannedAcc = new Account(
      Name = 'Planned Add Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PAD_' + token
    );
    Account extraAcc = new Account(
      Name = 'Extra Add Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'EAD_' + token
    );
    insert new List<Account>{ plannedAcc, extraAcc };

    Assigned_User__c plannedAu = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = plannedAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c extraAu = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = extraAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ plannedAu, extraAu };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ plannedAu, extraAu }
    );
    Assigned_User_Visits__c plannedAuv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :plannedAu.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c extraAuv = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :extraAu.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput plannedLine = new VisitMonthlyPlanningService.LineInput();
    plannedLine.assignedUserVisitsId = plannedAuv.Id;
    plannedLine.accountId = plannedAcc.Id;
    plannedLine.plannedDate = '2026-10-15 09:00:00';
    plannedLine.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ plannedLine }
      );
    }

    VisitMonthlyPlanningService.LineInput plannedUpdate =
      new VisitMonthlyPlanningService.LineInput();
    plannedUpdate.assignedUserVisitsId = plannedAuv.Id;
    plannedUpdate.accountId = plannedAcc.Id;
    plannedUpdate.plannedDate = '2026-10-15 09:00:00';
    plannedUpdate.priorityGrowth = 0.8;

    VisitMonthlyPlanningService.LineInput extraLine =
      new VisitMonthlyPlanningService.LineInput();
    extraLine.assignedUserVisitsId = extraAuv.Id;
    extraLine.accountId = extraAcc.Id;
    extraLine.plannedDate = '2026-10-19 11:00:00';
    extraLine.priorityGrowth = 0.5;

    System.runAs(manager) {
      VisitPlanApprovalController.updatePlanItems(
        submittedPlan.Id,
        new List<VisitMonthlyPlanningService.LineInput>{ plannedUpdate, extraLine }
      );
      VisitPlanApprovalController.approvePlan(submittedPlan.Id);
    }

    System.assertEquals(
      2,
      [SELECT COUNT() FROM Visit_Plan_Item__c WHERE Visit_Plan__c = :submittedPlan.Id]
    );
    System.assertEquals(2, [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id]);
  }

  @IsTest
  static void updatePlanItems_allowsManagerToRescheduleVisit() {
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
      Name = 'Manager Edit Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MGRUPD_' + token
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
    line.plannedDate = '2026-10-15 09:00:00';
    line.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    VisitMonthlyPlanningService.LineInput updatedLine = new VisitMonthlyPlanningService.LineInput();
    updatedLine.assignedUserVisitsId = auv.Id;
    updatedLine.accountId = acc.Id;
    updatedLine.plannedDate = '2026-10-20 14:30:00';
    updatedLine.priorityGrowth = 0.8;

    System.runAs(manager) {
      VisitPlanApprovalController.updatePlanItems(
        submittedPlan.Id,
        new List<VisitMonthlyPlanningService.LineInput>{ updatedLine }
      );
      VisitPlanApprovalController.approvePlan(submittedPlan.Id);
    }

    Visit_Plan_Item__c item = [
      SELECT Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :submittedPlan.Id
      LIMIT 1
    ];
    System.assertEquals(20, item.Planned_Date__c.dayGmt());
    System.assertEquals(14, item.Planned_Date__c.hourGmt());
    System.assertEquals(30, item.Planned_Date__c.minuteGmt());

    Visit__c visit = [
      SELECT Visit_Date__c
      FROM Visit__c
      WHERE Assigned_To__c = :rep.Id
      LIMIT 1
    ];
    System.assertEquals(20, visit.Visit_Date__c.dayGmt());
    System.assertEquals(14, visit.Visit_Date__c.hourGmt());
  }

  @IsTest
  static void rejectPlan_clearsPlannedDates() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr' + token + '@test.com',
      External_Id__c = 'MGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'rep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep' + token + '@test.com',
      External_Id__c = 'REP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Reject Test Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'REJ_' + token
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
    line.plannedDate = '2026-10-15 09:00:00';
    line.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    System.runAs(manager) {
      VisitPlanApprovalController.rejectPlan(submittedPlan.Id, 'Reschedule needed');
    }

    submittedPlan = [
      SELECT Status__c, Rejection_Reason__c
      FROM Visit_Plan__c
      WHERE Id = :submittedPlan.Id
    ];
    System.assertEquals('Rejected', submittedPlan.Status__c);
    System.assertEquals('Reschedule needed', submittedPlan.Rejection_Reason__c);

    Visit_Plan_Item__c item = [
      SELECT Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :submittedPlan.Id
      LIMIT 1
    ];
    System.assertEquals(null, item.Planned_Date__c);
  }

  @IsTest
  static void saveDraft_rejectsMonthOutsidePlanningWindow() {
    resetPlanningTestState();
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(false);

    try {
      VisitMonthlyPlanningService.saveDraft(
        UserInfo.getUserId(),
        null,
        2026,
        8,
        new List<VisitMonthlyPlanningService.LineInput>()
      );
      System.assert(false, 'Expected saveDraft to reject August outside the planning window.');
    } catch (AuraHandledException expected) {
      System.assertNotEquals(null, expected);
    }
  }

  @IsTest
  static void validatePlanItemDates_rejectsDuplicateDateTime() {
    resetPlanningTestState();
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(2026, 10);

    VisitMonthlyPlanningService.LineInput line1 = new VisitMonthlyPlanningService.LineInput();
    line1.assignedUserVisitsId = UserInfo.getUserId();
    line1.accountId = UserInfo.getUserId();
    line1.plannedDate = '2026-10-15 09:00:00';

    VisitMonthlyPlanningService.LineInput line2 = new VisitMonthlyPlanningService.LineInput();
    line2.assignedUserVisitsId = UserInfo.getProfileId();
    line2.accountId = UserInfo.getProfileId();
    line2.plannedDate = '2026-10-15 09:00:00';

    try {
      VisitMonthlyPlanningService.validatePlanItemDates(
        new List<VisitMonthlyPlanningService.LineInput>{ line1, line2 },
        ctx,
        null
      );
      System.assert(false, 'Expected duplicate date/time validation to fail.');
    } catch (AuraHandledException expected) {
      System.assertNotEquals(null, expected);
    }
  }

  private static Boolean hasPlanMonth(
    List<VisitMonthlyPlanningService.PlanMonthRef> months,
    Integer year,
    Integer month
  ) {
    if (months == null) {
      return false;
    }
    for (VisitMonthlyPlanningService.PlanMonthRef ref : months) {
      if (ref != null && ref.year == year && ref.month == month) {
        return true;
      }
    }
    return false;
  }
}
