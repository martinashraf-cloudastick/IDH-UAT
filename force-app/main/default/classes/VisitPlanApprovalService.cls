/**
 * Manager approval and Visit__c creation for approved visit plans.
 */
public with sharing class VisitPlanApprovalService {

  public class PlanSummary {
    @AuraEnabled public Id planId { get; set; }
    @AuraEnabled public String repName { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public Datetime submittedDate { get; set; }
    @AuraEnabled public Integer itemCount { get; set; }
  }

  public class PlanDetail {
    @AuraEnabled public Id planId { get; set; }
    @AuraEnabled public String repName { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public String status { get; set; }
    @AuraEnabled public VisitMonthlyPlanningService.PlanningContext context { get; set; }
    @AuraEnabled public List<VisitMonthlyPlanningService.AccountPlanningRow> items { get; set; }
  }

  public static List<PlanSummary> getPendingPlansForManager(Id managerId) {
    if (managerId == null) {
      managerId = UserInfo.getUserId();
    }

    List<PlanSummary> summaries = new List<PlanSummary>();
    for (Visit_Plan__c plan : [
      SELECT
        Id,
        LastModifiedDate,
        Plan_Year__c,
        Plan_Month__c,
        User__r.Name,
        (SELECT Id FROM Visit_Plan_Items__r)
      FROM Visit_Plan__c
      WHERE Manager__c = :managerId AND Status__c = 'Submitted'
      ORDER BY LastModifiedDate ASC NULLS LAST
    ]) {
      PlanSummary summary = new PlanSummary();
      summary.planId = plan.Id;
      summary.repName = plan.User__r.Name;
      summary.submittedDate = plan.LastModifiedDate;
      summary.itemCount = plan.Visit_Plan_Items__r != null ? plan.Visit_Plan_Items__r.size() : 0;
      Date planMonth = Date.newInstance(
        Integer.valueOf(plan.Plan_Year__c),
        Integer.valueOf(plan.Plan_Month__c),
        1
      );
      summary.planMonthLabel = DateTime.newInstance(planMonth, Time.newInstance(0, 0, 0, 0))
        .format('MMMM yyyy');
      summaries.add(summary);
    }
    return summaries;
  }

  public static PlanDetail getPlanDetail(Id planId) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, Plan_Year__c, Plan_Month__c, User__c, User__r.Name, Manager__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);

    PlanDetail detail = new PlanDetail();
    detail.planId = plan.Id;
    detail.repName = plan.User__r.Name;
    detail.status = plan.Status__c;
    Date planMonth = Date.newInstance(
      Integer.valueOf(plan.Plan_Year__c),
      Integer.valueOf(plan.Plan_Month__c),
      1
    );
    detail.planMonthLabel = DateTime.newInstance(planMonth, Time.newInstance(0, 0, 0, 0))
      .format('MMMM yyyy');
    detail.context = VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(
      Integer.valueOf(plan.Plan_Year__c),
      Integer.valueOf(plan.Plan_Month__c)
    );
    VisitPlanRepOffDaysService.applyToPlanningContext(detail.context, plan.User__c);
    List<VisitMonthlyPlanningService.AccountPlanningRow> items = VisitPlanAccountRowBuilder.build(
      plan.User__c,
      Integer.valueOf(plan.Plan_Year__c),
      Integer.valueOf(plan.Plan_Month__c),
      plan.Id
    );
    VisitPlanMagoSnapshotService.ensureMagoOnRows(
      plan.Id,
      plan.User__c,
      Integer.valueOf(plan.Plan_Year__c),
      Integer.valueOf(plan.Plan_Month__c),
      items
    );
    detail.items = items;
    return detail;
  }

  public static void approvePlan(Id planId) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, User__c, Manager__c, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);
    if (plan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be approved.');
    }

    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (items.isEmpty()) {
      throw new AuraHandledException('This plan has no visit dates to approve.');
    }

    validateNoDuplicateVisits(plan.User__c, items);

    insertPlannedVisitsForApprovedPlan(
      planId,
      plan.User__c,
      plan.Manager__c,
      UserInfo.getUserId()
    );

    plan.Status__c = 'Approved';
    plan.Approved_Date__c = System.now();
    plan.Approved_By__c = UserInfo.getUserId();
    update plan;
    VisitPlanNotificationService.notifyRepOnApproval(plan.Id);
  }

  /**
   * Creates Visit__c rows for an approved plan. Skips insert (no exception) when no active
   * user can own the records — used by VisitPlanApprovalVisitQueueable after manager approval.
   */
  public static void insertPlannedVisitsForApprovedPlan(Id planId) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, User__c, Manager__c, Approved_By__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    if (plan.Status__c != 'Submitted' && plan.Status__c != 'Approved') {
      return;
    }

    Id approverId = plan.Approved_By__c != null ? plan.Approved_By__c : UserInfo.getUserId();
    insertPlannedVisitsForApprovedPlan(planId, plan.User__c, plan.Manager__c, approverId);
  }

  private static void insertPlannedVisitsForApprovedPlan(
    Id planId,
    Id repUserId,
    Id managerId,
    Id approvedById
  ) {
    Id visitOwnerId = resolveVisitOwnerId(repUserId, managerId, approvedById);
    if (visitOwnerId == null) {
      return;
    }

    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (items.isEmpty()) {
      return;
    }

    List<Visit__c> visitsToInsert = new List<Visit__c>();
    for (Visit_Plan_Item__c item : items) {
      visitsToInsert.add(
        new Visit__c(
          OwnerId = visitOwnerId,
          Assigned_To__c = repUserId,
          Account__c = item.Account__c,
          Visit_Type__c = 'Planned (Automatically)',
          Visit_Date__c = DateTime.newInstanceGmt(
            item.Planned_Date__c.yearGmt(),
            item.Planned_Date__c.monthGmt(),
            item.Planned_Date__c.dayGmt(),
            item.Planned_Date__c.hourGmt(),
            item.Planned_Date__c.minuteGmt(),
            item.Planned_Date__c.secondGmt()
          ),
          Duration__c = 30
        )
      );
    }

    new VisitInserter().insertPlannedVisits(visitsToInsert);
  }

  @TestVisible
  private static Id resolveVisitOwnerId(Id repUserId, Id managerId, Id approvedById) {
    if (repUserId != null) {
      User rep = [SELECT IsActive FROM User WHERE Id = :repUserId LIMIT 1];
      if (rep.IsActive) {
        return repUserId;
      }
    }
    if (managerId != null) {
      User manager = [SELECT IsActive FROM User WHERE Id = :managerId LIMIT 1];
      if (manager.IsActive) {
        return managerId;
      }
    }
    if (approvedById != null) {
      User approver = [SELECT IsActive FROM User WHERE Id = :approvedById LIMIT 1];
      if (approver.IsActive) {
        return approvedById;
      }
    }
    return null;
  }

  public static void updatePlanItems(
    Id planId,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, Manager__c, User__c, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);
    if (plan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be edited.');
    }

    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(
        Integer.valueOf(plan.Plan_Year__c),
        Integer.valueOf(plan.Plan_Month__c)
      );
    VisitMonthlyPlanningService.validatePlanItemDates(lines, ctx, plan.User__c);

    Set<Id> requestedAuvIds = new Set<Id>();
    if (lines != null) {
      for (VisitMonthlyPlanningService.LineInput line : lines) {
        if (line != null && line.assignedUserVisitsId != null) {
          requestedAuvIds.add(line.assignedUserVisitsId);
        }
      }
    }

    Set<Id> validAuvIds = new Set<Id>();
    for (Assigned_User_Visits__c assignment : [
      SELECT Id
      FROM Assigned_User_Visits__c
      WHERE User__c = :plan.User__c AND Id IN :requestedAuvIds
    ]) {
      validAuvIds.add(assignment.Id);
    }

    Map<Id, Visit_Plan_Item__c> itemsByAuv = new Map<Id, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : [
      SELECT Id, Assigned_User_Visits__c, Planned_Date__c, Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId
    ]) {
      if (item.Assigned_User_Visits__c != null) {
        itemsByAuv.put(item.Assigned_User_Visits__c, item);
      }
    }

    List<Visit_Plan_Item__c> toUpsert = new List<Visit_Plan_Item__c>();
    if (lines != null) {
      for (VisitMonthlyPlanningService.LineInput line : lines) {
        if (
          line == null ||
          line.assignedUserVisitsId == null ||
          line.accountId == null ||
          !validAuvIds.contains(line.assignedUserVisitsId)
        ) {
          continue;
        }

        Visit_Plan_Item__c item = itemsByAuv.get(line.assignedUserVisitsId);
        if (item == null) {
          if (String.isBlank(line.plannedDate)) {
            continue;
          }
          item = new Visit_Plan_Item__c(
            Visit_Plan__c = planId,
            Assigned_User_Visits__c = line.assignedUserVisitsId,
            Account__c = line.accountId
          );
        }

        item.Planned_Date__c = String.isBlank(line.plannedDate)
          ? null
          : VisitMonthlyPlanningService.parsePlannedDateTime(line.plannedDate);
        item.Sort_Growth__c = line.priorityGrowth;
        toUpsert.add(item);
      }
    }

    if (!toUpsert.isEmpty()) {
      upsert toUpsert;
    }
  }

  public static void rejectPlan(Id planId, String rejectionReason) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, Manager__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);
    if (plan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be rejected.');
    }

    List<Visit_Plan_Item__c> items = [
      SELECT Id, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    for (Visit_Plan_Item__c item : items) {
      item.Planned_Date__c = null;
    }
    if (!items.isEmpty()) {
      update items;
    }

    plan.Status__c = 'Rejected';
    plan.Rejection_Reason__c = rejectionReason;
    update plan;
    VisitPlanNotificationService.notifyRepOnRejection(plan.Id, rejectionReason);
  }

  private static void assertCanReviewPlan(Visit_Plan__c plan) {
    if (plan.Manager__c != UserInfo.getUserId()) {
      throw new AuraHandledException('Only the assigned manager can review this plan.');
    }
  }

  private without sharing class VisitInserter {
    private void insertPlannedVisits(List<Visit__c> visits) {
      Database.insert(visits, AccessLevel.SYSTEM_MODE);
    }
  }

  private static void validateNoDuplicateVisits(Id repId, List<Visit_Plan_Item__c> items) {
    Set<Id> accountIds = new Set<Id>();
    Set<Date> visitDates = new Set<Date>();
    for (Visit_Plan_Item__c item : items) {
      accountIds.add(item.Account__c);
      visitDates.add(item.Planned_Date__c.dateGmt());
    }

    Set<String> existingKeys = new Set<String>();
    for (Visit__c existing : [
      SELECT Account__c, Visit_Date__c
      FROM Visit__c
      WHERE
        Assigned_To__c = :repId
        AND Visit_Type__c = 'Planned (Automatically)'
        AND Account__c IN :accountIds
    ]) {
      if (existing.Account__c == null || existing.Visit_Date__c == null) {
        continue;
      }
      existingKeys.add(
        String.valueOf(existing.Account__c) +
          '|' +
          String.valueOf(
            Date.newInstance(
              existing.Visit_Date__c.year(),
              existing.Visit_Date__c.month(),
              existing.Visit_Date__c.day()
            )
          )
      );
    }

    for (Visit_Plan_Item__c item : items) {
      String key =
        String.valueOf(item.Account__c) +
        '|' +
        String.valueOf(item.Planned_Date__c.dateGmt());
      if (existingKeys.contains(key)) {
        throw new AuraHandledException(
          'A planned visit already exists for one or more account/date combinations.'
        );
      }
    }
  }
}
