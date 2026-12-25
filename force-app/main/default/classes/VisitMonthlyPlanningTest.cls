@IsTest(IsParallel = false)
private class VisitMonthlyPlanningTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitMonthlyPlanningService.setDailyActivitiesTestDefault(0);
    VisitMonthlyPlanningService.setPlanningWindowDaysForTest(23, 7);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(true);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(true);
    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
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
    System.assertEquals(1, ctx.editablePlanMonths.size());
    System.assertEquals(10, ctx.editablePlanMonths[0].month);
  }

  @IsTest
  static void planningWindow_allowedMonths_earlyWrappedWindow() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 10, 5));
    System.assertEquals(true, ctx.windowOpen);
    System.assertEquals(2, ctx.allowedPlanMonths.size());
    System.assertEquals(9, ctx.allowedPlanMonths[0].month);
    System.assertEquals(10, ctx.allowedPlanMonths[1].month);
    System.assertEquals(1, ctx.editablePlanMonths.size());
    System.assertEquals(10, ctx.editablePlanMonths[0].month);
    System.assertEquals(10, ctx.planMonth);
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
  static void loadPlanningData_submittedPlan_staysLockedEvenWithWindowBypass() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrsub' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrsub' + token + '@test.com',
      External_Id__c = 'MGRSUB_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repsub' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repsub' + token + '@test.com',
      External_Id__c = 'REPSUB_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    insert new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Submitted',
      Manager__c = manager.Id,
      Submitted_Date__c = System.now()
    );

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }

    System.assertEquals('Submitted', result.planStatus);
    System.assertEquals(false, result.context.canEdit);
    System.assertEquals(false, result.context.addOnly);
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
  static void planningContext_earliestDateStartsFirstOfEditablePlanMonth() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 25));
    System.assertEquals('2026-10-01', ctx.earliestPlanDate);
  }

  @IsTest
  static void planningContextForPlanMonth_matchesEditableMonthEarliest() {
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(false);
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(2026, 11);
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 11, 2));
    ctx = VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(2026, 11);
    System.assertEquals('2026-11-01', ctx.earliestPlanDate);

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 11, 8));
    ctx = VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(2026, 11);
    // Planning window (23–7) is closed on the 8th; scheduling stays “from tomorrow”.
    System.assertEquals('2026-11-09', ctx.earliestPlanDate);
  }

  @IsTest
  static void saveDraft_allowsSchedulingOnTodayWhenWithinPlanMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reptoday' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reptoday' + token + '@test.com',
      External_Id__c = 'REPTDY_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Today Plan Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'TDY_' + token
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 11, 2));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-11-02 09:00:00';
    line.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        2026,
        11,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }
    System.assertNotEquals(null, plan.Id);
  }

  @IsTest
  static void submitPlan_rejectsDatesOutsidePlanMonth() {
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 10, 8));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-09-30 09:00:00';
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
  static void submitPlan_allowsPastDatesWithinOpenEditablePlanMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mg' + token).left(8),
      Email = 'mgpp' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgpp' + token + '@test.com',
      External_Id__c = 'MGPP_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rp' + token).left(8),
      Email = 'rpp' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rpp' + token + '@test.com',
      External_Id__c = 'REPP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Past In Month Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PIM_' + token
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 11, 15));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-11-03 09:00:00';
    line.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        11,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }
    System.assertEquals('Submitted', plan.Status__c);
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
  static void approvedPlan_allowsAddOnlyUntilPlanningWindowCloses() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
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

    Account accOne = new Account(
      Name = 'Add Only One ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ADD1_' + token
    );
    Account accTwo = new Account(
      Name = 'Add Only Two ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ADD2_' + token
    );
    insert new List<Account>{ accOne, accTwo };

    Assigned_User__c auOne = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accOne.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c auTwo = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accTwo.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ auOne, auTwo };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ auOne, auTwo }
    );

    Assigned_User_Visits__c auvOne = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auOne.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c auvTwo = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auTwo.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput scheduledLine = new VisitMonthlyPlanningService.LineInput();
    scheduledLine.assignedUserVisitsId = auvOne.Id;
    scheduledLine.accountId = accOne.Id;
    scheduledLine.plannedDate = '2026-10-12 09:00:00';
    scheduledLine.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ scheduledLine }
      );
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ scheduledLine }
      );
    }

    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }
    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :accOne.Id]
    );

    VisitMonthlyPlanningService.PlanningDataResult planningData;
    System.runAs(rep) {
      planningData = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }
    System.assertEquals('Approved', planningData.planStatus);
    System.assertEquals(true, planningData.context.canEdit);
    System.assertEquals(true, planningData.context.addOnly);
  }

  @IsTest
  static void approvedPlan_addOnlyAutosaveAndBlockReschedule() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr2' + token).left(8),
      Email = 'mgradd2' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgradd2' + token + '@test.com',
      External_Id__c = 'MGRADD2_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep2' + token).left(8),
      Email = 'repadd2' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repadd2' + token + '@test.com',
      External_Id__c = 'REPADD2_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account accOne = new Account(
      Name = 'Add Only One B ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ADD1B_' + token
    );
    Account accTwo = new Account(
      Name = 'Add Only Two B ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ADD2B_' + token
    );
    insert new List<Account>{ accOne, accTwo };

    Assigned_User__c auOne = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accOne.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c auTwo = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accTwo.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ auOne, auTwo };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ auOne, auTwo }
    );

    Assigned_User_Visits__c auvOne = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auOne.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c auvTwo = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auTwo.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput scheduledLine = new VisitMonthlyPlanningService.LineInput();
    scheduledLine.assignedUserVisitsId = auvOne.Id;
    scheduledLine.accountId = accOne.Id;
    scheduledLine.plannedDate = '2026-10-12 09:00:00';
    scheduledLine.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ scheduledLine }
      );
    }
    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.LineInput keptLine = new VisitMonthlyPlanningService.LineInput();
    keptLine.assignedUserVisitsId = auvOne.Id;
    keptLine.accountId = accOne.Id;
    keptLine.plannedDate = '2026-10-12 09:00:00';
    keptLine.priorityGrowth = 0.5;

    VisitMonthlyPlanningService.LineInput addedLine = new VisitMonthlyPlanningService.LineInput();
    addedLine.assignedUserVisitsId = auvTwo.Id;
    addedLine.accountId = accTwo.Id;
    addedLine.plannedDate = '2026-10-18 09:00:00';
    addedLine.priorityGrowth = 0.6;

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ keptLine, addedLine }
      );
    }

    VisitMonthlyPlanningService.LineInput removedLine = new VisitMonthlyPlanningService.LineInput();
    removedLine.assignedUserVisitsId = auvOne.Id;
    removedLine.accountId = accOne.Id;
    removedLine.plannedDate = null;
    removedLine.priorityGrowth = 0.5;

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ removedLine, addedLine }
      );
    }

    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM Visit_Plan_Item__c
        WHERE
          Visit_Plan__c = :plan.Id
          AND Assigned_User_Visits__c = :auvOne.Id
          AND Planned_Date__c != NULL
      ],
      'Autosave must not clear existing approved visits when a row omits the date.'
    );

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals(
      'Draft',
      plan.Status__c,
      'Adding visits after approval should reopen the plan header as Draft.'
    );
  }

  @IsTest
  static void approvedPlanWithMissingVisits_reopensAsDraftOnLoad() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('orp' + token).left(8),
      Email = 'orp' + token + '@test.com',
      LastName = 'RepOrphan',
      ProfileId = p.Id,
      Username = 'orp' + token + '@test.com',
      External_Id__c = 'ORP_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Orphan Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ORACC_' + token
    );
    insert acc;

    Datetime planned = DateTime.newInstanceGmt(2026, 10, 12, 9, 0, 0);
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Approved',
      Approved_Date__c = System.now(),
      Approved_By__c = UserInfo.getUserId()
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
      Planned_Date__c = planned
    );

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(false);

    System.runAs(rep) {
      VisitMonthlyPlanningService.PlanningDataResult result =
        VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
      System.assertEquals(
        'Approved',
        result.planStatus,
        'Legacy unmaterialized lines should not flip an approved header on load'
      );
    }

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);
  }

  @IsTest
  static void addOnly_sameDisplayNameTwoAccountCodes_secondAccountCanBeScheduled() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    String sharedName = 'Shared Name ' + token;

    User manager = new User(
      Alias = ('mgrdn' + token).left(8),
      Email = 'mgrdn' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrdn' + token + '@test.com',
      External_Id__c = 'MGRDN_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('repdn' + token).left(8),
      Email = 'repdn' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repdn' + token + '@test.com',
      External_Id__c = 'REPDN_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account accOne = new Account(
      Name = sharedName,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CODEA_' + token
    );
    Account accTwo = new Account(
      Name = sharedName,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CODEB_' + token
    );
    insert new List<Account>{ accOne, accTwo };

    Assigned_User__c auOne = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accOne.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c auTwo = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accTwo.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ auOne, auTwo };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(
      new List<Assigned_User__c>{ auOne, auTwo }
    );

    Assigned_User_Visits__c auvOne = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auOne.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c auvTwo = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auTwo.Id
      LIMIT 1
    ];

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput scheduledLine = new VisitMonthlyPlanningService.LineInput();
    scheduledLine.assignedUserVisitsId = auvOne.Id;
    scheduledLine.accountId = accOne.Id;
    scheduledLine.plannedDate = '2026-10-12 09:00:00';
    scheduledLine.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ scheduledLine }
      );
    }
    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.LineInput keptLine = new VisitMonthlyPlanningService.LineInput();
    keptLine.assignedUserVisitsId = auvOne.Id;
    keptLine.accountId = accOne.Id;
    keptLine.plannedDate = '2026-10-12 09:00:00';
    keptLine.priorityGrowth = 0.5;

    VisitMonthlyPlanningService.LineInput addedLine = new VisitMonthlyPlanningService.LineInput();
    addedLine.assignedUserVisitsId = auvTwo.Id;
    addedLine.accountId = accTwo.Id;
    addedLine.plannedDate = '2026-10-18 09:00:00';
    addedLine.priorityGrowth = 0.6;

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ keptLine, addedLine }
      );
    }

    Visit_Plan__c planAfterSave = [
      SELECT Status__c, Approved_Date__c
      FROM Visit_Plan__c
      WHERE Id = :plan.Id
    ];
    System.assert(
      VisitMonthlyPlanningService.isAddOnlyPlan(planAfterSave),
      'Expected add-only after approval'
    );
    System.assertEquals(
      2,
      [
        SELECT COUNT()
        FROM Assigned_User_Visits__c
        WHERE User__c = :rep.Id AND Account__c IN (:accOne.Id, :accTwo.Id)
      ]
    );
    System.assertEquals(
    1,
    [
      SELECT COUNT()
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :plan.Id AND Account__c = :accTwo.Id AND Planned_Date__c != NULL
    ],
    'Second account code must accept a new planned date while first is approved'
  );
  System.assertEquals(
    0,
    [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :accTwo.Id],
    'Second account should not gain a Visit__c until the addition is approved'
  );
  }

  @IsTest
  static void validatePlanItemDates_addOnly_skipsRescheduleVsOtherMaterializedDate() {
    resetPlanningTestState();
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rv' + token).left(8),
      Email = 'repvpm' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repvpm' + token + '@test.com',
      External_Id__c = 'REPVPM_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'VPM Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPM_' + token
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
      Status__c = 'Approved'
    );
    insert plan;

    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 10, 5, 9, 0, 0),
      Duration__c = 30
    );

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-20 10:00:00';
    line.priorityGrowth = 0.5;

    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanMonthContextForTest(
        2026,
        10,
        rep.Id,
        Date.newInstance(2026, 9, 25)
      );

    VisitMonthlyPlanningService.validatePlanItemDates(
      new List<VisitMonthlyPlanningService.LineInput>{ line },
      ctx,
      rep.Id,
      plan.Id,
      true
    );
  }

  @IsTest
  static void amDepartment_allowsSecondPlannedDateForAccountWithMaterializedVisit() {
    resetPlanningTestState();
    VisitPlanRepOffDaysService.clearTestCaches();

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('am' + token).left(8),
      Email = 'repam' + token + '@test.com',
      LastName = 'Rep AM',
      ProfileId = p.Id,
      UserName = 'repam' + token + '@test.com',
      External_Id__c = 'REPAM_' + token,
      Company__c = 'Al Mokhtabar',
      Department = 'AM',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'AM Multi ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'AMM_' + token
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

    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 10, 5, 9, 0, 0),
      Duration__c = 30
    );

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-20 10:00:00';

    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanMonthContextForTest(
        2026,
        10,
        rep.Id,
        Date.newInstance(2026, 9, 25)
      );

    VisitMonthlyPlanningService.validatePlanItemDates(
      new List<VisitMonthlyPlanningService.LineInput>{ line },
      ctx,
      rep.Id,
      null,
      false
    );

    System.assertEquals(
      true,
      VisitPlanRepOffDaysService.allowsMultipleVisitsPerAccount(rep.Id)
    );
    VisitMonthlyPlanningService.PlanningDataResult data;
    System.runAs(rep) {
      data = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }
    System.assertEquals(true, data.context.allowMultipleVisitsPerAccount);
  }

  @IsTest
  static void amDepartment_saveDraft_persistsMultipleDatesForSameAccount() {
    resetPlanningTestState();
    VisitPlanRepOffDaysService.clearTestCaches();
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('amm' + token).left(8),
      Email = 'repamm' + token + '@test.com',
      LastName = 'Rep AM',
      ProfileId = p.Id,
      UserName = 'repamm' + token + '@test.com',
      External_Id__c = 'REPAMM_' + token,
      Company__c = 'Al Mokhtabar',
      Department = 'AM',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'AM Multi Date ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'AMMD_' + token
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

    VisitMonthlyPlanningService.LineInput firstLine = new VisitMonthlyPlanningService.LineInput();
    firstLine.assignedUserVisitsId = auv.Id;
    firstLine.accountId = acc.Id;
    firstLine.plannedDate = '2026-10-08 09:00:00';
    VisitMonthlyPlanningService.LineInput secondLine = new VisitMonthlyPlanningService.LineInput();
    secondLine.assignedUserVisitsId = auv.Id;
    secondLine.accountId = acc.Id;
    secondLine.plannedDate = '2026-10-15 09:00:00';

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ firstLine, secondLine }
      );
    }

    System.assertEquals(
      2,
      [
        SELECT COUNT()
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :plan.Id AND Assigned_User_Visits__c = :auv.Id
      ]
    );

    VisitMonthlyPlanningService.PlanningDataResult data;
    System.runAs(rep) {
      data = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }
    VisitMonthlyPlanningService.AccountPlanningRow row = data.accounts[0];
    System.assertNotEquals(null, row.plannedDate);
    System.assertEquals(1, row.additionalPlannedDates.size());
  }

  @IsTest
  static void saveDraft_addOnly_acceptsDateOnlyPayloadForExistingVisitTime() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrdt' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrdt' + token + '@test.com',
      External_Id__c = 'MGRDT_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repdt' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repdt' + token + '@test.com',
      External_Id__c = 'REPDT_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Date Time Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'DT_' + token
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
    line.plannedDate = '2026-10-14 14:30:00';
    line.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }
    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.LineInput autosaveLine = new VisitMonthlyPlanningService.LineInput();
    autosaveLine.assignedUserVisitsId = auv.Id;
    autosaveLine.accountId = acc.Id;
    autosaveLine.plannedDate = '2026-10-14';
    autosaveLine.priorityGrowth = 0.5;

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ autosaveLine }
      );
    }

    Visit_Plan_Item__c item = [
      SELECT Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :plan.Id
      LIMIT 1
    ];
    System.assertEquals(14, item.Planned_Date__c.hourGmt());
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
      detail = VisitPlanApprovalController.getPlanDetail(submittedPlan.Id, null, null);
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
        null,
        null,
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
        null,
        null,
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
  static void updatePlanItems_allowsManagerToEditPriorQualifyingMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrsep' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrsep' + token + '@test.com',
      External_Id__c = 'MGRSEP_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repsep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repsep' + token + '@test.com',
      External_Id__c = 'REPSEP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'September Edit Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SEP_' + token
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

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput octoberLine = new VisitMonthlyPlanningService.LineInput();
    octoberLine.assignedUserVisitsId = auv.Id;
    octoberLine.accountId = acc.Id;
    octoberLine.plannedDate = '2026-10-15 09:00:00';
    octoberLine.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ octoberLine }
      );
    }

    VisitMonthlyPlanningService.LineInput septemberLine =
      new VisitMonthlyPlanningService.LineInput();
    septemberLine.assignedUserVisitsId = auv.Id;
    septemberLine.accountId = acc.Id;
    septemberLine.plannedDate = '2026-09-18 10:00:00';
    septemberLine.priorityGrowth = 0.8;

    System.runAs(manager) {
      VisitPlanApprovalController.updatePlanItems(
        submittedPlan.Id,
        2026,
        9,
        new List<VisitMonthlyPlanningService.LineInput>{ septemberLine }
      );
    }

    Visit_Plan__c septemberPlan = [
      SELECT Id
      FROM Visit_Plan__c
      WHERE User__c = :rep.Id AND Plan_Year__c = 2026 AND Plan_Month__c = 9
      LIMIT 1
    ];
    Visit_Plan_Item__c item = [
      SELECT Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :septemberPlan.Id
      LIMIT 1
    ];
    System.assertEquals(18, item.Planned_Date__c.dayGmt());
  }

  @IsTest
  static void rejectPlan_keepsPlannedDatesWhenRejectingSubmittedPlan() {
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
    System.assertEquals(15, item.Planned_Date__c.dayGmt());
  }

  @IsTest
  static void rejectPlan_preservesMaterializedVisitsOnApprovedPlan() {
    resetPlanningTestState();
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(true);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr2' + token).left(8),
      Email = 'mgr2' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr2' + token + '@test.com',
      External_Id__c = 'MGR2_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep2' + token).left(8),
      Email = 'rep2' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep2' + token + '@test.com',
      External_Id__c = 'REP2_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account approvedAcc = new Account(
      Name = 'Approved Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'APACC_' + token
    );
    Account pendingAcc = new Account(
      Name = 'Pending Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'PDACC_' + token
    );
    insert new List<Account>{ approvedAcc, pendingAcc };

    List<Assigned_User__c> aus = new List<Assigned_User__c>{
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = approvedAcc.Id,
        Status__c = 'Active',
        Company__c = 'Al Mokhtabar'
      ),
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = pendingAcc.Id,
        Status__c = 'Active',
        Company__c = 'Al Mokhtabar'
      )
    };
    insert aus;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(aus);
    Map<Id, Assigned_User_Visits__c> auvByAccount = new Map<Id, Assigned_User_Visits__c>();
    for (Assigned_User_Visits__c auv : [
      SELECT Id, Account__c
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c IN :aus
    ]) {
      auvByAccount.put(auv.Account__c, auv);
    }

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput approvedLine = new VisitMonthlyPlanningService.LineInput();
    approvedLine.assignedUserVisitsId = auvByAccount.get(approvedAcc.Id).Id;
    approvedLine.accountId = approvedAcc.Id;
    approvedLine.plannedDate = '2026-10-10 09:00:00';
    approvedLine.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ approvedLine }
      );
    }

    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.LineInput pendingLine = new VisitMonthlyPlanningService.LineInput();
    pendingLine.assignedUserVisitsId = auvByAccount.get(pendingAcc.Id).Id;
    pendingLine.accountId = pendingAcc.Id;
    pendingLine.plannedDate = '2026-10-18 09:00:00';
    pendingLine.priorityGrowth = 0.5;

    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ approvedLine, pendingLine }
      );
    }

    System.runAs(manager) {
      VisitPlanApprovalController.rejectPlan(plan.Id, 'Reject new additions only');
    }

    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);

    Map<Id, Visit_Plan_Item__c> itemsByAccount = new Map<Id, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : [
      SELECT Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :plan.Id
    ]) {
      itemsByAccount.put(item.Account__c, item);
    }
    System.assertNotEquals(null, itemsByAccount.get(approvedAcc.Id).Planned_Date__c);
    System.assertEquals(null, itemsByAccount.get(pendingAcc.Id).Planned_Date__c);
    System.assertEquals(1, [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id]);
  }

  @IsTest
  static void saveDraft_rejectsWindowMonthThatIsNotPlanningTarget() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reptgt' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reptgt' + token + '@test.com',
      External_Id__c = 'REPTGT_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningService.saveDraft(
          rep.Id,
          null,
          2026,
          9,
          new List<VisitMonthlyPlanningService.LineInput>()
        );
      } catch (AuraHandledException ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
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
  static void validatePlanItemDates_allowsMultipleAccountsOnSameDay() {
    resetPlanningTestState();
    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(2026, 10);

    VisitMonthlyPlanningService.LineInput line1 = new VisitMonthlyPlanningService.LineInput();
    line1.assignedUserVisitsId = UserInfo.getUserId();
    line1.accountId = UserInfo.getUserId();
    line1.plannedDate = '2026-10-15';

    VisitMonthlyPlanningService.LineInput line2 = new VisitMonthlyPlanningService.LineInput();
    line2.assignedUserVisitsId = UserInfo.getProfileId();
    line2.accountId = UserInfo.getProfileId();
    line2.plannedDate = '2026-10-15';

    VisitMonthlyPlanningService.validatePlanItemDates(
      new List<VisitMonthlyPlanningService.LineInput>{ line1, line2 },
      ctx,
      null
    );
  }

  @IsTest
  static void applyMinimumVisitRequirements_countsThroughPlanningWindowMonthEnd() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repwd' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repwd' + token + '@test.com',
      External_Id__c = 'REPWD_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    rep.Daily_Activities__c = 1;
    update rep;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 24));

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }

    System.assertEquals('2026-10-01', result.context.minVisitCountRangeStart);
    System.assertEquals('2026-10-31', result.context.minVisitCountRangeEnd);
    System.assertEquals(
      VisitPlanRepOffDaysService.countWorkingDays(
        rep.Id,
        Date.newInstance(2026, 10, 1),
        Date.newInstance(2026, 10, 31)
      ),
      result.context.planningWorkingDaysRemaining
    );
    System.assertEquals(true, result.context.minVisitsRequired > 7);
  }

  @IsTest
  static void loadPlanningData_countsMaterializedVisitsInMinimumRangeNotOnlyPlanMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmat' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmat' + token + '@test.com',
      External_Id__c = 'REPMAT_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 4; i++) {
      accounts.add(
        new Account(
          Name = 'Mat Account ' + i + ' ' + token,
          AccountType__c = 'Dr Lead',
          External_Id__c = 'MAT_' + i + '_' + token
        )
      );
    }
    insert accounts;

    List<Visit__c> visits = new List<Visit__c>();
    List<Date> visitDates = new List<Date>{
      Date.newInstance(2026, 9, 26),
      Date.newInstance(2026, 9, 27),
      Date.newInstance(2026, 10, 6),
      Date.newInstance(2026, 10, 7)
    };
    for (Integer i = 0; i < 4; i++) {
      visits.add(
        new Visit__c(
          Account__c = accounts[i].Id,
          Assigned_To__c = rep.Id,
          Visit_Type__c = 'Planned (Automatically)',
          Visit_Date__c = DateTime.newInstanceGmt(
            visitDates[i].year(),
            visitDates[i].month(),
            visitDates[i].day(),
            9,
            0,
            0
          )
        )
      );
    }
    insert visits;

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 24));

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }

    System.assertEquals('2026-10-01', result.context.minVisitCountRangeStart);
    System.assertEquals('2026-10-31', result.context.minVisitCountRangeEnd);
    System.assertEquals(2, result.context.materializedVisitCount);
    System.assertEquals(2, result.context.materializedVisitKeys.size());
  }

  @IsTest
  static void saveDraft_allowsExistingVisitsBeforeEarliestPlanDateOnAutosave() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrear' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrear' + token + '@test.com',
      External_Id__c = 'MGREAR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repear' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repear' + token + '@test.com',
      External_Id__c = 'REPEAR_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Earliest Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'EAR_' + token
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

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }
    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 27));

    VisitMonthlyPlanningService.LineInput autosaveLine = new VisitMonthlyPlanningService.LineInput();
    autosaveLine.assignedUserVisitsId = auv.Id;
    autosaveLine.accountId = acc.Id;
    autosaveLine.plannedDate = '2026-10-14';
    autosaveLine.priorityGrowth = 0.5;

    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ autosaveLine }
      );
    }
  }

  @IsTest
  static void resolvePlanningWindowCalendarRange_expandsToFullAllowedMonths() {
    VisitMonthlyPlanningService.PlanMonthRef sep =
      new VisitMonthlyPlanningService.PlanMonthRef();
    sep.year = 2026;
    sep.month = 9;
    VisitMonthlyPlanningService.PlanMonthRef oct =
      new VisitMonthlyPlanningService.PlanMonthRef();
    oct.year = 2026;
    oct.month = 10;

    List<Date> range = VisitMonthlyPlanningService.resolvePlanningWindowCalendarRange(
      new List<VisitMonthlyPlanningService.PlanMonthRef>{ sep, oct },
      Date.newInstance(2026, 9, 25),
      Date.newInstance(2026, 10, 31)
    );

    System.assertEquals(Date.newInstance(2026, 9, 1), range[0]);
    System.assertEquals(Date.newInstance(2026, 10, 31), range[1]);
  }

  @IsTest
  static void loadPlanningData_pendingVisitKeysScopedToPlanMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmwm' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmwm' + token + '@test.com',
      External_Id__c = 'REPMWM_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account accSep = new Account(
      Name = 'Sep Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SEPWM_' + token
    );
    Account accOct = new Account(
      Name = 'Oct Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'OCTWM_' + token
    );
    insert new List<Account>{ accSep, accOct };

    Assigned_User__c auSep = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accSep.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    Assigned_User__c auOct = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = accOct.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert new List<Assigned_User__c>{ auSep, auOct };
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ auSep, auOct });

    Assigned_User_Visits__c auvSep = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auSep.Id
      LIMIT 1
    ];
    Assigned_User_Visits__c auvOct = [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c = :auOct.Id
      LIMIT 1
    ];

    Visit_Plan__c sepPlan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 9,
      Status__c = 'Draft'
    );
    Visit_Plan__c octPlan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Draft'
    );
    insert new List<Visit_Plan__c>{ sepPlan, octPlan };

    insert new List<Visit_Plan_Item__c>{
      new Visit_Plan_Item__c(
        Visit_Plan__c = sepPlan.Id,
        Assigned_User_Visits__c = auvSep.Id,
        Account__c = accSep.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 9, 28, 9, 0, 0)
      ),
      new Visit_Plan_Item__c(
        Visit_Plan__c = octPlan.Id,
        Assigned_User_Visits__c = auvOct.Id,
        Account__c = accOct.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 15, 9, 0, 0)
      )
    };

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 24));

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 9);
    }

    System.assertEquals(false, result.context.isActivePlanningMonth);
    System.assertEquals(false, result.context.canEdit);
    System.assertEquals(1, result.context.pendingPlanVisitKeys.size());
    System.assertEquals(0, result.context.materializedVisitCount);

    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 10);
    }
    System.assertEquals(true, result.context.isActivePlanningMonth);
    System.assertEquals(true, result.context.canEdit);
    System.assertEquals(1, result.context.pendingPlanVisitKeys.size());
  }

  @IsTest
  static void loadPlanningData_materializedCountIgnoresUnapprovedPlanItems() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmpi' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmpi' + token + '@test.com',
      External_Id__c = 'REPMPI_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'MPI Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MPI_' + token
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
      Plan_Month__c = 9,
      Status__c = 'Draft'
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Assigned_User_Visits__c = auv.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 9, 28, 9, 0, 0)
    );

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 24));

    VisitMonthlyPlanningService.PlanningDataResult result;
    System.runAs(rep) {
      result = VisitMonthlyPlanningService.loadPlanningData(rep.Id, 2026, 9);
    }

    System.assertEquals(0, result.context.materializedVisitCount);
    System.assertEquals(
      1,
      VisitPlanApprovalService.countVisitsTowardMinimum(
        rep.Id,
        Date.valueOf(result.context.minVisitCountRangeStart),
        Date.valueOf(result.context.minVisitCountRangeEnd),
        null
      )
    );
  }

  @IsTest
  static void saveDraft_addOnly_allowsRemovingPendingNotApprovedVisit() {
    resetPlanningTestState();
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrpend' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrpend' + token + '@test.com',
      External_Id__c = 'MGRPEND_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reppend' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reppend' + token + '@test.com',
      External_Id__c = 'REPPEND_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account accOne = new Account(
      Name = 'Approved Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'AP1_' + token
    );
    Account accTwo = new Account(
      Name = 'Pending Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'AP2_' + token
    );
    insert new List<Account>{ accOne, accTwo };

    List<Assigned_User__c> aus = new List<Assigned_User__c>{
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = accOne.Id,
        Status__c = 'Active',
        Company__c = 'Al Mokhtabar'
      ),
      new Assigned_User__c(
        User__c = rep.Id,
        Account__c = accTwo.Id,
        Status__c = 'Active',
        Company__c = 'Al Mokhtabar'
      )
    };
    insert aus;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(aus);
    Map<Id, Assigned_User_Visits__c> auvByAcc = new Map<Id, Assigned_User_Visits__c>();
    for (Assigned_User_Visits__c auv : [
      SELECT Id, Account__c
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c IN :aus
    ]) {
      auvByAcc.put(auv.Account__c, auv);
    }

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput approvedLine = new VisitMonthlyPlanningService.LineInput();
    approvedLine.assignedUserVisitsId = auvByAcc.get(accOne.Id).Id;
    approvedLine.accountId = accOne.Id;
    approvedLine.plannedDate = '2026-10-14 09:00:00';
    approvedLine.priorityGrowth = 0.5;

    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ approvedLine }
      );
    }
    System.runAs(manager) {
      VisitPlanApprovalController.approvePlan(plan.Id);
    }

    VisitMonthlyPlanningService.LineInput keptLine = new VisitMonthlyPlanningService.LineInput();
    keptLine.assignedUserVisitsId = auvByAcc.get(accOne.Id).Id;
    keptLine.accountId = accOne.Id;
    keptLine.plannedDate = '2026-10-14';
    keptLine.priorityGrowth = 0.5;

    VisitMonthlyPlanningService.LineInput pendingLine = new VisitMonthlyPlanningService.LineInput();
    pendingLine.assignedUserVisitsId = auvByAcc.get(accTwo.Id).Id;
    pendingLine.accountId = accTwo.Id;
    pendingLine.plannedDate = '2026-10-18 09:00:00';
    pendingLine.priorityGrowth = 0.6;

    VisitMonthlyPlanningService.LineInput clearedPending = new VisitMonthlyPlanningService.LineInput();
    clearedPending.assignedUserVisitsId = auvByAcc.get(accTwo.Id).Id;
    clearedPending.accountId = accTwo.Id;
    clearedPending.plannedDate = null;
    clearedPending.priorityGrowth = 0.6;

    Test.startTest();
    System.runAs(rep) {
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ keptLine, pendingLine }
      );
      VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        plan.Id,
        2026,
        10,
        new List<VisitMonthlyPlanningService.LineInput>{ keptLine, clearedPending }
      );
    }
    Test.stopTest();

    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :plan.Id AND Planned_Date__c != NULL
      ]
    );
    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :accOne.Id]
    );
  }

  @IsTest
  static void computeMinimumVisitsFromDailyActivities_multipliesDailyByWorkingDays() {
    System.assertEquals(
      15,
      VisitMonthlyPlanningService.computeMinimumVisitsFromDailyActivities(3, 5)
    );
    System.assertEquals(
      0,
      VisitMonthlyPlanningService.computeMinimumVisitsFromDailyActivities(null, 5)
    );
    System.assertEquals(
      5,
      VisitMonthlyPlanningService.computeMinimumVisitsFromDailyActivities(1, 5)
    );
    System.assertEquals(
      0,
      VisitMonthlyPlanningService.computeMinimumVisitsFromDailyActivities(3, 0)
    );
  }

  @IsTest
  static void submitPlan_rejectsWhenBelowMinimumVisits() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrmin' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrmin' + token + '@test.com',
      External_Id__c = 'MGRMIN_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmin' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmin' + token + '@test.com',
      External_Id__c = 'REPMIN_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    rep.Daily_Activities__c = 5;
    update rep;

    Account acc = new Account(
      Name = 'Minimum Visit Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MIN_' + token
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
    VisitMonthlyPlanningService.setMinVisitsRequiredForTest(50);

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
      } catch (Exception ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void submitPlan_rejectsWhenWindowTotalBelowMinimumAcrossPlanMonths() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrwin' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrwin' + token + '@test.com',
      External_Id__c = 'MGRWIN_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repwin' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repwin' + token + '@test.com',
      External_Id__c = 'REPWIN_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      Daily_Activities__c = 5,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    List<Account> accounts = new List<Account>{
      new Account(
        Name = 'Win Acc A ' + token,
        AccountType__c = 'Dr Lead',
        External_Id__c = 'WINA_' + token
      ),
      new Account(
        Name = 'Win Acc B ' + token,
        AccountType__c = 'Dr Lead',
        External_Id__c = 'WINB_' + token
      )
    };
    insert accounts;

    List<Assigned_User__c> aus = new List<Assigned_User__c>();
    for (Account acc : accounts) {
      aus.add(
        new Assigned_User__c(
          User__c = rep.Id,
          Account__c = acc.Id,
          Status__c = 'Active',
          Company__c = 'Al Mokhtabar'
        )
      );
    }
    insert aus;
    AssignedUserVisitsSyncService.syncFromAssignedUsers(aus);
    Map<Id, Assigned_User_Visits__c> auvByAccount = new Map<Id, Assigned_User_Visits__c>();
    for (Assigned_User_Visits__c auv : [
      SELECT Id, Account__c
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c IN :aus
    ]) {
      auvByAccount.put(auv.Account__c, auv);
    }

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));
    VisitMonthlyPlanningService.setMinVisitsRequiredForTest(50);

    VisitMonthlyPlanningService.LineInput sepLine = new VisitMonthlyPlanningService.LineInput();
    sepLine.assignedUserVisitsId = auvByAccount.get(accounts[0].Id).Id;
    sepLine.accountId = accounts[0].Id;
    sepLine.plannedDate = '2026-09-28 09:00:00';
    sepLine.priorityGrowth = 0.5;

    VisitMonthlyPlanningService.LineInput octLine = new VisitMonthlyPlanningService.LineInput();
    octLine.assignedUserVisitsId = auvByAccount.get(accounts[1].Id).Id;
    octLine.accountId = accounts[1].Id;
    octLine.plannedDate = '2026-10-06 09:00:00';
    octLine.priorityGrowth = 0.5;

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningService.submitPlan(
          rep.Id,
          null,
          2026,
          10,
          new List<VisitMonthlyPlanningService.LineInput>{ octLine }
        );
      } catch (Exception ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
  }

  @IsTest
  static void saveDraft_allowsNovemberWhenOctoberHasMaterializedVisitForAccount() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repcal' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repcal' + token + '@test.com',
      External_Id__c = 'REPCAL_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Calendar Lock Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CAL_' + token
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

    insert new Visit__c(
      Account__c = acc.Id,
      Assigned_To__c = rep.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 10, 26, 9, 0, 0)
    );

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 10, 25));

    VisitMonthlyPlanningService.LineInput novLine = new VisitMonthlyPlanningService.LineInput();
    novLine.assignedUserVisitsId = auv.Id;
    novLine.accountId = acc.Id;
    novLine.plannedDate = '2026-11-10 09:00:00';
    novLine.priorityGrowth = 0.5;

    Visit_Plan__c novPlan;
    System.runAs(rep) {
      novPlan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        2026,
        11,
        new List<VisitMonthlyPlanningService.LineInput>{ novLine }
      );
    }

    System.assertNotEquals(null, novPlan.Id);
    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :novPlan.Id AND Account__c = :acc.Id AND Planned_Date__c != NULL
      ]
    );
  }

  @IsTest
  static void saveDraft_rejectsSecondVisitInSamePlanMonthWhenMaterialized() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repcal2' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repcal2' + token + '@test.com',
      External_Id__c = 'REPCAL2_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Same Month Lock ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SML_' + token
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

    insert new Visit__c(
      Account__c = acc.Id,
      Assigned_To__c = rep.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 10, 26, 9, 0, 0)
    );

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 10, 10));
    VisitMonthlyPlanningService.setPlanningWindowBypassForTest(true);

    VisitMonthlyPlanningService.LineInput octLine = new VisitMonthlyPlanningService.LineInput();
    octLine.assignedUserVisitsId = auv.Id;
    octLine.accountId = acc.Id;
    octLine.plannedDate = '2026-10-14 09:00:00';
    octLine.priorityGrowth = 0.5;

    Boolean threw = false;
    System.runAs(rep) {
      try {
        VisitMonthlyPlanningService.saveDraft(
          rep.Id,
          null,
          2026,
          10,
          new List<VisitMonthlyPlanningService.LineInput>{ octLine }
        );
      } catch (Exception ex) {
        threw = true;
      }
    }
    System.assertEquals(true, threw);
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
