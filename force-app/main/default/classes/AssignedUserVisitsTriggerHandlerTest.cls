@IsTest
private class AssignedUserVisitsTriggerHandlerTest {

  @TestSetup
  static void setup() {
    Testdatafactory.createCustomSettings(true);
  }

  @IsTest
  static void syncService_coversCommissionToVisitsHelpers() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avs' + token).left(8),
      Email = 'avs' + token + '@test.com',
      LastName = 'RepSync',
      ProfileId = p.Id,
      UserName = 'avs' + token + '@test.com',
      External_Id__c = 'AVS_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;
    Account acc = new Account(Name = 'Sync Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;
    Assigned_User__c au = new Assigned_User__c(
      Account__c = acc.Id,
      User__c = rep.Id,
      Type__c = 'Territory Manager',
      Status__c = 'Active'
    );
    insert au;

    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(true);
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
    AssignedUserVisitsSyncService.isAutoSyncFromCommissionEnabled();
    AssignedUserVisitsSyncService.enterBulkSync();
    System.assertEquals(true, AssignedUserVisitsSyncService.isBulkSyncActive());
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
    AssignedUserVisitsSyncService.exitBulkSync();
    System.assertEquals(false, AssignedUserVisitsSyncService.isBulkSyncActive());
    AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ au });
  }

  @IsTest
  static void afterInsert_grantsAccountShareForVisitAssignment() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avr' + token).left(8),
      Email = 'avr' + token + '@test.com',
      LastName = 'RepVisit',
      ProfileId = p.Id,
      UserName = 'avr' + token + '@test.com',
      External_Id__c = 'AVR_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(Name = 'Trigger Share Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;

    Test.startTest();
    insert new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active'
    );
    Test.stopTest();

    List<AccountShare> shares = [
      SELECT Id
      FROM AccountShare
      WHERE
        AccountId = :acc.Id
        AND UserOrGroupId = :rep.Id
        AND RowCause = :Schema.AccountShare.RowCause.Manual
    ];
    System.assertEquals(1, shares.size());
  }

  @IsTest
  static void afterUpdate_reactivateAssignment_grantsAccountShare() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avu' + token).left(8),
      Email = 'avu' + token + '@test.com',
      LastName = 'RepUpd',
      ProfileId = p.Id,
      UserName = 'avu' + token + '@test.com',
      External_Id__c = 'AVU_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(Name = 'Reactivate Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;

    Assigned_User_Visits__c auv = new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Inactive'
    );
    AssignedUserVisitsSyncService.enterBulkSync();
    insert auv;
    AssignedUserVisitsSyncService.exitBulkSync();

    Test.startTest();
    auv.Status__c = 'Active';
    update auv;
    Test.stopTest();

    List<AccountShare> shares = [
      SELECT Id
      FROM AccountShare
      WHERE
        AccountId = :acc.Id
        AND UserOrGroupId = :rep.Id
        AND RowCause = :Schema.AccountShare.RowCause.Manual
    ];
    System.assertEquals(1, shares.size());
  }

  @IsTest
  static void bulkSyncInsert_skipsImmediateAccountShare() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avb' + token).left(8),
      Email = 'avb' + token + '@test.com',
      LastName = 'RepBulk',
      ProfileId = p.Id,
      UserName = 'avb' + token + '@test.com',
      External_Id__c = 'AVB_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(Name = 'Bulk Skip Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;

    AssignedUserVisitsSyncService.enterBulkSync();
    try {
      Test.startTest();
      insert new Assigned_User_Visits__c(
        User__c = rep.Id,
        Account__c = acc.Id,
        Status__c = 'Active'
      );
      Test.stopTest();
    } finally {
      AssignedUserVisitsSyncService.exitBulkSync();
    }

    List<AccountShare> shares = [
      SELECT Id
      FROM AccountShare
      WHERE
        AccountId = :acc.Id
        AND UserOrGroupId = :rep.Id
        AND RowCause = :Schema.AccountShare.RowCause.Manual
    ];
    System.assertEquals(0, shares.size());
  }

  @IsTest
  static void afterUpdate_deactivate_revokesAccountShare() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avd' + token).left(8),
      Email = 'avd' + token + '@test.com',
      LastName = 'RepDeact',
      ProfileId = p.Id,
      UserName = 'avd' + token + '@test.com',
      External_Id__c = 'AVD_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(Name = 'Deactivate AUV Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;

    Assigned_User_Visits__c auv = new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active'
    );
    insert auv;
    System.assertEquals(
      1,
      [
        SELECT COUNT()
        FROM AccountShare
        WHERE
          AccountId = :acc.Id
          AND UserOrGroupId = :rep.Id
          AND RowCause = :Schema.AccountShare.RowCause.Manual
      ]
    );

    Test.startTest();
    auv.Status__c = 'Inactive';
    update auv;
    Test.stopTest();

    System.assertEquals(
      0,
      [
        SELECT COUNT()
        FROM AccountShare
        WHERE
          AccountId = :acc.Id
          AND UserOrGroupId = :rep.Id
          AND RowCause = :Schema.AccountShare.RowCause.Manual
      ],
      'Deactivating AU-Visits should revoke Account access immediately.'
    );
  }

  @IsTest
  static void afterDelete_revokesAccountShare() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('avx' + token).left(8),
      Email = 'avx' + token + '@test.com',
      LastName = 'RepDel',
      ProfileId = p.Id,
      UserName = 'avx' + token + '@test.com',
      External_Id__c = 'AVX_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Account acc = new Account(Name = 'Delete AUV Acc ' + token, AccountType__c = 'Dr Lead');
    insert acc;
    Assigned_User_Visits__c auv = new Assigned_User_Visits__c(
      User__c = rep.Id,
      Account__c = acc.Id,
      Status__c = 'Active'
    );
    insert auv;

    Test.startTest();
    delete auv;
    Test.stopTest();

    System.assertEquals(
      0,
      [
        SELECT COUNT()
        FROM AccountShare
        WHERE
          AccountId = :acc.Id
          AND UserOrGroupId = :rep.Id
          AND RowCause = :Schema.AccountShare.RowCause.Manual
      ],
      'Deleting AU-Visits should revoke Account access immediately.'
    );
  }
}