/**
 * Starts visit materialization for approved plans one at a time (one child queueable per execution).
 */
public without sharing class VisitPlanBulkMaterializeQueueable implements Queueable {
  private final List<Id> planIds;

  public VisitPlanBulkMaterializeQueueable(List<Id> planIds) {
    this.planIds = planIds == null ? new List<Id>() : new List<Id>(planIds);
  }

  public void execute(QueueableContext context) {
    if (planIds.isEmpty()) {
      return;
    }
    Id currentPlanId = planIds[0];
    List<Id> remainingPlanIds = new List<Id>();
    for (Integer i = 1; i < planIds.size(); i++) {
      remainingPlanIds.add(planIds[i]);
    }
    if (!VisitPlanMaterializeScan.planRepIsActiveForMaterialization(currentPlanId)) {
      scheduleRemainingPlans(remainingPlanIds);
      return;
    }
    VisitPlanApprovalService.enqueueMissingVisitsForPlan(
      currentPlanId,
      remainingPlanIds
    );
  }

  private void scheduleRemainingPlans(List<Id> remainingPlanIds) {
    if (remainingPlanIds == null || remainingPlanIds.isEmpty()) {
      return;
    }
    if (Test.isRunningTest()) {
      new VisitPlanBulkMaterializeQueueable(remainingPlanIds).execute(null);
    } else if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
      System.enqueueJob(new VisitPlanBulkMaterializeQueueable(remainingPlanIds));
    }
  }
}