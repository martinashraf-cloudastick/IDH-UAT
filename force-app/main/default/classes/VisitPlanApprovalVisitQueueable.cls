/**
 * Async Visit__c creation after a visit plan is approved (production path).
 */
public without sharing class VisitPlanApprovalVisitQueueable implements Queueable {
  private final Id planId;

  public VisitPlanApprovalVisitQueueable(Id planId) {
    this.planId = planId;
  }

  public void execute(QueueableContext context) {
    VisitPlanApprovalService.insertPlannedVisitsForApprovedPlan(planId);
  }
}