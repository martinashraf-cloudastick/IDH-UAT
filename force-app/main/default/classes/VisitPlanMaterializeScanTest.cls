@IsTest
private class VisitPlanMaterializeScanTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(true);
  }

  @IsTest
  static void materializeMissingVisits_scopedScanEnqueuesMaterialization() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('sc' + token).left(8),
      Email = 'vpscan' + token + '@test.com',
      LastName = 'RepScan',
      ProfileId = p.Id,
      UserName = 'vpscan' + token + '@test.com',
      External_Id__c = 'VPSCAN_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Scan Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPSCANACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 14, 9, 0, 0)
    );

    VisitMonthlyPlanningService.MaterializeApprovedPlansReport dryRun =
      VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(true, 2026, 10);
    System.assertEquals(1, dryRun.approvedPlansWithMissingVisits);

    Test.startTest();
    VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(false, 2026, 10);
    Test.stopTest();

    System.assert(
      [
          SELECT COUNT()
          FROM Visit__c
          WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
        ] > 0
    );
  }

  @IsTest
  static void loadMaterializedKeys_scopedToRepsOnPlanItems() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('lk' + token).left(8),
      Email = 'vplkey' + token + '@test.com',
      LastName = 'RepKeys',
      ProfileId = p.Id,
      UserName = 'vplkey' + token + '@test.com',
      External_Id__c = 'VPLKEY_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Key Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPLKEYACC_' + token
    );
    insert acc;
    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 7, 7, 9, 0, 0)
    );
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 7,
      Status__c = 'Approved'
    );
    insert plan;
    Visit_Plan_Item__c item = new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 7, 7, 9, 0, 0)
    );
    insert item;
    item = [
      SELECT
        Account__c,
        Planned_Date__c,
        Visit_Plan__c,
        Visit_Plan__r.User__c,
        Visit_Plan__r.OwnerId,
        Visit_Plan__r.Plan_Year__c,
        Visit_Plan__r.Plan_Month__c
      FROM Visit_Plan_Item__c
      WHERE Id = :item.Id
    ];
    Set<Id> reps = VisitPlanMaterializeScan.collectRepUserIdsFromPlanItems(
      new List<Visit_Plan_Item__c>{ item }
    );
    Map<Id, Set<String>> keysByRep =
      VisitPlanMaterializeScan.loadMaterializedKeysByRepForCalendarMonth(2026, 7, reps);
    System.assert(reps.contains(rep.Id));
    System.assert(keysByRep.containsKey(rep.Id));
    System.assert(!keysByRep.get(rep.Id).isEmpty());
    System.assertEquals(
      0,
      VisitPlanMaterializeScan.loadApprovedPlansWithUnmaterializedLines(2026, 7).size()
    );
  }

  @IsTest
  static void materializeMissingVisits_lightweightPathEnqueuesByPlanHeaderOnly() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('lw' + token).left(8),
      Email = 'vplw' + token + '@test.com',
      LastName = 'RepLight',
      ProfileId = p.Id,
      UserName = 'vplw' + token + '@test.com',
      External_Id__c = 'VPLW_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Lw Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPLWACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 6,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 6, 6, 9, 0, 0)
    );

    VisitPlanMaterializeScan.planItemCountOverride = 9000;
    VisitMonthlyPlanningService.MaterializeApprovedPlansReport dryRun =
      VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(true, 2026, 6);
    VisitPlanMaterializeScan.planItemCountOverride = null;
    System.assertEquals(1, dryRun.approvedPlansWithMissingVisits);

    VisitPlanMaterializeScan.planItemCountOverride = 9000;
    Test.startTest();
    VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(false, 2026, 6);
    Test.stopTest();
    VisitPlanMaterializeScan.planItemCountOverride = null;

    System.assert(
      [
          SELECT COUNT()
          FROM Visit__c
          WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
        ] > 0
    );
  }

  @IsTest
  static void materializeMissingVisits_skipsInactiveRepPlans() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('in' + token).left(8),
      Email = 'vpinactive' + token + '@test.com',
      LastName = 'RepInactive',
      ProfileId = p.Id,
      UserName = 'vpinactive' + token + '@test.com',
      External_Id__c = 'VPINACT_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    rep.IsActive = false;
    update rep;

    Account acc = new Account(
      Name = 'Inact Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPINACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 5,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 5, 5, 9, 0, 0)
    );

    VisitMonthlyPlanningService.MaterializeApprovedPlansReport report =
      VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(true, 2026, 5);
    System.assertEquals(0, report.approvedPlansWithMissingVisits);
    System.assertEquals(false, VisitPlanMaterializeScan.repUserIsActiveForMaterialization(rep.Id));
  }

  @IsTest
  static void bulkMaterialize_skipsInactivePlanAndContinues() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User inactiveRep = new User(
      Alias = ('bi' + token).left(8),
      Email = 'vpbulkin' + token + '@test.com',
      LastName = 'RepBulkIn',
      ProfileId = p.Id,
      UserName = 'vpbulkin' + token + '@test.com',
      External_Id__c = 'VPBULKIN_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    User activeRep = new User(
      Alias = ('ba' + token).left(8),
      Email = 'vpbulka' + token + '@test.com',
      LastName = 'RepBulkAct',
      ProfileId = p.Id,
      UserName = 'vpbulka' + token + '@test.com',
      External_Id__c = 'VPBULKA_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert new List<User>{ inactiveRep, activeRep };
    inactiveRep.IsActive = false;
    update inactiveRep;

    Account inactAcc = new Account(
      Name = 'Bulk Inact ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPBIACC_' + token
    );
    Account actAcc = new Account(
      Name = 'Bulk Act ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPBAACC_' + token
    );
    insert new List<Account>{ inactAcc, actAcc };

    Visit_Plan__c inactPlan = new Visit_Plan__c(
      User__c = inactiveRep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 3,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    Visit_Plan__c actPlan = new Visit_Plan__c(
      User__c = activeRep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 3,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert new List<Visit_Plan__c>{ inactPlan, actPlan };
    insert new List<Visit_Plan_Item__c>{
      new Visit_Plan_Item__c(
        Visit_Plan__c = inactPlan.Id,
        Account__c = inactAcc.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 3, 3, 9, 0, 0)
      ),
      new Visit_Plan_Item__c(
        Visit_Plan__c = actPlan.Id,
        Account__c = actAcc.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 3, 6, 9, 0, 0)
      )
    };

    Test.startTest();
    new VisitPlanBulkMaterializeQueueable(new List<Id>{ inactPlan.Id, actPlan.Id })
      .execute(null);
    Test.stopTest();

    System.assertEquals(
      0,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :inactiveRep.Id]
    );
    System.assert(
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :activeRep.Id] > 0
    );
  }

  @IsTest
  static void enqueueMissingVisits_createsVisitForActiveRep() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('en' + token).left(8),
      Email = 'vpenq' + token + '@test.com',
      LastName = 'RepEnqAct',
      ProfileId = p.Id,
      UserName = 'vpenq' + token + '@test.com',
      External_Id__c = 'VPENQ_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Enq Act Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VPENQACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 2,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 2, 2, 9, 0, 0)
    );

    Test.startTest();
    VisitPlanApprovalService.enqueueMissingVisitsForPlan(plan.Id);
    Test.stopTest();

    System.assert(
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id] > 0
    );
  }
}