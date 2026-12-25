@IsTest
private class VisitPlanMagoSnapshotServiceTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(false);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitMonthlyPlanningService.setPlanningWindowDaysForTest(23, 7);
  }

  @IsTest
  static void ensureMagoOnRows_recomputesMissingMago() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmst' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmst' + token + '@test.com',
      External_Id__c = 'REPMST_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Mago Snapshot Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MST_' + token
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
      Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 14, 9, 0, 0)
    );

    VisitMonthlyPlanningService.AccountPlanningRow row =
      new VisitMonthlyPlanningService.AccountPlanningRow();
    row.assignedUserVisitsId = auv.Id;
    row.accountId = acc.Id;
    row.plannedDate = '2026-10-14 09:00:00';
    row.externalIdCleanRegion = acc.External_Id__c;
    row.accountType = acc.AccountType__c;

    VisitPlanMagoSnapshotService.ensureMagoOnRows(
      plan.Id,
      rep.Id,
      2026,
      10,
      new List<VisitMonthlyPlanningService.AccountPlanningRow>{ row }
    );
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, rep.Id, 2026, 10);

    System.assertNotEquals(null, row.assignedUserVisitsId);
  }

  @IsTest
  static void snapshotOnSubmit_recomputesScheduledItemsMissingMago() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmiss' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmiss' + token + '@test.com',
      External_Id__c = 'REPMISS_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Mago Missing Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MISS_' + token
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
      Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 14, 9, 0, 0)
    );

    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(false);
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, rep.Id, 2026, 10);

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit_Plan_Item__c WHERE Visit_Plan__c = :plan.Id]
    );
  }

  @IsTest
  static void snapshotOnSubmit_skipsWhenMagoAlreadyStoredOnItems() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repmst2' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repmst2' + token + '@test.com',
      External_Id__c = 'REPMST2_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Mago Stored Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MST2_' + token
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
      Sort_Growth__c = 0.42
    );

    VisitPlanMagoSnapshotService.setSkipSnapshotForTest(false);
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, rep.Id, 2026, 10);

    Visit_Plan_Item__c item = [
      SELECT Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :plan.Id
      LIMIT 1
    ];
    System.assertEquals(0.42, item.Sort_Growth__c);
  }
}
