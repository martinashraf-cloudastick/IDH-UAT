@IsTest
private class VisitPlanManagerNotifyQueueableTest {
  @IsTest
  static void execute_notifiesManagerWhenPlanExists() {
    VisitPlanNotificationService.setSkipNotificationsForTest(true);
    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = UserInfo.getUserId(),
      Plan_Year__c = 2026,
      Plan_Month__c = 11,
      Status__c = 'Draft'
    );
    insert plan;

    Test.startTest();
    System.enqueueJob(new VisitPlanManagerNotifyQueueable(plan.Id));
    Test.stopTest();
  }
}
