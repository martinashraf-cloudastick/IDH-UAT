/**
 * Sends manager submit notifications after the plan status update commits.
 */
public class VisitPlanManagerNotifyQueueable implements Queueable {
  private final Id planId;

  public VisitPlanManagerNotifyQueueable(Id planId) {
    this.planId = planId;
  }

  public void execute(QueueableContext context) {
    VisitPlanNotificationService.notifyManagerOnSubmit(planId);
  }
}
