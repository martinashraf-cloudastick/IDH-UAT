/**
 * Sends visit plan approval workflow emails to managers and reps.
 */
public without sharing class VisitPlanNotificationService {

  @TestVisible
  private static Boolean skipNotificationsForTest;

  public static void setSkipNotificationsForTest(Boolean value) {
    skipNotificationsForTest = value != null && value;
  }

  private static final String NOTIF_TYPE_DEV_NAME = 'Visit_Plan_Update';
  private static final String FALLBACK_NOTIF_TYPE_DEV_NAME = 'Notification';
  private static Id cachedNotificationTypeId;

  public static void notifyManagerOnSubmit(Id planId) {
    if (planId == null) {
      return;
    }
    if (Test.isRunningTest() && skipNotificationsForTest == true) {
      return;
    }
    try {
      Visit_Plan__c plan = loadPlan(planId);
      if (plan == null || plan.Manager__c == null) {
        return;
      }

      if (plan.Manager__r == null || String.isBlank(plan.Manager__r.Email)) {
        return;
      }

      String repName = plan.User__r != null && String.isNotBlank(plan.User__r.Name)
        ? plan.User__r.Name
        : 'A team member';
      String monthLabel = formatPlanMonth(plan);
      Integer visitCount = countScheduledVisits(planId);
      String subject = repName + ' submitted a visit plan for ' + monthLabel;
      String body =
        repName +
        ' submitted a visit plan for ' +
        monthLabel +
        ' with ' +
        visitCount +
        ' planned visit' +
        (visitCount == 1 ? '' : 's') +
        '.\n\n' +
        'Open Visit Plan Manager Review in IDH Sales to review and approve the plan.\n' +
        buildRecordUrl(planId);

      sendEmailToUser(plan.Manager__c, subject, body);
      sendCustomNotification(
        plan.Manager__c,
        'Visit plan submitted',
        repName + ' submitted a visit plan for ' + monthLabel + '.',
        planId
      );
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Visit plan manager submit notification failed: ' + e.getMessage()
      );
    }
  }

  public static void notifyRepOnRejection(Id planId, String rejectionReason) {
    if (planId == null) {
      return;
    }
    if (Test.isRunningTest() && skipNotificationsForTest == true) {
      return;
    }
    try {
      Visit_Plan__c plan = loadPlan(planId);
      if (plan == null || plan.User__c == null) {
        return;
      }

      if (plan.User__r == null || String.isBlank(plan.User__r.Email)) {
        return;
      }

      String monthLabel = formatPlanMonth(plan);
      String managerName = plan.Manager__r != null &&
        String.isNotBlank(plan.Manager__r.Name)
        ? plan.Manager__r.Name
        : 'Your manager';
      String reason = String.isNotBlank(rejectionReason)
        ? rejectionReason.trim()
        : 'No reason was provided.';
      String subject = 'Your visit plan for ' + monthLabel + ' was rejected';
      String body =
        'Your visit plan for ' +
        monthLabel +
        ' was rejected by ' +
        managerName +
        '.\n\n' +
        'Reason:\n' +
        reason +
        '\n\n' +
        'Open Monthly Visit Planning in IDH Sales to update your plan and submit again.\n' +
        buildRecordUrl(planId);

      sendEmailToUser(plan.User__c, subject, body);
      sendCustomNotification(
        plan.User__c,
        'Visit plan rejected',
        'Your visit plan for ' + monthLabel + ' was rejected by ' + managerName + '.',
        planId
      );
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Visit plan rep rejection notification failed: ' + e.getMessage()
      );
    }
  }

  public static void notifyRepOnApproval(Id planId) {
    if (planId == null) {
      return;
    }
    if (Test.isRunningTest() && skipNotificationsForTest == true) {
      return;
    }
    try {
      Visit_Plan__c plan = loadPlan(planId);
      if (plan == null || plan.User__c == null) {
        return;
      }

      if (plan.User__r == null || String.isBlank(plan.User__r.Email)) {
        return;
      }

      String monthLabel = formatPlanMonth(plan);
      Integer visitCount = countScheduledVisits(planId);
      String approverName = plan.Approved_By__r != null &&
        String.isNotBlank(plan.Approved_By__r.Name)
        ? plan.Approved_By__r.Name
        : 'Your manager';
      String subject = 'Your visit plan for ' + monthLabel + ' was approved';
      String body =
        'Your visit plan for ' +
        monthLabel +
        ' was approved by ' +
        approverName +
        '.\n\n' +
        visitCount +
        ' planned visit' +
        (visitCount == 1 ? ' has' : 's have') +
        ' been created in Salesforce.\n' +
        buildRecordUrl(planId);

      sendEmailToUser(plan.User__c, subject, body);
      sendCustomNotification(
        plan.User__c,
        'Visit plan approved',
        'Your visit plan for ' + monthLabel + ' was approved by ' + approverName + '.',
        planId
      );
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Visit plan rep approval notification failed: ' + e.getMessage()
      );
    }
  }

  @TestVisible
  private static Visit_Plan__c loadPlan(Id planId) {
    List<Visit_Plan__c> plans = [
      SELECT
        Id,
        Name,
        Plan_Year__c,
        Plan_Month__c,
        User__c,
        User__r.Name,
        User__r.Email,
        Manager__c,
        Manager__r.Name,
        Manager__r.Email,
        Approved_By__c,
        Approved_By__r.Name
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    return plans.isEmpty() ? null : plans[0];
  }

  private static Integer countScheduledVisits(Id planId) {
    return [
      SELECT COUNT()
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
  }

  private static String formatPlanMonth(Visit_Plan__c plan) {
    if (plan.Plan_Year__c == null || plan.Plan_Month__c == null) {
      return 'the upcoming month';
    }
    Date planMonth = Date.newInstance(
      Integer.valueOf(plan.Plan_Year__c),
      Integer.valueOf(plan.Plan_Month__c),
      1
    );
    return DateTime.newInstance(planMonth, Time.newInstance(0, 0, 0, 0)).format('MMMM yyyy');
  }

  private static String buildRecordUrl(Id planId) {
    return URL.getOrgDomainUrl().toExternalForm() + '/' + String.valueOf(planId);
  }

  public static User resolveEmailSenderUser() {
    List<User> senders = [
      SELECT Id
      FROM User
      WHERE
        IsActive = TRUE
        AND Email != NULL
        AND (NOT Email LIKE '%.invalid')
        AND Profile.Name = 'System Administrator'
      ORDER BY LastModifiedDate DESC
      LIMIT 1
    ];
    return senders.isEmpty() ? null : senders[0];
  }

  private static Boolean hasDeliverableEmail(String email) {
    return String.isNotBlank(email) && !email.trim().toLowerCase().endsWith('.invalid');
  }

  private static void sendEmailToUser(Id userId, String subject, String plainBody) {
    if (userId == null || !canSendEmailToUser(userId)) {
      return;
    }
    if (shouldDelegateEmailSend()) {
      System.enqueueJob(new VisitPlanEmailQueueable(userId, subject, plainBody));
      return;
    }
    sendEmailNow(userId, subject, plainBody);
  }

  private static Boolean canSendEmailToUser(Id userId) {
    List<User> recipients = [
      SELECT Email
      FROM User
      WHERE Id = :userId
      LIMIT 1
    ];
    return !recipients.isEmpty() && hasDeliverableEmail(recipients[0].Email);
  }

  private static Boolean shouldDelegateEmailSend() {
    if (![SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox) {
      return false;
    }
    List<User> currentUsers = [
      SELECT Email
      FROM User
      WHERE Id = :UserInfo.getUserId()
      LIMIT 1
    ];
    if (currentUsers.isEmpty()) {
      return true;
    }
    return !hasDeliverableEmail(currentUsers[0].Email);
  }

  public static void sendEmailNow(Id userId, String subject, String plainBody) {
    if (userId == null || !canSendEmailToUser(userId)) {
      return;
    }
    Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
    mail.setTargetObjectId(userId);
    mail.setTreatTargetObjectAsRecipient(true);
    mail.setSubject(subject);
    mail.setPlainTextBody(plainBody);
    mail.setSaveAsActivity(false);
    mail.setUseSignature(false);
    Messaging.SendEmailResult[] results = Messaging.sendEmail(
      new List<Messaging.SingleEmailMessage>{ mail }
    );
    for (Messaging.SendEmailResult result : results) {
      if (!result.isSuccess()) {
        for (Database.Error error : result.getErrors()) {
          System.debug(
            LoggingLevel.WARN,
            'Visit plan email failed: ' + error.getStatusCode() + ' - ' + error.getMessage()
          );
        }
      }
    }
  }

  private static void sendCustomNotification(
    Id userId,
    String title,
    String body,
    Id targetId
  ) {
    Id notifTypeId = resolveNotificationTypeId();
    if (notifTypeId == null || userId == null || targetId == null) {
      return;
    }
    try {
      Messaging.CustomNotification notification = new Messaging.CustomNotification();
      notification.setTitle(title);
      notification.setBody(body);
      notification.setNotificationTypeId(notifTypeId);
      notification.setTargetId(targetId);
      notification.send(new Set<String>{ userId });
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Visit plan custom notification failed: ' + e.getMessage()
      );
    }
  }

  private static Id resolveNotificationTypeId() {
    if (cachedNotificationTypeId != null) {
      return cachedNotificationTypeId;
    }
    List<CustomNotificationType> types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = :NOTIF_TYPE_DEV_NAME
      LIMIT 1
    ];
    if (!types.isEmpty()) {
      cachedNotificationTypeId = types[0].Id;
      return cachedNotificationTypeId;
    }
    types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = :FALLBACK_NOTIF_TYPE_DEV_NAME
      LIMIT 1
    ];
    if (!types.isEmpty()) {
      cachedNotificationTypeId = types[0].Id;
    }
    return cachedNotificationTypeId;
  }
}
