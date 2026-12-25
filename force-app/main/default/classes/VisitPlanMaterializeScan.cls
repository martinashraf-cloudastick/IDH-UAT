/**
 * Scoped materialization scan for large orgs (avoids querying all visits in a calendar month).
 */
public without sharing class VisitPlanMaterializeScan {
  @TestVisible
  private static final Integer MATERIALIZED_VISIT_REP_ID_CHUNK = 2000;

  /**
   * When a calendar month has very many plan lines, pre-loading all materialized visit keys in the
   * same transaction exceeds org query-row limits. Enqueue per-plan checks instead (queueable no-ops if complete).
   */
  @TestVisible
  private static final Integer LIGHTWEIGHT_MATERIALIZE_PLAN_ITEM_THRESHOLD = 8000;

  @TestVisible
  private static Integer planItemCountOverride;

  public static Boolean repUserIsActiveForMaterialization(Id userId) {
    if (userId == null) {
      return false;
    }
    List<User> users = [
      SELECT IsActive
      FROM User
      WHERE Id = :userId
      LIMIT 1
    ];
    return !users.isEmpty() && users[0].IsActive == true;
  }

  public static Boolean planRepIsActiveForMaterialization(Id planId) {
    if (planId == null) {
      return false;
    }
    List<Visit_Plan__c> plans = [
      SELECT User__c, OwnerId
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    if (plans.isEmpty()) {
      return false;
    }
    Visit_Plan__c plan = plans[0];
    Id repUserId = plan.User__c != null ? plan.User__c : plan.OwnerId;
    return repUserIsActiveForMaterialization(repUserId);
  }

  public static VisitMonthlyPlanningService.MaterializeApprovedPlansReport materializeMissingVisitsForApprovedPlans(
    Boolean dryRun,
    Integer planYear,
    Integer planMonth
  ) {
    VisitMonthlyPlanningService.MaterializeApprovedPlansReport report =
      new VisitMonthlyPlanningService.MaterializeApprovedPlansReport();
    Map<Id, Visit_Plan__c> approvedWithPendingLines = resolvePlansForMaterializationEnqueue(
      planYear,
      planMonth
    );
    report.approvedPlansWithMissingVisits = approvedWithPendingLines.size();
    for (Visit_Plan__c plan : approvedWithPendingLines.values()) {
      addMaterializeNote(report, formatPlanReconcileLabel(plan));
    }
    if (dryRun == true || approvedWithPendingLines.isEmpty()) {
      return report;
    }
    System.enqueueJob(
      new VisitPlanBulkMaterializeQueueable(new List<Id>(approvedWithPendingLines.keySet()))
    );
    report.materializationScheduled = true;
    return report;
  }

  private static Map<Id, Visit_Plan__c> resolvePlansForMaterializationEnqueue(
    Integer planYear,
    Integer planMonth
  ) {
    if (useLightweightMaterializeScan(planYear, planMonth)) {
      return loadApprovedPlanHeadersForMaterialization(planYear, planMonth);
    }
    return loadApprovedPlansWithUnmaterializedLines(planYear, planMonth);
  }

  private static Boolean useLightweightMaterializeScan(
    Integer planYear,
    Integer planMonth
  ) {
    if (planItemCountOverride != null) {
      return planItemCountOverride > LIGHTWEIGHT_MATERIALIZE_PLAN_ITEM_THRESHOLD;
    }
    if (planYear == null || planMonth == null) {
      return false;
    }
    Integer materializeLineCount = [
      SELECT COUNT()
      FROM Visit_Plan_Item__c
      WHERE
        Planned_Date__c != NULL
        AND Visit_Plan__r.Plan_Year__c = :planYear
        AND Visit_Plan__r.Plan_Month__c = :planMonth
        AND (
          Visit_Plan__r.Status__c = 'Approved'
          OR (
            Visit_Plan__r.Status__c = 'Draft'
            AND Visit_Plan__r.Approved_Date__c != NULL
          )
        )
    ];
    return materializeLineCount > LIGHTWEIGHT_MATERIALIZE_PLAN_ITEM_THRESHOLD;
  }

  public static Map<Id, Visit_Plan__c> loadApprovedPlanHeadersForMaterialization(
    Integer planYear,
    Integer planMonth
  ) {
    Map<Id, Visit_Plan__c> plansWithActiveRep = new Map<Id, Visit_Plan__c>();
    if (planYear == null || planMonth == null) {
      return plansWithActiveRep;
    }
    String statusApproved = 'Approved';
    String statusDraft = 'Draft';
    List<Visit_Plan__c> plans = [
      SELECT Id, User__c, OwnerId, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE
        Plan_Year__c = :planYear
        AND Plan_Month__c = :planMonth
        AND (
          Status__c = :statusApproved
          OR (Status__c = :statusDraft AND Approved_Date__c != NULL)
        )
    ];
    Set<Id> repUserIds = new Set<Id>();
    for (Visit_Plan__c plan : plans) {
      if (plan.User__c != null) {
        repUserIds.add(plan.User__c);
      } else if (plan.OwnerId != null) {
        repUserIds.add(plan.OwnerId);
      }
    }
    Set<Id> activeRepIds = loadActiveRepIds(repUserIds);
    for (Visit_Plan__c plan : plans) {
      Id repId = plan.User__c != null ? plan.User__c : plan.OwnerId;
      if (repId != null && activeRepIds.contains(repId)) {
        plansWithActiveRep.put(plan.Id, plan);
      }
    }
    return plansWithActiveRep;
  }

  public static Map<Id, Visit_Plan__c> loadApprovedPlansWithUnmaterializedLines(
    Integer planYear,
    Integer planMonth
  ) {
    Map<String, Set<String>> materializedKeysByRepMonth = new Map<String, Set<String>>();
    List<Visit_Plan_Item__c> materializeItems = queryPlanItemsForMaterialize(
      planYear,
      planMonth
    );
    Map<Id, Set<String>> materializedKeysByRepForMonth = null;
    if (planYear != null && planMonth != null) {
      materializedKeysByRepForMonth = loadMaterializedKeysByRepForCalendarMonth(
        planYear,
        planMonth,
        collectRepUserIdsFromPlanItems(materializeItems)
      );
    }
    return collectPlansWithUnmaterializedLines(
      materializeItems,
      materializedKeysByRepMonth,
      materializedKeysByRepForMonth
    );
  }

  public static Set<Id> collectRepUserIdsFromPlanItems(List<Visit_Plan_Item__c> items) {
    Set<Id> repIds = new Set<Id>();
    if (items == null) {
      return repIds;
    }
    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Visit_Plan__r == null) {
        continue;
      }
      if (item.Visit_Plan__r.User__c != null) {
        repIds.add(item.Visit_Plan__r.User__c);
      } else if (item.Visit_Plan__r.OwnerId != null) {
        repIds.add(item.Visit_Plan__r.OwnerId);
      }
    }
    return repIds;
  }

  public static Map<Id, Set<String>> loadMaterializedKeysByRepForCalendarMonth(
    Integer planYear,
    Integer planMonth,
    Set<Id> repUserIds
  ) {
    Map<Id, Set<String>> keysByRep = new Map<Id, Set<String>>();
    if (planYear == null || planMonth == null || repUserIds == null || repUserIds.isEmpty()) {
      return keysByRep;
    }
    Date planStart = Date.newInstance(planYear, planMonth, 1);
    Date planEnd = planStart.addMonths(1).addDays(-1);
    DateTime rangeStartDt = DateTime.newInstanceGmt(
      planStart.year(),
      planStart.month(),
      planStart.day(),
      0,
      0,
      0
    );
    DateTime rangeEndDt = DateTime.newInstanceGmt(
      planEnd.year(),
      planEnd.month(),
      planEnd.day(),
      23,
      59,
      59
    );
    List<Id> repIdList = new List<Id>(repUserIds);
    for (
      Integer offset = 0;
      offset < repIdList.size();
      offset += MATERIALIZED_VISIT_REP_ID_CHUNK
    ) {
      Integer endIdx = Math.min(
        offset + MATERIALIZED_VISIT_REP_ID_CHUNK,
        repIdList.size()
      );
      List<Id> repChunk = new List<Id>();
      for (Integer i = offset; i < endIdx; i++) {
        repChunk.add(repIdList[i]);
      }
      for (Visit__c visit : [
        SELECT Assigned_To__c, Account__c, Visit_Date__c
        FROM Visit__c
        WHERE
          Assigned_To__c IN :repChunk
          AND Visit_Type__c = 'Planned (Automatically)'
          AND Visit_Date__c >= :rangeStartDt
          AND Visit_Date__c <= :rangeEndDt
      ]) {
        if (visit.Account__c == null || visit.Visit_Date__c == null) {
          continue;
        }
        Set<String> keys = keysByRep.get(visit.Assigned_To__c);
        if (keys == null) {
          keys = new Set<String>();
          keysByRep.put(visit.Assigned_To__c, keys);
        }
        keys.add(
          VisitPlanApprovalService.plannedVisitKey(
            visit.Account__c,
            visit.Visit_Date__c.dateGmt()
          )
        );
      }
    }
    return keysByRep;
  }

  private static List<Visit_Plan_Item__c> queryPlanItemsForMaterialize(
    Integer planYear,
    Integer planMonth
  ) {
    String statusApproved = 'Approved';
    String statusDraft = 'Draft';
    if (planYear != null && planMonth != null) {
      return [
        SELECT
          Account__c,
          Planned_Date__c,
          Visit_Plan__c,
          Visit_Plan__r.User__c,
          Visit_Plan__r.OwnerId,
          Visit_Plan__r.Plan_Year__c,
          Visit_Plan__r.Plan_Month__c
        FROM Visit_Plan_Item__c
        WHERE
          Planned_Date__c != NULL
          AND Visit_Plan__r.Plan_Year__c = :planYear
          AND Visit_Plan__r.Plan_Month__c = :planMonth
          AND (
            Visit_Plan__r.Status__c = :statusApproved
            OR (Visit_Plan__r.Status__c = :statusDraft AND Visit_Plan__r.Approved_Date__c != NULL)
          )
      ];
    }
    return [
      SELECT
        Account__c,
        Planned_Date__c,
        Visit_Plan__c,
        Visit_Plan__r.User__c,
        Visit_Plan__r.OwnerId,
        Visit_Plan__r.Plan_Year__c,
        Visit_Plan__r.Plan_Month__c
      FROM Visit_Plan_Item__c
      WHERE
        Planned_Date__c != NULL
        AND (
          Visit_Plan__r.Status__c = :statusApproved
          OR (Visit_Plan__r.Status__c = :statusDraft AND Visit_Plan__r.Approved_Date__c != NULL)
        )
    ];
  }

  private static Map<Id, Visit_Plan__c> collectPlansWithUnmaterializedLines(
    List<Visit_Plan_Item__c> items,
    Map<String, Set<String>> materializedKeysByRepMonth,
    Map<Id, Set<String>> materializedKeysByRepForMonth
  ) {
    Map<Id, Visit_Plan__c> plansWithPending = new Map<Id, Visit_Plan__c>();
    Set<Id> activeRepIds = loadActiveRepIds(collectRepUserIdsFromPlanItems(items));
    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Visit_Plan__c == null) {
        continue;
      }
      if (plansWithPending.containsKey(item.Visit_Plan__c)) {
        continue;
      }
      if (item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      Visit_Plan__c plan = visitPlanHeaderFromItem(item);
      Id repId = plan.User__c != null ? plan.User__c : plan.OwnerId;
      if (repId == null || !activeRepIds.contains(repId)) {
        continue;
      }
      Integer planYear = plan.Plan_Year__c == null
        ? null
        : Integer.valueOf(plan.Plan_Year__c);
      Integer planMonth = plan.Plan_Month__c == null
        ? null
        : Integer.valueOf(plan.Plan_Month__c);
      if (planYear == null || planMonth == null) {
        continue;
      }
      Set<String> materializedKeys = resolveMaterializedKeysForRep(
        repId,
        planYear,
        planMonth,
        materializedKeysByRepMonth,
        materializedKeysByRepForMonth
      );
      if (
        !materializedKeys.contains(
          VisitPlanApprovalService.plannedVisitKey(
            item.Account__c,
            item.Planned_Date__c.dateGmt()
          )
        )
      ) {
        plansWithPending.put(plan.Id, plan);
      }
    }
    return plansWithPending;
  }

  private static Visit_Plan__c visitPlanHeaderFromItem(Visit_Plan_Item__c item) {
    return new Visit_Plan__c(
      Id = item.Visit_Plan__c,
      User__c = item.Visit_Plan__r.User__c,
      OwnerId = item.Visit_Plan__r.OwnerId,
      Plan_Year__c = item.Visit_Plan__r.Plan_Year__c,
      Plan_Month__c = item.Visit_Plan__r.Plan_Month__c
    );
  }

  private static Set<String> resolveMaterializedKeysForRep(
    Id repUserId,
    Integer planYear,
    Integer planMonth,
    Map<String, Set<String>> materializedKeysByRepMonth,
    Map<Id, Set<String>> materializedKeysByRepForMonth
  ) {
    if (materializedKeysByRepForMonth != null) {
      Set<String> preloaded = materializedKeysByRepForMonth.get(repUserId);
      return preloaded == null ? new Set<String>() : preloaded;
    }
    return materializedKeysForRepMonth(
      repUserId,
      planYear,
      planMonth,
      materializedKeysByRepMonth
    );
  }

  private static Set<String> materializedKeysForRepMonth(
    Id repUserId,
    Integer planYear,
    Integer planMonth,
    Map<String, Set<String>> materializedKeysByRepMonth
  ) {
    String cacheKey =
      String.valueOf(repUserId) +
      '|' +
      String.valueOf(planYear) +
      '|' +
      String.valueOf(planMonth);
    if (!materializedKeysByRepMonth.containsKey(cacheKey)) {
      materializedKeysByRepMonth.put(
        cacheKey,
        VisitPlanApprovalService.loadMaterializedVisitKeysForPlanMonth(
          repUserId,
          planYear,
          planMonth
        )
      );
    }
    return materializedKeysByRepMonth.get(cacheKey);
  }

  private static Set<Id> loadActiveRepIds(Set<Id> repUserIds) {
    Set<Id> active = new Set<Id>();
    if (repUserIds == null || repUserIds.isEmpty()) {
      return active;
    }
    List<Id> repIdList = new List<Id>(repUserIds);
    for (
      Integer offset = 0;
      offset < repIdList.size();
      offset += MATERIALIZED_VISIT_REP_ID_CHUNK
    ) {
      Integer endIdx = Math.min(
        offset + MATERIALIZED_VISIT_REP_ID_CHUNK,
        repIdList.size()
      );
      List<Id> repChunk = new List<Id>();
      for (Integer i = offset; i < endIdx; i++) {
        repChunk.add(repIdList[i]);
      }
      for (User u : [
        SELECT Id
        FROM User
        WHERE Id IN :repChunk AND IsActive = TRUE
      ]) {
        active.add(u.Id);
      }
    }
    return active;
  }

  private static String formatPlanReconcileLabel(Visit_Plan__c plan) {
    return String.valueOf(plan.Plan_Year__c) +
      '-' +
      String.valueOf(plan.Plan_Month__c) +
      ' plan ' +
      plan.Id;
  }

  private static void addMaterializeNote(
    VisitMonthlyPlanningService.MaterializeApprovedPlansReport report,
    String note
  ) {
    if (report.notes.size() >= 200) {
      if (!report.notes.contains('(additional plans omitted from notes)')) {
        report.notes.add('(additional plans omitted from notes)');
      }
      return;
    }
    report.notes.add(note);
  }
}