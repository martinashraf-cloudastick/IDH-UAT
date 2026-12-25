@IsTest
private class AuVisitsToCommissionSyncServiceTest {

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);
  }

  @IsTest
  static void syncActiveVisitsToCommission_createsAndInactivates() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repv2c' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repv2c' + token + '@test.com',
      External_Id__c = 'REPV2C_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account keepAcc = new Account(
      Name = 'Keep Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'KEEP_' + token
    );
    Account dropAcc = new Account(
      Name = 'Drop Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'DROP_' + token
    );
    insert new List<Account>{ keepAcc, dropAcc };

    Assigned_User__c staleCommission = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = dropAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );
    insert staleCommission;

    Assigned_User_Visits__c visit = new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = keepAcc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar'
    );
    insert visit;

    Test.startTest();
    AuVisitsToCommissionSyncService.SyncResult result =
      AuVisitsToCommissionSyncService.syncActiveVisitsToCommission(
        new Set<Id>{ rep.Id }
      );
    Test.stopTest();

    System.assertEquals(1, result.visitsProcessed);
    System.assertEquals(1, result.commissionInserted);

    Assigned_User__c keepCommission = [
      SELECT Id, Status__c, Account__c
      FROM Assigned_User__c
      WHERE User__c = :rep.Id AND Account__c = :keepAcc.Id
      LIMIT 1
    ];
    System.assertEquals('Active', keepCommission.Status__c);

    Assigned_User__c dropped = [
      SELECT Status__c
      FROM Assigned_User__c
      WHERE Id = :staleCommission.Id
    ];
    System.assertEquals('Inactive', dropped.Status__c);

    Assigned_User_Visits__c linkedVisit = [
      SELECT Source_Assigned_User__c
      FROM Assigned_User_Visits__c
      WHERE Id = :visit.Id
    ];
    System.assertEquals(keepCommission.Id, linkedVisit.Source_Assigned_User__c);
  }

  @IsTest
  static void commissionToVisitsSync_skippedWhenSettingDisabled() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repau' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repau' + token + '@test.com',
      External_Id__c = 'REPAU_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(
      Name = 'AU Only Account ' + token,
      AccountType__c = 'Dr Lead',
      External_Id__c = 'AUONLY_' + token
    );
    insert acc;

    Assigned_User__c commission = new Assigned_User__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active',
      Company__c = 'Al Mokhtabar',
      Type__c = 'Account Manager'
    );
    Test.startTest();
    insert commission;
    Test.stopTest();

    System.assertEquals(
      0,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE Source_Assigned_User__c = :commission.Id],
      'Commission AU trigger should not auto-create visit AU when sync setting is off'
    );

    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ commission });
    System.assertEquals(
      1,
      [SELECT COUNT() FROM Assigned_User_Visits__c WHERE Source_Assigned_User__c = :commission.Id],
      'Explicit backfill/sync may still create visit AU rows'
    );
  }
}
