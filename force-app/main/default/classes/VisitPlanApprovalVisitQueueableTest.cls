@IsTest
private class VisitPlanApprovalVisitQueueableTest {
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
  static void execute_createsVisitsForApprovedPlan() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrq' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrq' + token + '@test.com',
      External_Id__c = 'MGRQ_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repq' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repq' + token + '@test.com',
      External_Id__c = 'REPQ_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Queue Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'QACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert plan;

    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 12, 9, 0, 0)
    );

    Trigger_Enabler__c visitTrigger = [
      SELECT Id, Is_After_Insert__c, Is_Before_Insert__c
      FROM Trigger_Enabler__c
      WHERE Name = 'Visit__c'
      LIMIT 1
    ];
    visitTrigger.Is_After_Insert__c = true;
    visitTrigger.Is_Before_Insert__c = true;
    update visitTrigger;

    Test.startTest();
    System.enqueueJob(new VisitPlanApprovalVisitQueueable(plan.Id, rep.Id));
    Test.stopTest();

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :acc.Id]
    );
  }

  @IsTest
  static void approvePlan_enqueuesVisitCreationWhenManyScheduledItems() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('m2' + token).left(8),
      Email = 'mgr2q' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgr2q' + token + '@test.com',
      External_Id__c = 'MGR2Q_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('r2' + token).left(8),
      Email = 'rep2q' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'rep2q' + token + '@test.com',
      External_Id__c = 'REP2Q_' + token,
      Company__c = 'Al Mokhtabar',
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Bulk Queue Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'Q2ACC_' + token
    );
    insert acc;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Submitted'
    );
    insert plan;

    // >40 pending lines trigger async materialization; keep dates inside the plan month (November has 30 days).
    List<Visit_Plan_Item__c> planItems = new List<Visit_Plan_Item__c>();
    for (Integer i = 1; i <= 41; i++) {
      Integer day = Math.mod(i - 1, 30) + 1;
      planItems.add(
        new Visit_Plan_Item__c(
          Visit_Plan__c = plan.Id,
          Account__c = acc.Id,
          Planned_Date__c = DateTime.newInstanceGmt(2026, 11, day, 9, 0, 0)
        )
      );
    }
    insert planItems;

    VisitPlanApprovalService.ApprovePlanResult result;
    Test.startTest();
    System.runAs(manager) {
      result = VisitPlanApprovalController.approvePlan(plan.Id);
    }
    Test.stopTest();
    System.assertEquals(true, result.visitsCreatedAsync);
    System.assertEquals(
      'Approved',
      [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id].Status__c
    );
  }

  @IsTest
  static void appendPlannedVisits_deduplicatesSameAccountSameDay() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rd' + token).left(8),
      Email = 'repded' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repded' + token + '@test.com',
      External_Id__c = 'REPDED_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'Dedupe Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'DED_' + token
    );
    insert acc;

    Trigger_Enabler__c visitTrigger = [
      SELECT Id, Is_After_Insert__c, Is_Before_Insert__c
      FROM Trigger_Enabler__c
      WHERE Name = 'Visit__c'
      LIMIT 1
    ];
    visitTrigger.Is_After_Insert__c = true;
    visitTrigger.Is_Before_Insert__c = true;
    update visitTrigger;

    List<Visit_Plan_Item__c> items = new List<Visit_Plan_Item__c>{
      new Visit_Plan_Item__c(
        Account__c = acc.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 23, 9, 0, 0)
      ),
      new Visit_Plan_Item__c(
        Account__c = acc.Id,
        Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 23, 14, 0, 0)
      )
    };

    Test.startTest();
    VisitPlanApprovalService.appendPlannedVisitsFromPlanItems(rep.Id, items);
    Test.stopTest();

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :acc.Id]
    );
  }

  @IsTest
  static void execute_chainsChunksUntilAllVisitsCreated() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('ch' + token).left(8),
      Email = 'chq' + token + '@test.com',
      LastName = 'RepChunk',
      ProfileId = p.Id,
      UserName = 'chq' + token + '@test.com',
      External_Id__c = 'CHQ_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    List<Account> accounts = new List<Account>();
    for (Integer i = 0; i < 3; i++) {
      accounts.add(
        new Account(
          Name = 'Chunk ' + i + ' ' + token,
          AccountType__c = 'Dr Lead',
          External_Id__c = 'CHACC_' + i + '_' + token
        )
      );
    }
    insert accounts;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert plan;

    List<Visit_Plan_Item__c> items = new List<Visit_Plan_Item__c>();
    for (Integer i = 0; i < accounts.size(); i++) {
      items.add(
        new Visit_Plan_Item__c(
          Visit_Plan__c = plan.Id,
          Account__c = accounts[i].Id,
          Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 10 + i, 9, 0, 0)
        )
      );
    }
    insert items;

    VisitPlanApprovalVisitQueueable.chunkSizeOverride = 1;
    Test.startTest();
    System.enqueueJob(new VisitPlanApprovalVisitQueueable(plan.Id, rep.Id, false));
    Test.stopTest();
    VisitPlanApprovalVisitQueueable.chunkSizeOverride = null;

    System.assertEquals(
      3,
      [
        SELECT COUNT()
        FROM Visit__c
        WHERE Assigned_To__c = :rep.Id AND Visit_Type__c = 'Planned (Automatically)'
      ]
    );
  }

  @IsTest
  static void appendWithPlan_createsAutoPlannedDespiteOtherVisitTypeSameDay() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('ma' + token).left(8),
      Email = 'manv' + token + '@test.com',
      LastName = 'RepMan',
      ProfileId = p.Id,
      UserName = 'manv' + token + '@test.com',
      External_Id__c = 'MANV_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Manual Block ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MBLK_' + token
    );
    insert acc;
    DateTime planned = DateTime.newInstanceGmt(2026, 11, 18, 9, 0, 0);
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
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
      Visit_Type__c = 'Unplanned',
      Visit_Date__c = planned,
      Duration__c = 30
    );

    Test.startTest();
    Integer created = VisitPlanApprovalService.appendPlannedVisitsFromPlanItems(
      rep.Id,
      plan,
      new List<Visit_Plan_Item__c>{
        new Visit_Plan_Item__c(
          Visit_Plan__c = plan.Id,
          Account__c = acc.Id,
          Planned_Date__c = planned
        )
      }
    );
    Test.stopTest();

    System.assertEquals(1, created);
    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM Visit__c
        WHERE
          Assigned_To__c = :rep.Id
          AND Account__c = :acc.Id
          AND Visit_Type__c = 'Planned (Automatically)'
      ]
    );
  }

  @IsTest
  static void filterPlanItemsNeedingVisitsForPlanMonth_excludesMaterializedKeys() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('fm' + token).left(8),
      Email = 'fltm' + token + '@test.com',
      LastName = 'RepFlt',
      ProfileId = p.Id,
      UserName = 'fltm' + token + '@test.com',
      External_Id__c = 'FLTM_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Filter Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'FLTACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert plan;
    Visit_Plan_Item__c item = new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 14, 9, 0, 0)
    );
    insert item;
    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = item.Planned_Date__c,
      Duration__c = 30
    );

    List<Visit_Plan_Item__c> needing = VisitPlanApprovalService.filterPlanItemsNeedingVisitsForPlan(
      rep.Id,
      plan,
      new List<Visit_Plan_Item__c>{ item }
    );
    System.assertEquals(0, needing.size());
  }

  @IsTest
  static void execute_noopsWhenPlanLinesAlreadyMaterialized() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('nm' + token).left(8),
      Email = 'noop' + token + '@test.com',
      LastName = 'RepNoop',
      ProfileId = p.Id,
      UserName = 'noop' + token + '@test.com',
      External_Id__c = 'NOOP_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Noop Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'NOOPACC_' + token
    );
    insert acc;
    DateTime planned = DateTime.newInstanceGmt(2026, 11, 22, 9, 0, 0);
    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = new Visit_Plan__c(
        User__c = rep.Id,
        Plan_Year__c = 2026,
        Plan_Month__c = 11,
        Status__c = 'Draft',
        Approved_Date__c = System.now().addHours(-2)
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

    Test.startTest();
    System.enqueueJob(new VisitPlanApprovalVisitQueueable(plan.Id, rep.Id, false));
    Test.stopTest();

    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM Visit__c
        WHERE Assigned_To__c = :rep.Id AND Account__c = :acc.Id
      ]
    );
    plan = [SELECT Status__c FROM Visit_Plan__c WHERE Id = :plan.Id];
    System.assertEquals('Approved', plan.Status__c);
  }

  @IsTest
  static void reconcileApprovedHeader_restoresApprovedWhenNoLinesNeedVisits() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('rca' + token).left(8),
      Email = 'rca' + token + '@test.com',
      LastName = 'RepRca',
      ProfileId = p.Id,
      UserName = 'rca' + token + '@test.com',
      External_Id__c = 'RCA_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Rca Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'RCAACC_' + token
    );
    insert acc;
    DateTime planned = DateTime.newInstanceGmt(2026, 11, 20, 9, 0, 0);
    Visit_Plan__c plan;
    System.runAs(rep) {
      plan = new Visit_Plan__c(
        User__c = rep.Id,
        Plan_Year__c = 2026,
        Plan_Month__c = 11,
        Status__c = 'Draft',
        Approved_Date__c = System.now().addHours(-1)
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
  static void execute_withPendingOrchestratorPlan_finishesAndChainsBulk() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('or' + token).left(8),
      Email = 'orch' + token + '@test.com',
      LastName = 'RepOrch',
      ProfileId = p.Id,
      UserName = 'orch' + token + '@test.com',
      External_Id__c = 'ORCH_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Orch Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ORCHACC_' + token
    );
    insert acc;
    Visit_Plan__c planA = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    Visit_Plan__c planB = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert new List<Visit_Plan__c>{ planA, planB };
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = planA.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 18, 9, 0, 0)
    );

    Test.startTest();
    System.enqueueJob(
      new VisitPlanApprovalVisitQueueable(
        planA.Id,
        rep.Id,
        false,
        new List<Id>{ planB.Id }
      )
    );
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
  static void enqueueMissingVisitsForPlan_enqueuesJob() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('en' + token).left(8),
      Email = 'enq' + token + '@test.com',
      LastName = 'RepEnq',
      ProfileId = p.Id,
      UserName = 'enq' + token + '@test.com',
      External_Id__c = 'ENQ_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(
      Name = 'Enq Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ENQACC_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Approved'
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 8, 9, 0, 0)
    );

    Test.startTest();
    VisitPlanApprovalService.enqueueMissingVisitsForPlan(plan.Id);
    Test.stopTest();

    System.assert(
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id AND Account__c = :acc.Id] > 0
    );
  }

  @IsTest
  static void appendPlannedVisitsFromPlanItems_matchesNewslettersAfterInsert() {
    VisitPlanApprovalService.setSkipNewsletterMatchingInTest(false);
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('nl' + token).left(8),
      Email = 'repnl' + token + '@test.com',
      LastName = 'RepNl',
      ProfileId = p.Id,
      UserName = 'repnl' + token + '@test.com',
      External_Id__c = 'REPNL_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Speciality__c specialty = new Speciality__c(Name = 'NL Spec ' + token);
    insert specialty;
    Account acc = new Account(
      Name = 'NL Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'NLACC_' + token,
      Class__c = 'A',
      Speciality__c = specialty.Id,
      Category__c = 'Partnerships'
    );
    insert acc;

    Newsletter__c nl = new Newsletter__c(
      Name = 'Plan NL ' + token,
      Category__c = 'Partnerships',
      Class__c = 'A',
      Start_Date__c = Date.newInstance(2026, 11, 1),
      End_Date__c = Date.newInstance(2026, 11, 30),
      Published__c = true,
      Label_for_Certain_IDH_Company__c = 'AlMokhtaber'
    );
    insert nl;
    insert new Newsletter_Specialty__c(
      Newsletter__c = nl.Id,
      Speciality__c = specialty.Id
    );

    Trigger_Enabler__c visitTrigger = [
      SELECT Id, Is_After_Insert__c, Is_Before_Insert__c
      FROM Trigger_Enabler__c
      WHERE Name = 'Visit__c'
      LIMIT 1
    ];
    visitTrigger.Is_After_Insert__c = true;
    visitTrigger.Is_Before_Insert__c = true;
    update visitTrigger;

    Test.startTest();
    VisitPlanApprovalService.appendPlannedVisitsFromPlanItems(
      rep.Id,
      new List<Visit_Plan_Item__c>{
        new Visit_Plan_Item__c(
          Account__c = acc.Id,
          Planned_Date__c = DateTime.newInstanceGmt(2026, 11, 15, 9, 0, 0)
        )
      }
    );
    Test.stopTest();

    Visit__c visit = [
      SELECT Id
      FROM Visit__c
      WHERE Assigned_To__c = :rep.Id AND Account__c = :acc.Id
      LIMIT 1
    ];
    System.assert(
      [SELECT COUNT() FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id AND Newsletter__c = :nl.Id] >
      0
    );
  }

  @IsTest
  static void execute_exitsWhenRepUserInactive() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('ia' + token).left(8),
      Email = 'repinact' + token + '@test.com',
      LastName = 'RepInactQ',
      ProfileId = p.Id,
      UserName = 'repinact' + token + '@test.com',
      External_Id__c = 'REPINACT_' + token,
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
      Name = 'Inact Q Acc ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'INACTQ_' + token
    );
    insert acc;
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 12,
      Status__c = 'Approved'
    );
    insert plan;
    insert new Visit_Plan_Item__c(
      Visit_Plan__c = plan.Id,
      Account__c = acc.Id,
      Planned_Date__c = DateTime.newInstanceGmt(2026, 12, 6, 9, 0, 0)
    );

    Test.startTest();
    new VisitPlanApprovalVisitQueueable(plan.Id, rep.Id, false).execute(null);
    Test.stopTest();

    System.assertEquals(
      0,
      [SELECT COUNT() FROM Visit__c WHERE Assigned_To__c = :rep.Id]
    );
  }
}
