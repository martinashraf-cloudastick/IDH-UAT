@IsTest
private class VisitAutoPlannedNlBackfillBatchTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(true);
  }

  @IsTest
  static void backfill_createsNewslettersForAutoPlannedVisitsOnly() {
    Speciality__c specialty = new Speciality__c(Name = 'Backfill Spec');
    insert specialty;

    Account acc = new Account(
      Name = 'Backfill Acc',
      Class__c = 'A',
      Speciality__c = specialty.Id,
      Category__c = 'Partnerships',
      AccountType__c = 'Dr Lead',
      External_Id__c = 'BFACC_1'
    );
    insert acc;

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    User rep = new User(
      Alias = 'bfrep',
      Email = 'bfrep@test.com',
      LastName = 'RepBf',
      ProfileId = p.Id,
      Username = 'bfrep@test.com',
      External_Id__c = 'BFREP_1',
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    DateTime planned = DateTime.newInstanceGmt(2026, 12, 10, 9, 0, 0);
    Visit__c autoVisit = new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = planned,
      Duration__c = 30
    );
    insert autoVisit;

    Newsletter__c newsletter = new Newsletter__c(
      Name = 'Backfill Newsletter',
      Category__c = 'Partnerships',
      Class__c = 'A',
      Start_Date__c = Date.newInstance(2026, 12, 1),
      End_Date__c = Date.newInstance(2026, 12, 31),
      Published__c = true,
      Label_for_Certain_IDH_Company__c = 'AlMokhtaber'
    );
    insert newsletter;
    insert new Newsletter_Specialty__c(
      Newsletter__c = newsletter.Id,
      Speciality__c = specialty.Id
    );

    System.assertEquals(
      0,
      [SELECT COUNT() FROM Visit_Newsletter__c WHERE Visit__c = :autoVisit.Id]
    );
    System.assertEquals(
      1,
      VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(null, null)
    );

    Test.startTest();
    VisitAutoPlannedNlBackfillBatch.enqueueBackfill(5, null, null);
    Test.stopTest();

    System.assertEquals(
      1,
      [SELECT COUNT() FROM Visit_Newsletter__c WHERE Visit__c = :autoVisit.Id]
    );
    System.assertEquals(
      0,
      VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(null, null)
    );
  }

  @IsTest
  static void backfill_skipsVisitsThatAlreadyHaveNewsletters() {
    Speciality__c specialty = new Speciality__c(Name = 'Skip Spec');
    insert specialty;
    Account acc = new Account(
      Name = 'Skip Acc',
      Class__c = 'A',
      Speciality__c = specialty.Id,
      Category__c = 'Partnerships',
      AccountType__c = 'Dr Lead',
      External_Id__c = 'SKIPACC_1'
    );
    insert acc;

    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    User rep = new User(
      Alias = 'skprep',
      Email = 'skprep@test.com',
      LastName = 'RepSkip',
      ProfileId = p.Id,
      Username = 'skprep@test.com',
      External_Id__c = 'SKPREP_1',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit__c autoVisit = new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 11, 5, 10, 0, 0)
    );
    insert autoVisit;

    Newsletter__c newsletter = new Newsletter__c(
      Name = 'Existing NL',
      Category__c = 'Partnerships',
      Published__c = true
    );
    insert newsletter;
    insert new Visit_Newsletter__c(
      Visit__c = autoVisit.Id,
      Newsletter__c = newsletter.Id,
      Name = newsletter.Name
    );

    System.assertEquals(
      0,
      VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(null, null)
    );
  }

  @IsTest
  static void countVisitsNeedingNewsletters_respectsDateRange() {
    Speciality__c specialty = new Speciality__c(Name = 'Range Spec');
    insert specialty;
    Account acc = new Account(
      Name = 'Range Acc',
      Speciality__c = specialty.Id,
      Category__c = 'Partnerships',
      AccountType__c = 'Dr Lead',
      External_Id__c = 'RNGACC_1'
    );
    insert acc;
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    User rep = new User(
      Alias = 'rngrep',
      Email = 'rngrep@test.com',
      LastName = 'RepRng',
      ProfileId = p.Id,
      Username = 'rngrep@test.com',
      External_Id__c = 'RNGREP_1',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    insert new Visit__c(
      OwnerId = rep.Id,
      Assigned_To__c = rep.Id,
      Account__c = acc.Id,
      Visit_Type__c = 'Planned (Automatically)',
      Visit_Date__c = DateTime.newInstanceGmt(2026, 12, 3, 8, 0, 0)
    );

    Date decStart = Date.newInstance(2026, 12, 1);
    Date decEnd = Date.newInstance(2026, 12, 31);
    Date novStart = Date.newInstance(2026, 11, 1);
    Date novEnd = Date.newInstance(2026, 11, 30);

    System.assertEquals(
      1,
      VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(decStart, decEnd)
    );
    System.assertEquals(
      0,
      VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(novStart, novEnd)
    );

    Test.startTest();
    VisitAutoPlannedNlBackfillBatch.enqueueBackfill(5, decStart, decEnd);
    Test.stopTest();
  }
}