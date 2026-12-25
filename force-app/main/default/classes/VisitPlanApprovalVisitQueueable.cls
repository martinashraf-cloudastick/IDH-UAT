/**
 * Creates materialized Visit__c rows after manager approval when the plan is too large for one synchronous transaction.
 */
public without sharing class VisitPlanApprovalVisitQueueable implements Queueable {
  @TestVisible
  private static final Integer VISIT_CREATE_CHUNK_SIZE = 25;

  @TestVisible
  private static Integer chunkSizeOverride;

  @TestVisible
  private static Boolean forceQueueableChainInTest;

  private final Id planId;
  private final Id repUserId;
  private final Boolean sendApprovalNotificationWhenDone;
  private final List<Id> pendingOrchestratorPlanIds;

  public VisitPlanApprovalVisitQueueable(Id planId, Id repUserId) {
    this(planId, repUserId, true);
  }

  public VisitPlanApprovalVisitQueueable(
    Id planId,
    Id repUserId,
    Boolean sendApprovalNotificationWhenDone
  ) {
    this(planId, repUserId, sendApprovalNotificationWhenDone, null);
  }

  public VisitPlanApprovalVisitQueueable(
    Id planId,
    Id repUserId,
    Boolean sendApprovalNotificationWhenDone,
    List<Id> pendingOrchestratorPlanIds
  ) {
    this.planId = planId;
    this.repUserId = repUserId;
    this.sendApprovalNotificationWhenDone = sendApprovalNotificationWhenDone == true;
    this.pendingOrchestratorPlanIds = pendingOrchestratorPlanIds != null
      ? new List<Id>(pendingOrchestratorPlanIds)
      : new List<Id>();
  }

  public void execute(QueueableContext context) {
    if (planId == null || repUserId == null) {
      return;
    }
    if (!VisitPlanMaterializeScan.repUserIsActiveForMaterialization(repUserId)) {
      finishVisitMaterialization();
      return;
    }
    Visit_Plan__c plan = [
      SELECT Id, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (items.isEmpty()) {
      finishVisitMaterialization();
      return;
    }
    List<Visit_Plan_Item__c> needingVisits = VisitPlanApprovalService.filterPlanItemsNeedingVisitsForPlan(
      repUserId,
      plan,
      items
    );
    if (needingVisits.isEmpty()) {
      finishVisitMaterialization();
      return;
    }

    Integer maxChunk = chunkSizeOverride != null
      ? chunkSizeOverride
      : (Test.isRunningTest() ? 500 : VISIT_CREATE_CHUNK_SIZE);
    Integer chunkSize = Math.min(maxChunk, needingVisits.size());
    List<Visit_Plan_Item__c> chunk = new List<Visit_Plan_Item__c>();
    for (Integer i = 0; i < chunkSize; i++) {
      chunk.add(needingVisits[i]);
    }
    Integer needingBefore = needingVisits.size();
    Integer createdCount = VisitPlanApprovalService.appendPlannedVisitsFromPlanItems(
      repUserId,
      plan,
      chunk
    );

    List<Visit_Plan_Item__c> stillNeeding = VisitPlanApprovalService.filterPlanItemsNeedingVisitsForPlan(
      repUserId,
      plan,
      items
    );
    if (!stillNeeding.isEmpty()) {
      if (stillNeeding.size() >= needingBefore) {
        throw new VisitPlanApprovalService.VisitPlanCreationException(
          createdCount == 0
            ? 'Could not create planned visits for this approval. Contact support or retry materialization.'
            : 'Visit materialization did not progress for some plan lines. Contact support or retry materialization.'
        );
      }
      if (Test.isRunningTest() && forceQueueableChainInTest != true) {
        VisitPlanApprovalService.appendPlannedVisitsFromPlanItems(repUserId, plan, stillNeeding);
      } else {
        System.enqueueJob(
          new VisitPlanApprovalVisitQueueable(
            planId,
            repUserId,
            sendApprovalNotificationWhenDone,
            pendingOrchestratorPlanIds
          )
        );
      }
      return;
    }
    finishVisitMaterialization();
  }

  private void finishVisitMaterialization() {
    VisitPlanApprovalService.reconcileApprovedHeaderIfFullyMaterialized(planId);
    if (sendApprovalNotificationWhenDone) {
      VisitPlanNotificationService.notifyRepOnApproval(planId);
    }
    if (!pendingOrchestratorPlanIds.isEmpty()) {
      scheduleNextOrchestratorPlanIfNeeded();
      return;
    }
    scheduleAssignmentSharingForCompletedPlan();
  }

  private void scheduleAssignmentSharingForCompletedPlan() {
    if (Test.isRunningTest() || planId == null) {
      return;
    }
    Set<Id> accountIds = new Set<Id>();
    for (Visit_Plan_Item__c item : [
      SELECT Account__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Account__c != NULL
    ]) {
      accountIds.add(item.Account__c);
    }
    if (accountIds.isEmpty()) {
      return;
    }
    VisitHelperClass.scheduleAssignmentSharingForAutoPlannedVisitAccounts(accountIds);
  }

  private void scheduleNextOrchestratorPlanIfNeeded() {
    if (pendingOrchestratorPlanIds.isEmpty()) {
      return;
    }
    VisitPlanBulkMaterializeQueueable next = new VisitPlanBulkMaterializeQueueable(
      pendingOrchestratorPlanIds
    );
    if (Test.isRunningTest()) {
      next.execute(null);
    } else if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
      System.enqueueJob(next);
    }
  }
}
