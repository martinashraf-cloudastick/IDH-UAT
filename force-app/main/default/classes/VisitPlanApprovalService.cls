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
        Submitted_Date__c,
        Plan_Year__c,
        Plan_Month__c,
        User__r.Name,
        (SELECT Id FROM Visit_Plan_Items__r)
      FROM Visit_Plan__c
      WHERE Manager__c = :managerId AND Status__c = 'Submitted'
      ORDER BY Submitted_Date__c ASC NULLS LAST
    ]) {
      PlanSummary summary = new PlanSummary();
      summary.planId = plan.Id;
      summary.repName = plan.User__r.Name;
      summary.submittedDate = plan.Submitted_Date__c;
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
      SELECT Id, Status__c, Plan_Year__c, Plan_Month__c, User__r.Name, Manager__c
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
    detail.items = new List<VisitMonthlyPlanningService.AccountPlanningRow>();

    for (Visit_Plan_Item__c item : [
      SELECT
        Id,
        Planned_Date__c,
        Sort_Growth__c,
        Account__c,
        Account__r.External_Id_Clean__c,
        Account__r.External_Id__c,
        Account__r.Name,
        Account__r.Region__c,
        Account__r.Area__c,
        Account__r.Speciality__r.Name,
        Account__r.Category__c,
        Account__r.AccountType__c,
        Account__r.ShippingStreet,
        Assigned_User_Visits__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId
      ORDER BY Sort_Growth__c ASC NULLS LAST, Account__r.Name ASC NULLS LAST
    ]) {
      VisitMonthlyPlanningService.AccountPlanningRow row =
        new VisitMonthlyPlanningService.AccountPlanningRow();
      row.planItemId = item.Id;
      row.assignedUserVisitsId = item.Assigned_User_Visits__c;
      row.accountId = item.Account__c;
      row.externalIdClean = item.Account__r.External_Id_Clean__c;
      row.externalId = item.Account__r.External_Id__c;
      row.accountName = item.Account__r.Name;
      row.region = item.Account__r.Region__c;
      row.area = item.Account__r.Area__c;
      row.specialty = item.Account__r.Speciality__r != null
        ? item.Account__r.Speciality__r.Name
        : null;
      row.category = item.Account__r.Category__c;
      row.accountType = item.Account__r.AccountType__c;
      row.shippingStreet = item.Account__r.ShippingStreet;
      row.priorityGrowth = item.Sort_Growth__c;
      row.plannedDate = item.Planned_Date__c != null
        ? String.valueOf(item.Planned_Date__c)
        : null;
      detail.items.add(row);
    }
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

    User rep = [SELECT Id FROM User WHERE Id = :plan.User__c LIMIT 1];
    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (items.isEmpty()) {
      throw new AuraHandledException('This plan has no visit dates to approve.');
    }

    validateNoDuplicateVisits(rep.Id, items);

    List<Visit__c> visitsToInsert = new List<Visit__c>();
    for (Visit_Plan_Item__c item : items) {
      visitsToInsert.add(
        new Visit__c(
          OwnerId = rep.Id,
          Assigned_To__c = rep.Id,
          Account__c = item.Account__c,
          Visit_Type__c = 'Planned (Automatically)',
          Visit_Date__c = DateTime.newInstanceGmt(
            item.Planned_Date__c.year(),
            item.Planned_Date__c.month(),
            item.Planned_Date__c.day(),
            9,
            0,
            0
          ),
          Duration__c = 30
        )
      );
    }

    new VisitInserter().insertPlannedVisits(visitsToInsert);

    plan.Status__c = 'Approved';
    plan.Approved_Date__c = System.now();
    plan.Approved_By__c = UserInfo.getUserId();
    update plan;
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
      visitDates.add(item.Planned_Date__c);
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
        String.valueOf(item.Account__c) + '|' + String.valueOf(item.Planned_Date__c);
      if (existingKeys.contains(key)) {
        throw new AuraHandledException(
          'A planned visit already exists for one or more account/date combinations.'
        );
      }
    }
  }
}
