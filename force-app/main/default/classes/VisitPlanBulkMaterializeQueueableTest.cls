@IsTest
private class VisitPlanBulkMaterializeQueueableTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
  }

  @IsTest
  static void materializeMissingVisitsForApprovedPlans_dryRunCountsPlan() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('bm' + token).left(8),
      Email = 'bmat' + token + '@test.com',
      LastName = 'RepBulkMat',
      ProfileId = p.Id,
      UserName = 'bmat' + token + '@test.com',
      External_Id__c = 'BMAT_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Bulk Mat Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'BMATACC_' + token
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

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 12, 3, 9, 0, 0)
    );

    VisitMonthlyPlanningService.MaterializeApprovedPlansReport dryRun =
      VisitMonthlyPlanningService.materializeMissingVisitsForApprovedPlans(true, 2026, 12);
    System.assertEquals(1, dryRun.approvedPlansWithMissingVisits);
    System.assertEquals(false, dryRun.materializationScheduled);
  }

  @IsTest
  static void materializeMissingVisitsForApprovedPlans_schedulesVisitCreation() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('bs' + token).left(8),
      Email = 'bmat2' + token + '@test.com',
      LastName = 'RepBulkSched',
      ProfileId = p.Id,
      UserName = 'bmat2' + token + '@test.com',
      External_Id__c = 'BMAT2_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Bulk Sched Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'BMAT2ACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 6, 9, 0, 0)
    );

    Test.startTest();
    VisitMonthlyPlanningService.MaterializeApprovedPlansReport applied =
      VisitMonthlyPlanningService.materializeMissingVisitsForApprovedPlans(false, 2026, 11);
    Test.stopTest();

    System.assertEquals(1, applied.approvedPlansWithMissingVisits);
    System.assertEquals(true, applied.materializationScheduled);
    System.assert(
      [
          SELECT COUNT()
          FROM Visit__c
          WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
        ] > 0
    );
  }

  @IsTest
  static void bulkMaterializeQueueable_chainsWhenManyPlans() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('bc' + token).left(8),
      Email = 'bchain' + token + '@test.com',
      LastName = 'RepBulkChain',
      ProfileId = p.Id,
      UserName = 'bchain' + token + '@test.com',
      External_Id__c = 'BCHN_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 2; i++) {
      accounts.add(
        new Account(
          Name = 'Chain Acc ' + i + ' ' + token,
          AccountType__c = 'Dr Lead',
          External_Id__c = 'BCHACC_' + i + '_' + token
        )
      );
    }
    insert accounts;

    List<Id> planIds = new List<Id>();
    for (Integer i = 0; i < 2; i++) {
      Visit_Plan__c plan = new Visit_Plan__c(
        User__c = rep.Id,
        Plan_Year__c = 2026,
        Plan_Month__c = 10,
        Status__c = 'Approved',
        Approved_Date__c = System.now()
      );
      insert plan;
      planIds.add(plan.Id);
      insert new Visit_Plan_Item__c(
        Visit_Plan__c = plan.Id,
        Account__c = accounts[i].Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 10, 7 + i, 9, 0, 0)
      );
    }

    Test.startTest();
    System.enqueueJob(new VisitPlanBulkMaterializeQueueable(planIds));
    Test.stopTest();

    System.assertEquals(
      2,
      [
        SELECT COUNT()
        FROM Visit__c
        WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
      ]
    );
  }
}