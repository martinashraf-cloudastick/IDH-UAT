/**
 * Sends visit plan emails in a valid-user context so sandbox orgs do not
 * suppress delivery when the triggering user has a .invalid email address.
 */
public without sharing class VisitPlanEmailQueueable implements Queueable {
  private final Id recipientUserId;
  private final String subject;
  private final String plainBody;

  public VisitPlanEmailQueueable(Id recipientUserId, String subject, String plainBody) {
    this.recipientUserId = recipientUserId;
    this.subject = subject;
    this.plainBody = plainBody;
  }

  public void execute(QueueableContext context) {
    User sender = VisitPlanNotificationService.resolveEmailSenderUser();
    if (sender != null) {
      System.runAs(sender) {
        VisitPlanNotificationService.sendEmailNow(recipientUserId, subject, plainBody);
      }
      return;
    }
    VisitPlanNotificationService.sendEmailNow(recipientUserId, subject, plainBody);
  }
}
