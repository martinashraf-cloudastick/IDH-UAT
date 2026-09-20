@IsTest
private class VisitPlanNotificationServiceTest {

  @IsTest
  static void notifyManagerOnSubmit_noThrowWhenNoManager() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repnot' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repnot' + token + '@test.com',
      External_Id__c = 'REPNOT_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Submitted'
    );
    insert plan;

    Test.startTest();
    VisitPlanNotificationService.notifyManagerOnSubmit(plan.Id);
    Test.stopTest();
  }

  @IsTest
  static void notifyRepOnRejection_runsWithRepEmail() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrrej' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrrej' + token + '@test.com',
      External_Id__c = 'MGRREJ_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'reprej' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'reprej' + token + '@test.com',
      External_Id__c = 'REPREJ_' + token,
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Rejected',
      Rejection_Reason__c = 'Please reschedule visits'
    );
    insert plan;

    Test.startTest();
    VisitPlanNotificationService.notifyRepOnRejection(plan.Id, 'Please reschedule visits');
    Test.stopTest();
  }

  @IsTest
  static void notifyRepOnApproval_runsWithRepEmail() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User manager = new User(
      Alias = ('mgr' + token).left(8),
      Email = 'mgrnot' + token + '@test.com',
      LastName = 'Manager',
      ProfileId = p.Id,
      UserName = 'mgrnot' + token + '@test.com',
      External_Id__c = 'MGRNOT_' + token,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert manager;

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repappr' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repappr' + token + '@test.com',
      External_Id__c = 'REPAPPR_' + token,
      ManagerId = manager.Id,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = rep.Id,
      Manager__c = manager.Id,
      Plan_Year__c = 2026,
      Plan_Month__c = 10,
      Status__c = 'Approved',
      Approved_By__c = manager.Id
    );
    insert plan;

    Test.startTest();
    VisitPlanNotificationService.notifyRepOnApproval(plan.Id);
    VisitPlanNotificationService.notifyManagerOnSubmit(plan.Id);
    Test.stopTest();
  }
}
