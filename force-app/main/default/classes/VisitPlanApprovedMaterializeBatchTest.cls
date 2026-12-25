@IsTest
private class VisitPlanApprovedMaterializeBatchTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
  }

  @IsTest
  static void batch_enqueuesMaterializationForApprovedPlanMonth() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('bat' + token).left(8),
      Email = 'vbmat' + token + '@test.com',
      LastName = 'RepBatchMat',
      ProfileId = p.Id,
      UserName = 'vbmat' + token + '@test.com',
      External_Id__c = 'VBMAT_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Batch Mat Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VBMATACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 8,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 8, 9, 9, 0, 0)
    );

    VisitMonthlyPlanningService.PlanMonthRef ref = new VisitMonthlyPlanningService.PlanMonthRef();
    ref.year = 2026;
    ref.month = 8;
    VisitPlanApprovedMaterializeBatch.planMonthsOverride = new List<VisitMonthlyPlanningService.PlanMonthRef>{
      ref
    };

    Test.startTest();
    VisitPlanApprovedMaterializeBatch batch = new VisitPlanApprovedMaterializeBatch();
    batch.execute(null, new List<VisitMonthlyPlanningService.PlanMonthRef>{ ref });
    Test.stopTest();
    VisitPlanApprovedMaterializeBatch.planMonthsOverride = null;

    System.assert(
      [
          SELECT COUNT()
          FROM Visit__c
          WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
        ] > 0
    );
  }

  @IsTest
  static void schedulable_startsBatchWhenIdle() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('sc' + token).left(8),
      Email = 'vbsch' + token + '@test.com',
      LastName = 'RepSched',
      ProfileId = p.Id,
      UserName = 'vbsch' + token + '@test.com',
      External_Id__c = 'VBSCH_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Sched Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'VBSCHACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 9,
      Status__c = 'Approved',
      Approved_Date__c = System.now()
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 9, 4, 9, 0, 0)
    );
    VisitMonthlyPlanningService.PlanMonthRef ref = new VisitMonthlyPlanningService.PlanMonthRef();
    ref.year = 2026;
    ref.month = 9;
    VisitPlanApprovedMaterializeBatch.planMonthsOverride = new List<VisitMonthlyPlanningService.PlanMonthRef>{
      ref
    };

    Test.startTest();
    new VisitPlanApprovedMaterializeSchedulable().execute(null);
    Test.stopTest();
    VisitPlanApprovedMaterializeBatch.planMonthsOverride = null;

    System.assert(
      [
          SELECT COUNT()
          FROM Visit__c
          WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
        ] > 0
    );
  }

  @IsTest
  static void batch_start_buildsDefaultMonthRange() {
    VisitPlanApprovedMaterializeBatch batch = new VisitPlanApprovedMaterializeBatch();
    Integer count = 0;
    for (VisitMonthlyPlanningService.PlanMonthRef ref : batch.start(null)) {
      count++;
    }
    System.assertEquals(36, count);
  }
}