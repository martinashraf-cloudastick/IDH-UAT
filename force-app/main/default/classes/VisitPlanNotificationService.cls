/**
 * Sends visit plan approval workflow emails to managers and reps.
 */
public without sharing class VisitPlanNotificationService {

  public static void notifyManagerOnSubmit(Id planId) {
    if (planId == null) {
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
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Visit plan manager submit notification failed: ' + e.getMessage()
      );
    }
  }

  public static void notifyRepOnApproval(Id planId) {
    if (planId == null) {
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

  private static void sendEmailToUser(Id userId, String subject, String plainBody) {
    if (userId == null) {
      return;
    }
    Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
    mail.setTargetObjectId(userId);
    mail.setTreatTargetObjectAsRecipient(true);
    mail.setSubject(subject);
    mail.setPlainTextBody(plainBody);
    mail.setSaveAsActivity(false);
    Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
  }
}
