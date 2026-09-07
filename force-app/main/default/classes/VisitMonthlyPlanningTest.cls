@IsTest
private class VisitMonthlyPlanningTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
  }

  @IsTest
  static void planningWindow_openOn25th() {
    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContext(Date.newInstance(2026, 9, 25));
    System.assertEquals(true, ctx.windowOpen);
    System.assertEquals(2026, ctx.planYear);
    System.assertEquals(10, ctx.planMonth);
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
      AlMokhtabarWalkInRevenue__c = 100
    );
    AccountTargetRevenue__c currentAtr = new AccountTargetRevenue__c(
      Account__c = acc.Id,
      Year__c = 2026,
      Month__c = 9,
      Type__c = 'Month',
      AlMokhtabarWalkInRevenue__c = 80
    );
    insert new List<AccountTargetRevenue__c>{ priorAtr, currentAtr };

    VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 25));

    VisitMonthlyPlanningService.LineInput line = new VisitMonthlyPlanningService.LineInput();
    line.assignedUserVisitsId = auv.Id;
    line.accountId = acc.Id;
    line.plannedDate = '2026-10-15';
    line.priorityGrowth = 0.8;

    Visit_Plan__c draftPlan;
    System.runAs(rep) {
      draftPlan = VisitMonthlyPlanningService.saveDraft(
        rep.Id,
        null,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
      draftPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        draftPlan.Id,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    System.assertEquals('Submitted', draftPlan.Status__c);

    System.runAs(manager) {
      VisitPlanApprovalService.approvePlan(draftPlan.Id);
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
    line.plannedDate = '2026-10-15';
    line.priorityGrowth = 0.8;

    Visit_Plan__c submittedPlan;
    System.runAs(rep) {
      submittedPlan = VisitMonthlyPlanningService.submitPlan(
        rep.Id,
        null,
        new List<VisitMonthlyPlanningService.LineInput>{ line }
      );
    }

    System.runAs(manager) {
      VisitPlanApprovalService.rejectPlan(submittedPlan.Id, 'Reschedule needed');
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
}
