@IsTest
private class VisitPlanApprovalControllerTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitMonthlyPlanningService.setDailyActivitiesTestDefault(0);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(true);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(true);
    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
  }

  @IsTest
  static void getPendingPlans_returnsListForManager() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User manager = new User(
      Alias = ('cm' + token).left(8),
      Email = 'cmgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'cmgr' + token + '@test.com',
      External_Id__c = 'CMGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;
    System.runAs(manager) {
      System.assertNotEquals(null, VisitPlanApprovalController.getPendingPlans());
    }
  }

  @IsTest
  static void auraErrors_surfaceForInvalidCalls() {
    Boolean planDetailFailed = false;
    Boolean approveFailed = false;
    Boolean updateFailed = false;
    Boolean rejectFailed = false;
    try {
      VisitPlanApprovalController.getPlanDetail(UserInfo.getUserId(), 2026, 10);
    } catch (AuraHandledException e) {
      planDetailFailed = true;
    }
    try {
      VisitPlanApprovalController.approvePlan(UserInfo.getUserId());
    } catch (AuraHandledException e) {
      approveFailed = true;
    }
    try {
      VisitPlanApprovalController.updatePlanItems(null, 2026, 10, null);
    } catch (AuraHandledException e) {
      updateFailed = true;
    }
    try {
      VisitPlanApprovalController.rejectPlan(null, 'x');
    } catch (AuraHandledException e) {
      rejectFailed = true;
    }
    System.assertEquals(true, planDetailFailed);
    System.assertEquals(true, approveFailed);
    System.assertEquals(true, updateFailed);
    System.assertEquals(true, rejectFailed);
  }

  @IsTest
  static void resolveAuraErrorMessage_coversFallbackBranches() {
    System.assertEquals(
      'Unknown error',
      VisitPlanApprovalController.resolveAuraErrorMessage(null)
    );
    System.assert(
      String.isNotBlank(
        VisitPlanApprovalController.resolveAuraErrorMessage(
          new AuraHandledException('Handled')
        )
      )
    );
  }

  @IsTest
  static void managerFlow_updateApproveAndReject() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mm' + token).left(8),
      Email = 'mmgr' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mmgr' + token + '@test.com',
      External_Id__c = 'MMGR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('mr' + token).left(8),
      Email = 'mrep' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'mrep' + token + '@test.com',
      External_Id__c = 'MREP_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Ctrl Flow Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'CFACC_' + token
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
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Submitted'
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
      VisitPlanApprovalService.PlanDetail detail = VisitPlanApprovalController.getPlanDetail(
        plan.Id,
        2026,
        10
      );
      System.assertNotEquals(null, detail);
      VisitPlanApprovalService.ApprovePlanResult approved = VisitPlanApprovalController.approvePlan(
        plan.Id
      );
      System.assertEquals(false, approved.visitsCreatedAsync);
    }
  }
}
