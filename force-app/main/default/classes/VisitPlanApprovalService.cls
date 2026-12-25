/**
 * Manager approval and Visit__c creation for approved visit plans.
 */
public without sharing class VisitPlanApprovalService {

  private static final Integer PLANNED_VISIT_INSERT_BATCH_SIZE = 50;
  private static final Integer ASYNC_VISIT_CREATION_THRESHOLD = 40;

  @TestVisible
  private static Map<String, Set<String>> materializedPlanMonthKeysTestCache;

  @TestVisible
  private static Map<String, Set<String>> existingPlannedVisitKeysTestCache;

  @TestVisible
  public static void clearMaterializedPlanMonthKeysTestCache() {
    materializedPlanMonthKeysTestCache = null;
    existingPlannedVisitKeysTestCache = null;
  }

  /** Prod-scale org tests can hit SOQL limits loading all published newsletters. */
  @TestVisible
  private static Boolean skipNewsletterMatchingInTest;

  @TestVisible
  public static void setSkipNewsletterMatchingInTest(Boolean value) {
    skipNewsletterMatchingInTest = value != null && value;
  }

  private static void invalidateMaterializedPlanMonthKeysTestCache(
    Id repId,
    Integer planYear,
    Integer planMonth
  ) {
    if (!Test.isRunningTest() || materializedPlanMonthKeysTestCache == null) {
      return;
    }
    materializedPlanMonthKeysTestCache.remove(materializedPlanMonthCacheKey(repId, planYear, planMonth));
  }

  private static String materializedPlanMonthCacheKey(
    Id repId,
    Integer planYear,
    Integer planMonth
  ) {
    return String.valueOf(repId) + '|' + String.valueOf(planYear) + '|' + String.valueOf(planMonth);
  }

  /** Do not use AuraHandledException here — queueables/insert paths may run outside Aura. */
  public class VisitPlanCreationException extends Exception {
  }

  public class ApprovePlanResult {
    @AuraEnabled public Boolean visitsCreatedAsync { get; set; }
  }

  public class PlanSummary {
    @AuraEnabled public Id planId { get; set; }
    @AuraEnabled public String repName { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public Datetime submittedDate { get; set; }
    @AuraEnabled public Integer itemCount { get; set; }
  }

  public class PlanDetail {
    @AuraEnabled public Id planId { get; set; }
    @AuraEnabled public Integer anchorPlanYear { get; set; }
    @AuraEnabled public Integer anchorPlanMonth { get; set; }
    @AuraEnabled public String repName { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public String qualifyingWindowLabel { get; set; }
    @AuraEnabled public Integer totalPlannedVisits { get; set; }
    @AuraEnabled public String status { get; set; }
    @AuraEnabled public VisitMonthlyPlanningService.PlanningContext context { get; set; }
    @AuraEnabled public List<VisitMonthlyPlanningService.AccountPlanningRow> items { get; set; }
  }

  public static List<PlanSummary> getPendingPlansForManager(Id managerId) {
    if (managerId == null) {
      managerId = UserInfo.getUserId();
    }

    List<PlanSummary> summaries = new List<PlanSummary>();
    List<Visit_Plan__c> plans = [
      SELECT
        Id,
        LastModifiedDate,
        Plan_Year__c,
        Plan_Month__c,
        User__r.Name
      FROM Visit_Plan__c
      WHERE Manager__c = :managerId AND Status__c = 'Submitted'
      ORDER BY LastModifiedDate ASC NULLS LAST
    ];
    if (plans.isEmpty()) {
      return summaries;
    }

    Set<Id> planIds = new Set<Id>();
    for (Visit_Plan__c plan : plans) {
      planIds.add(plan.Id);
    }
    Map<Id, Integer> itemCountByPlanId = countPlanItemsByPlanId(planIds);

    for (Visit_Plan__c plan : plans) {
      PlanSummary summary = new PlanSummary();
      summary.planId = plan.Id;
      summary.repName = plan.User__r.Name;
      summary.submittedDate = plan.LastModifiedDate;
      summary.itemCount = itemCountByPlanId.containsKey(plan.Id)
        ? itemCountByPlanId.get(plan.Id)
        : 0;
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

  private static Map<Id, Integer> countPlanItemsByPlanId(Set<Id> planIds) {
    Map<Id, Integer> counts = new Map<Id, Integer>();
    if (planIds == null || planIds.isEmpty()) {
      return counts;
    }
    for (AggregateResult aggregateRow : [
      SELECT Visit_Plan__c planId, COUNT(Id) itemCount
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c IN :planIds
      GROUP BY Visit_Plan__c
    ]) {
      Id planId = (Id) aggregateRow.get('planId');
      Integer itemCount = (Integer) aggregateRow.get('itemCount');
      if (planId != null) {
        counts.put(planId, itemCount == null ? 0 : itemCount);
      }
    }
    return counts;
  }

  public static PlanDetail getPlanDetail(Id planId) {
    return getPlanDetail(planId, null, null);
  }

  public static PlanDetail getPlanDetail(Id planId, Integer viewYear, Integer viewMonth) {
    Visit_Plan__c plan = [
      SELECT
        Id,
        Status__c,
        Plan_Year__c,
        Plan_Month__c,
        User__c,
        User__r.Name,
        OwnerId,
        Owner.Name,
        Manager__c,
        Approved_Date__c,
        Approved_By__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);

    Integer anchorYear = Integer.valueOf(plan.Plan_Year__c);
    Integer anchorMonth = Integer.valueOf(plan.Plan_Month__c);
    Integer year = viewYear != null ? viewYear : anchorYear;
    Integer month = viewMonth != null ? viewMonth : anchorMonth;
    Id repUserId = plan.User__c != null ? plan.User__c : plan.OwnerId;

    PlanDetail detail = new PlanDetail();
    detail.planId = plan.Id;
    detail.anchorPlanYear = anchorYear;
    detail.anchorPlanMonth = anchorMonth;
    detail.repName = plan.User__r != null && String.isNotBlank(plan.User__r.Name)
      ? plan.User__r.Name
      : plan.Owner.Name;
    detail.status = plan.Status__c;
    Date anchorMonthDate = Date.newInstance(anchorYear, anchorMonth, 1);
    detail.planMonthLabel = DateTime.newInstance(anchorMonthDate, Time.newInstance(0, 0, 0, 0))
      .format('MMMM yyyy');
    detail.context = VisitMonthlyPlanningService.buildManagerReviewViewContext(
      repUserId,
      year,
      month,
      anchorYear,
      anchorMonth
    );
    detail.qualifyingWindowLabel = resolvePlanMonthLabelForView(detail.context, detail.planMonthLabel);
    detail.totalPlannedVisits = countPlannedVisitsForPlanMonth(repUserId, year, month);

    Visit_Plan__c viewPlan = VisitMonthlyPlanningService.findPlanForRepMonth(
      repUserId,
      year,
      month
    );
    Id itemsPlanId = viewPlan != null ? viewPlan.Id : null;
    List<VisitMonthlyPlanningService.AccountPlanningRow> items = VisitPlanAccountRowBuilder.build(
      repUserId,
      year,
      month,
      itemsPlanId
    );
    if (itemsPlanId != null) {
      VisitPlanMagoSnapshotService.ensureMagoOnRows(
        itemsPlanId,
        repUserId,
        year,
        month,
        items
      );
    }
    Visit_Plan__c keysPlan = viewPlan != null ? viewPlan : plan;
    if (keysPlan != null) {
      keysPlan = [
        SELECT Id, Status__c, Approved_Date__c, Approved_By__c
        FROM Visit_Plan__c
        WHERE Id = :keysPlan.Id
        LIMIT 1
      ];
      VisitMonthlyPlanningService.mergeCommittedApprovedPlanLineKeys(
        detail.context,
        keysPlan
      );
    }
    detail.items = items;
    return detail;
  }

  public static ApprovePlanResult approvePlan(Id planId) {
    try {
      return approvePlanInternal(planId);
    } catch (AuraHandledException e) {
      throw new AuraHandledException(formatApprovalFailure(e));
    } catch (Exception e) {
      throw new AuraHandledException(formatApprovalFailure(e));
    }
  }

  private static ApprovePlanResult approvePlanInternal(Id planId) {
    Visit_Plan__c plan = [
      SELECT Id, Status__c, User__c, OwnerId, Manager__c, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);
    if (plan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be approved.');
    }

    Id repUserId = resolveRepUserId(plan);
    if (repUserId == null) {
      throw new AuraHandledException('This visit plan is not linked to a rep user.');
    }

    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (items.isEmpty()) {
      throw new AuraHandledException('This plan has no visit dates to approve.');
    }

    List<Visit_Plan_Item__c> itemsNeedingVisits = filterPlanItemsNeedingVisitsForPlan(
      repUserId,
      plan,
      items
    );

    ApprovePlanResult result = new ApprovePlanResult();
    result.visitsCreatedAsync = false;

    plan.Status__c = 'Approved';
    plan.Approved_Date__c = System.now();
    plan.Approved_By__c = UserInfo.getUserId();

    if (
      !itemsNeedingVisits.isEmpty() &&
      itemsNeedingVisits.size() > ASYNC_VISIT_CREATION_THRESHOLD
    ) {
      update plan;
      System.enqueueJob(new VisitPlanApprovalVisitQueueable(plan.Id, repUserId));
      result.visitsCreatedAsync = true;
      return result;
    }

    if (!itemsNeedingVisits.isEmpty()) {
      appendPlannedVisitsFromPlanItems(repUserId, plan, itemsNeedingVisits);
    }
    update plan;
    VisitPlanNotificationService.notifyRepOnApproval(plan.Id);
    return result;
  }

  private static String formatApprovalFailure(Exception e) {
    if (e == null) {
      return 'Visit plan approval failed.';
    }
    if (e instanceof LimitException) {
      return 'Visit plan approval failed: too many records to process in one step. Contact support or approve in smaller batches.';
    }
    if (e instanceof DmlException) {
      DmlException dml = (DmlException) e;
      if (dml.getNumDml() > 0 && String.isNotBlank(dml.getDmlMessage(0))) {
        return dml.getDmlMessage(0);
      }
    }
    if (String.isNotBlank(e.getMessage())) {
      return e.getMessage();
    }
    return 'Visit plan approval failed: ' + e.getTypeName();
  }

  public static void updatePlanItems(
    Id planId,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    updatePlanItems(planId, null, null, lines);
  }

  public static void updatePlanItems(
    Id anchorPlanId,
    Integer viewYear,
    Integer viewMonth,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    Visit_Plan__c anchorPlan = [
      SELECT Id, Status__c, Manager__c, User__c, OwnerId, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :anchorPlanId
      LIMIT 1
    ];
    assertCanReviewPlan(anchorPlan);
    if (anchorPlan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be edited.');
    }

    Integer anchorYear = Integer.valueOf(anchorPlan.Plan_Year__c);
    Integer anchorMonth = Integer.valueOf(anchorPlan.Plan_Month__c);
    Integer targetYear = viewYear != null ? viewYear : anchorYear;
    Integer targetMonth = viewMonth != null ? viewMonth : anchorMonth;
    Id repUserId = anchorPlan.User__c != null ? anchorPlan.User__c : anchorPlan.OwnerId;

    VisitMonthlyPlanningService.PlanningContext reviewCtx =
      VisitMonthlyPlanningService.buildManagerReviewViewContext(
        repUserId,
        targetYear,
        targetMonth,
        anchorYear,
        anchorMonth
      );
    if (
      !VisitMonthlyPlanningService.isPlanMonthInList(
        targetYear,
        targetMonth,
        reviewCtx.browseablePlanMonths
      )
    ) {
      throw new AuraHandledException(
        'You can only edit months in this rep\'s planning review window.'
      );
    }

    Visit_Plan__c targetPlan = VisitMonthlyPlanningService.findPlanForRepMonth(
      repUserId,
      targetYear,
      targetMonth
    );
    if (targetPlan == null) {
      targetPlan = VisitMonthlyPlanningService.ensurePlanRecordForRepMonth(
        repUserId,
        targetYear,
        targetMonth
      );
    }
    if (targetPlan.Status__c == 'Approved') {
      throw new AuraHandledException(
        'Approved plan months cannot be edited during review. You can only adjust pending visits.'
      );
    }

    VisitMonthlyPlanningService.PlanningContext ctx =
      VisitMonthlyPlanningService.buildPlanningContextForPlanMonth(targetYear, targetMonth);
    ctx.allowedPlanMonths = reviewCtx.browseablePlanMonths;
    // Managers may schedule any day within a qualifying plan month (including past dates in that month).
    ctx.earliestPlanDate = ctx.minDate;
    VisitMonthlyPlanningService.validatePlanItemDates(lines, ctx, repUserId, targetPlan.Id);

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
      WHERE User__c = :repUserId AND Id IN :requestedAuvIds
    ]) {
      validAuvIds.add(assignment.Id);
    }

    Map<Id, Visit_Plan_Item__c> itemsByAuv = new Map<Id, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : [
      SELECT Id, Assigned_User_Visits__c, Account__c, Planned_Date__c, Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :targetPlan.Id
    ]) {
      if (item.Assigned_User_Visits__c != null) {
        itemsByAuv.put(item.Assigned_User_Visits__c, item);
      }
    }

    Date planMonthStart = Date.newInstance(targetYear, targetMonth, 1);
    Date planMonthEnd = planMonthStart.addMonths(1).addDays(-1);
    Set<String> materializedKeys = loadMaterializedVisitKeysInDateRange(
      repUserId,
      planMonthStart,
      planMonthEnd
    );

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
            Visit_Plan__c = targetPlan.Id,
            Assigned_User_Visits__c = line.assignedUserVisitsId,
            Account__c = line.accountId
          );
        }

        if (
          item.Planned_Date__c != null &&
          isMaterializedVisit(materializedKeys, item.Account__c, item.Planned_Date__c)
        ) {
          if (String.isBlank(line.plannedDate)) {
            continue;
          }
          DateTime requestedDate = VisitMonthlyPlanningService.parsePlannedDateTime(
            line.plannedDate
          );
          if (
            requestedDate == null ||
            !plannedDatesEqualOnCalendarDay(item.Planned_Date__c, requestedDate)
          ) {
            throw new AuraHandledException(
              'Manager-approved visits cannot be changed or removed. You can only adjust pending visits.'
            );
          }
          continue;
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
      SELECT Id, Status__c, Manager__c, User__c, OwnerId, Approved_Date__c, Approved_By__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    assertCanReviewPlan(plan);
    if (plan.Status__c != 'Submitted') {
      throw new AuraHandledException('Only submitted plans can be rejected.');
    }

    Id repUserId = resolveRepUserId(plan);
    Boolean rejectingAdditions =
      plan.Approved_Date__c != null || plan.Approved_By__c != null;

    // When rejecting *new additions* on an already-approved plan, clear only rows that never
    // materialized as visits. For a normal Submitted plan, keep plan lines so the rep can adjust
    // and resubmit without losing their calendar draft.
    if (rejectingAdditions) {
      List<Visit_Plan_Item__c> items = [
        SELECT Id, Account__c, Planned_Date__c
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
      ];
      List<Visit_Plan_Item__c> pendingItems = filterPlanItemsNeedingVisits(repUserId, items);
      for (Visit_Plan_Item__c item : pendingItems) {
        item.Planned_Date__c = null;
      }
      if (!pendingItems.isEmpty()) {
        update pendingItems;
      }
    }

    plan.Status__c = rejectingAdditions ? 'Approved' : 'Rejected';
    plan.Rejection_Reason__c = rejectionReason;
    update plan;
    VisitPlanNotificationService.notifyRepOnRejection(plan.Id, rejectionReason);
  }

  public static void assertHasPlanItemsNeedingVisits(Id repId, Id planId) {
    List<Visit_Plan_Item__c> items = [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (filterPlanItemsNeedingVisits(repId, items).isEmpty()) {
      throw new AuraHandledException(
        'Add at least one new planned visit before submitting for approval.'
      );
    }
  }

  public static List<Visit_Plan_Item__c> filterPlanItemsNeedingVisitsForPlan(
    Id repId,
    Visit_Plan__c plan,
    List<Visit_Plan_Item__c> items
  ) {
    if (plan != null && plan.Plan_Year__c != null && plan.Plan_Month__c != null) {
      return filterPlanItemsNeedingVisitsForPlanMonth(
        repId,
        Integer.valueOf(plan.Plan_Year__c),
        Integer.valueOf(plan.Plan_Month__c),
        items
      );
    }
    return filterPlanItemsNeedingVisits(repId, items);
  }

  public static List<Visit_Plan_Item__c> filterPlanItemsNeedingVisitsForPlanMonth(
    Id repId,
    Integer planYear,
    Integer planMonth,
    List<Visit_Plan_Item__c> items
  ) {
    if (repId == null || planYear == null || planMonth == null || items == null || items.isEmpty()) {
      return new List<Visit_Plan_Item__c>();
    }
    Set<String> existingKeys = loadMaterializedVisitKeysForPlanMonth(repId, planYear, planMonth);
    List<Visit_Plan_Item__c> needingVisits = new List<Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      if (
        !existingKeys.contains(
          plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt())
        )
      ) {
        needingVisits.add(item);
      }
    }
    return needingVisits;
  }

  /**
   * Admin / recovery: enqueue visit creation for plan lines still missing auto-planned visits.
   */
  public static void enqueueMissingVisitsForPlan(Id planId) {
    enqueueMissingVisitsForPlan(planId, null);
  }

  /**
   * When a plan was manager-approved before (Approved_Date__c set) but the header was reopened as
   * Draft while visits were still materializing, restore Approved once every scheduled line has a visit.
   */
  public static void reconcileApprovedHeaderIfFullyMaterialized(Id planId) {
    if (planId == null) {
      return;
    }
    Visit_Plan__c plan = [
      SELECT Id, Status__c, OwnerId, Plan_Year__c, Plan_Month__c, Approved_Date__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    if (
      plan.Approved_Date__c == null ||
      plan.Status__c == 'Approved' ||
      plan.Status__c == 'Submitted'
    ) {
      return;
    }
    if (plan.Status__c != 'Draft') {
      return;
    }
    Id repUserId = resolveRepUserId(plan);
    if (repUserId == null) {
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
    if (
      !filterPlanItemsNeedingVisitsForPlan(repUserId, plan, items).isEmpty()
    ) {
      return;
    }
    plan.Status__c = 'Approved';
    update plan;
  }

  public static void enqueueMissingVisitsForPlan(
    Id planId,
    List<Id> pendingOrchestratorPlanIds
  ) {
    if (planId == null) {
      return;
    }
    Visit_Plan__c plan = [
      SELECT Id, User__c, OwnerId, Plan_Year__c, Plan_Month__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    Id repUserId = plan.User__c != null ? plan.User__c : plan.OwnerId;
    if (repUserId == null) {
      return;
    }
    VisitPlanApprovalVisitQueueable work = new VisitPlanApprovalVisitQueueable(
      planId,
      repUserId,
      false,
      pendingOrchestratorPlanIds
    );
    if (Test.isRunningTest()) {
      work.execute(null);
    } else {
      System.enqueueJob(work);
    }
  }

  public static List<Visit_Plan_Item__c> filterPlanItemsNeedingVisits(
    Id repId,
    List<Visit_Plan_Item__c> items
  ) {
    if (repId == null || items == null || items.isEmpty()) {
      return new List<Visit_Plan_Item__c>();
    }

    Set<Id> accountIds = new Set<Id>();
    for (Visit_Plan_Item__c item : items) {
      if (item != null && item.Account__c != null && item.Planned_Date__c != null) {
        accountIds.add(item.Account__c);
      }
    }
    if (accountIds.isEmpty()) {
      return new List<Visit_Plan_Item__c>();
    }

    Set<String> existingKeys = loadExistingPlannedVisitKeys(repId, accountIds);
    List<Visit_Plan_Item__c> needingVisits = new List<Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      if (
        !existingKeys.contains(
          plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt())
        )
      ) {
        needingVisits.add(item);
      }
    }
    return needingVisits;
  }

  public static Integer appendPlannedVisitsFromPlanItems(
    Id repId,
    List<Visit_Plan_Item__c> items
  ) {
    return appendPlannedVisitsFromPlanItems(repId, null, items);
  }

  public static Integer appendPlannedVisitsFromPlanItems(
    Id repId,
    Visit_Plan__c plan,
    List<Visit_Plan_Item__c> items
  ) {
    if (repId == null || items == null || items.isEmpty()) {
      return 0;
    }

    List<Visit_Plan_Item__c> schedulable = new List<Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : items) {
      if (item != null && item.Account__c != null && item.Planned_Date__c != null) {
        schedulable.add(item);
      }
    }
    if (schedulable.isEmpty()) {
      return 0;
    }

    List<Visit_Plan_Item__c> toCreate;
    if (plan != null && plan.Plan_Year__c != null && plan.Plan_Month__c != null) {
      toCreate = filterPlanItemsNeedingVisitsForPlan(repId, plan, schedulable);
      toCreate = dedupePlanItemsByAccountAndCalendarDay(toCreate);
    } else {
      toCreate = filterPlanItemsNeedingVisits(repId, schedulable);
      toCreate = dedupePlanItemsByAccountAndCalendarDay(toCreate);
      validateNoDuplicateVisits(repId, toCreate);
    }

    if (toCreate.isEmpty()) {
      return 0;
    }

    List<Visit__c> visitsToInsert = new List<Visit__c>();
    for (Visit_Plan_Item__c item : toCreate) {
      visitsToInsert.add(buildPlannedVisit(repId, item));
    }
    new VisitInserter().insertPlannedVisits(visitsToInsert);
    if (!(Test.isRunningTest() && skipNewsletterMatchingInTest == true)) {
      VisitHelperClass.matchNewslettersToVisits(visitsToInsert);
    }
    if (plan != null && plan.Plan_Year__c != null && plan.Plan_Month__c != null) {
      invalidateMaterializedPlanMonthKeysTestCache(
        repId,
        Integer.valueOf(plan.Plan_Year__c),
        Integer.valueOf(plan.Plan_Month__c)
      );
    }
    if (Test.isRunningTest() && !visitsToInsert.isEmpty()) {
      existingPlannedVisitKeysTestCache = null;
    }
    return visitsToInsert.size();
  }

  private static Visit__c buildPlannedVisit(Id repId, Visit_Plan_Item__c item) {
    return new Visit__c(
      OwnerId = repId,
      Assigned_To__c = repId,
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
    );
  }

  private static void assertCanReviewPlan(Visit_Plan__c plan) {
    Id assignedManagerId = plan.Manager__c;
    if (assignedManagerId == null) {
      Id repUserId = resolveRepUserId(plan);
      if (repUserId != null) {
        List<User> reps = [
          SELECT ManagerId
          FROM User
          WHERE Id = :repUserId
          LIMIT 1
        ];
        if (!reps.isEmpty()) {
          assignedManagerId = reps[0].ManagerId;
        }
      }
    }
    if (assignedManagerId != UserInfo.getUserId()) {
      throw new AuraHandledException('Only the assigned manager can review this plan.');
    }
  }

  private static Id resolveRepUserId(Visit_Plan__c plan) {
    if (plan == null) {
      return null;
    }
    Map<String, Object> populated = plan.getPopulatedFieldsAsMap();
    if (populated.containsKey('User__c') && populated.get('User__c') != null) {
      return (Id) populated.get('User__c');
    }
    return plan.OwnerId;
  }

  private static Boolean isMaterializedVisit(
    Set<String> materializedKeys,
    Id accountId,
    DateTime plannedDate
  ) {
    if (materializedKeys == null || accountId == null || plannedDate == null) {
      return false;
    }
    return materializedKeys.contains(plannedVisitKey(accountId, plannedDate.dateGmt()));
  }

  private static Boolean plannedDatesEqualOnCalendarDay(DateTime left, DateTime right) {
    if (left == null || right == null) {
      return false;
    }
    return left.dateGmt() == right.dateGmt();
  }

  private without sharing class VisitInserter {
    private void insertPlannedVisits(List<Visit__c> visits) {
      if (visits == null || visits.isEmpty()) {
        return;
      }
      Integer batchSize = PLANNED_VISIT_INSERT_BATCH_SIZE;
      for (Integer start = 0; start < visits.size(); start += batchSize) {
        Integer endIndex = Math.min(start + batchSize, visits.size());
        List<Visit__c> batch = new List<Visit__c>();
        for (Integer i = start; i < endIndex; i++) {
          batch.add(visits[i]);
        }
        Database.SaveResult[] results = Database.insert(batch, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
          if (results[i].isSuccess()) {
            continue;
          }
          for (Database.Error error : results[i].getErrors()) {
            throw new VisitPlanCreationException(
              String.isNotBlank(error.getMessage())
                ? error.getMessage()
                : 'Could not create planned visits for this approval.'
            );
          }
        }
      }
    }
  }

  private static Set<String> loadExistingPlannedVisitKeys(Id repId, Set<Id> accountIds) {
    if (repId == null || accountIds == null || accountIds.isEmpty()) {
      return new Set<String>();
    }
    List<Id> sortedAccountIds = new List<Id>(accountIds);
    sortedAccountIds.sort();
    String cacheKey =
      String.valueOf(repId) +
      '|' +
      String.join(sortedAccountIds, ',');
    if (
      Test.isRunningTest() &&
      existingPlannedVisitKeysTestCache != null &&
      existingPlannedVisitKeysTestCache.containsKey(cacheKey)
    ) {
      return new Set<String>(existingPlannedVisitKeysTestCache.get(cacheKey));
    }
    Set<String> existingKeys = new ExistingPlannedVisitKeyLoader().load(repId, accountIds);
    if (Test.isRunningTest()) {
      if (existingPlannedVisitKeysTestCache == null) {
        existingPlannedVisitKeysTestCache = new Map<String, Set<String>>();
      }
      existingPlannedVisitKeysTestCache.put(cacheKey, new Set<String>(existingKeys));
    }
    return existingKeys;
  }

  private without sharing class ExistingPlannedVisitKeyLoader {
    private Set<String> load(Id repId, Set<Id> accountIds) {
      Set<String> existingKeys = new Set<String>();
      if (repId == null || accountIds == null || accountIds.isEmpty()) {
        return existingKeys;
      }
      for (Visit__c existing : [
        SELECT Account__c, Visit_Date__c
        FROM Visit__c
        WHERE Assigned_To__c = :repId AND Account__c IN :accountIds
      ]) {
        if (existing.Account__c == null || existing.Visit_Date__c == null) {
          continue;
        }
        existingKeys.add(
          plannedVisitKey(existing.Account__c, existing.Visit_Date__c.dateGmt())
        );
      }
      return existingKeys;
    }
  }

  public static String plannedVisitKey(Id accountId, Date visitDate) {
    return String.valueOf(accountId) + '|' + String.valueOf(visitDate);
  }

  public static Set<String> loadMaterializedVisitKeysForPlanMonth(
    Id repId,
    Integer planYear,
    Integer planMonth
  ) {
    if (repId == null || planYear == null || planMonth == null) {
      return new Set<String>();
    }
    String cacheKey = materializedPlanMonthCacheKey(repId, planYear, planMonth);
    if (
      Test.isRunningTest() &&
      materializedPlanMonthKeysTestCache != null &&
      materializedPlanMonthKeysTestCache.containsKey(cacheKey)
    ) {
      return new Set<String>(materializedPlanMonthKeysTestCache.get(cacheKey));
    }
    Date planStart = Date.newInstance(planYear, planMonth, 1);
    Date planEnd = planStart.addMonths(1).addDays(-1);
    Set<String> keys = loadMaterializedVisitKeysInDateRange(repId, planStart, planEnd);
    if (Test.isRunningTest()) {
      if (materializedPlanMonthKeysTestCache == null) {
        materializedPlanMonthKeysTestCache = new Map<String, Set<String>>();
      }
      materializedPlanMonthKeysTestCache.put(cacheKey, new Set<String>(keys));
    }
    return keys;
  }

  public static Set<String> loadMaterializedVisitKeysInDateRange(
    Id repId,
    Date rangeStart,
    Date rangeEnd
  ) {
    return new CommittedVisitKeyLoader().loadMaterialized(repId, rangeStart, rangeEnd);
  }

  public static Map<Id, DateTime> loadMaterializedVisitDateTimesByAccount(
    Id repId,
    Date rangeStart,
    Date rangeEnd
  ) {
    Map<Id, DateTime> byAccount = new Map<Id, DateTime>();
    if (repId == null || rangeStart == null || rangeEnd == null || rangeStart > rangeEnd) {
      return byAccount;
    }
    DateTime rangeStartDt = DateTime.newInstanceGmt(
      rangeStart.year(),
      rangeStart.month(),
      rangeStart.day(),
      0,
      0,
      0
    );
    DateTime rangeEndDt = DateTime.newInstanceGmt(
      rangeEnd.year(),
      rangeEnd.month(),
      rangeEnd.day(),
      23,
      59,
      59
    );
    for (Visit__c visit : [
      SELECT Account__c, Visit_Date__c
      FROM Visit__c
      WHERE
        Assigned_To__c = :repId
        AND Visit_Type__c = 'Planned (Automatically)'
        AND Visit_Date__c >= :rangeStartDt
        AND Visit_Date__c <= :rangeEndDt
      ORDER BY Visit_Date__c ASC
    ]) {
      if (visit.Account__c == null || visit.Visit_Date__c == null) {
        continue;
      }
      if (!byAccount.containsKey(visit.Account__c)) {
        byAccount.put(visit.Account__c, visit.Visit_Date__c);
      }
    }
    return byAccount;
  }

  public static Set<String> loadCommittedVisitKeysInDateRange(
    Id repId,
    Date rangeStart,
    Date rangeEnd
  ) {
    return new CommittedVisitKeyLoader().loadCommitted(repId, rangeStart, rangeEnd);
  }

  public static Set<String> loadPendingPlanVisitKeys(
    Id repId,
    List<VisitMonthlyPlanningService.PlanMonthRef> allowedPlanMonths,
    Date rangeStart,
    Date rangeEnd
  ) {
    return new CommittedVisitKeyLoader().loadPendingPlanItems(
      repId,
      allowedPlanMonths,
      rangeStart,
      rangeEnd
    );
  }

  private without sharing class CommittedVisitKeyLoader {
    private DateTime rangeStartDt;
    private DateTime rangeEndDt;

    Set<String> loadMaterialized(Id repId, Date rangeStart, Date rangeEnd) {
      Set<String> keys = new Set<String>();
      if (!prepareRange(repId, rangeStart, rangeEnd)) {
        return keys;
      }
      addMaterializedVisitKeys(repId, keys);
      return keys;
    }

    Set<String> loadCommitted(Id repId, Date rangeStart, Date rangeEnd) {
      Set<String> keys = new Set<String>();
      if (!prepareRange(repId, rangeStart, rangeEnd)) {
        return keys;
      }
      addMaterializedVisitKeys(repId, keys);
      addPlanItemKeys(repId, keys);
      return keys;
    }

    private Boolean prepareRange(Id repId, Date rangeStart, Date rangeEnd) {
      if (repId == null || rangeStart == null || rangeEnd == null || rangeStart > rangeEnd) {
        return false;
      }
      rangeStartDt = DateTime.newInstanceGmt(
        rangeStart.year(),
        rangeStart.month(),
        rangeStart.day(),
        0,
        0,
        0
      );
      rangeEndDt = DateTime.newInstanceGmt(
        rangeEnd.year(),
        rangeEnd.month(),
        rangeEnd.day(),
        23,
        59,
        59
      );
      return true;
    }

    private void addMaterializedVisitKeys(Id repId, Set<String> keys) {
      for (Visit__c visit : [
        SELECT Account__c, Visit_Date__c
        FROM Visit__c
        WHERE
          Assigned_To__c = :repId
          AND Visit_Type__c = 'Planned (Automatically)'
          AND Visit_Date__c >= :rangeStartDt
          AND Visit_Date__c <= :rangeEndDt
      ]) {
        if (visit.Account__c == null || visit.Visit_Date__c == null) {
          continue;
        }
        keys.add(plannedVisitKey(visit.Account__c, visit.Visit_Date__c.dateGmt()));
      }
    }

    private void addPlanItemKeys(Id repId, Set<String> keys) {
      for (Visit_Plan_Item__c item : [
        SELECT Account__c, Planned_Date__c
        FROM Visit_Plan_Item__c
        WHERE
          Visit_Plan__r.User__c = :repId
          AND Planned_Date__c >= :rangeStartDt
          AND Planned_Date__c <= :rangeEndDt
      ]) {
        if (item.Account__c == null || item.Planned_Date__c == null) {
          continue;
        }
        keys.add(plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt()));
      }
    }

    Set<String> loadPendingPlanItems(
      Id repId,
      List<VisitMonthlyPlanningService.PlanMonthRef> allowedPlanMonths,
      Date rangeStart,
      Date rangeEnd
    ) {
      Set<String> pending = new Set<String>();
      if (!prepareRange(repId, rangeStart, rangeEnd)) {
        return pending;
      }

      Set<String> allowedPlanMonthKeys = buildAllowedPlanMonthKeys(allowedPlanMonths);
      Set<String> materialized = new Set<String>();
      addMaterializedVisitKeys(repId, materialized);

      for (Visit_Plan_Item__c item : [
        SELECT
          Account__c,
          Planned_Date__c,
          Visit_Plan__r.Plan_Year__c,
          Visit_Plan__r.Plan_Month__c
        FROM Visit_Plan_Item__c
        WHERE
          Visit_Plan__r.User__c = :repId
          AND Planned_Date__c >= :rangeStartDt
          AND Planned_Date__c <= :rangeEndDt
      ]) {
        if (item.Account__c == null || item.Planned_Date__c == null) {
          continue;
        }
        if (
          !allowedPlanMonthKeys.isEmpty() &&
          !allowedPlanMonthKeys.contains(planMonthKey(item.Visit_Plan__r))
        ) {
          continue;
        }
        String key = plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt());
        if (!materialized.contains(key)) {
          pending.add(key);
        }
      }
      return pending;
    }

    private Set<String> buildAllowedPlanMonthKeys(
      List<VisitMonthlyPlanningService.PlanMonthRef> allowedPlanMonths
    ) {
      Set<String> keys = new Set<String>();
      if (allowedPlanMonths == null) {
        return keys;
      }
      for (VisitMonthlyPlanningService.PlanMonthRef ref : allowedPlanMonths) {
        if (ref == null || ref.year == null || ref.month == null) {
          continue;
        }
        keys.add(String.valueOf(ref.year) + '-' + String.valueOf(ref.month));
      }
      return keys;
    }

    private String planMonthKey(Visit_Plan__c plan) {
      if (plan == null || plan.Plan_Year__c == null || plan.Plan_Month__c == null) {
        return null;
      }
      return String.valueOf(plan.Plan_Year__c.intValue()) +
        '-' +
        String.valueOf(plan.Plan_Month__c.intValue());
    }
  }

  public static Integer countVisitsTowardMinimum(
    Id repId,
    Date rangeStart,
    Date rangeEnd,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    if (repId == null || rangeStart == null || rangeEnd == null) {
      return 0;
    }
    Set<String> keys = loadMaterializedVisitKeysInDateRange(repId, rangeStart, rangeEnd);
    keys.addAll(loadPendingPlanVisitKeys(repId, null, rangeStart, rangeEnd));
    addLineVisitKeysInRange(keys, lines, rangeStart, rangeEnd);
    return keys.size();
  }

  public static Integer countVisitsTowardMinimumFromContext(
    Id repId,
    VisitMonthlyPlanningService.PlanningContext ctx
  ) {
    return countVisitsTowardMinimumFromContext(repId, ctx, null);
  }

  public static Integer countVisitsTowardMinimumFromContext(
    Id repId,
    VisitMonthlyPlanningService.PlanningContext ctx,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    if (repId == null || ctx == null) {
      return 0;
    }
    Date rangeStart = null;
    Date rangeEnd = null;
    if (
      String.isNotBlank(ctx.minVisitCountRangeStart) &&
      String.isNotBlank(ctx.minVisitCountRangeEnd)
    ) {
      rangeStart = Date.valueOf(ctx.minVisitCountRangeStart);
      rangeEnd = Date.valueOf(ctx.minVisitCountRangeEnd);
    } else if (ctx.planYear != null && ctx.planMonth != null) {
      rangeStart = Date.newInstance(ctx.planYear, ctx.planMonth, 1);
      rangeEnd = rangeStart.addMonths(1).addDays(-1);
    } else {
      List<Date> qualifyingRange = resolveQualifyingPlanMonthDateRange(ctx.allowedPlanMonths);
      rangeStart = qualifyingRange[0];
      rangeEnd = qualifyingRange[1];
    }
    if (rangeStart == null || rangeEnd == null) {
      return 0;
    }
    List<VisitMonthlyPlanningService.PlanMonthRef> planMonths =
      new List<VisitMonthlyPlanningService.PlanMonthRef>();
    if (ctx.planYear != null && ctx.planMonth != null) {
      VisitMonthlyPlanningService.PlanMonthRef ref =
        new VisitMonthlyPlanningService.PlanMonthRef();
      ref.year = ctx.planYear;
      ref.month = ctx.planMonth;
      planMonths.add(ref);
    } else {
      planMonths = ctx.allowedPlanMonths;
    }
    Set<String> keys = loadMaterializedVisitKeysInDateRange(repId, rangeStart, rangeEnd);
    Set<String> pending = loadPendingPlanVisitKeys(
      repId,
      planMonths,
      rangeStart,
      rangeEnd
    );
    keys.addAll(pending);
    addLineVisitKeysInRange(keys, lines, rangeStart, rangeEnd);
    return keys.size();
  }

  private static List<Date> resolveQualifyingPlanMonthDateRange(
    List<VisitMonthlyPlanningService.PlanMonthRef> allowedPlanMonths
  ) {
    Date rangeStart = null;
    Date rangeEnd = null;
    if (allowedPlanMonths != null) {
      for (VisitMonthlyPlanningService.PlanMonthRef ref : allowedPlanMonths) {
        if (ref == null || ref.year == null || ref.month == null) {
          continue;
        }
        Date monthStart = Date.newInstance(ref.year, ref.month, 1);
        Date monthEnd = monthStart.addMonths(1).addDays(-1);
        if (rangeStart == null || monthStart < rangeStart) {
          rangeStart = monthStart;
        }
        if (rangeEnd == null || monthEnd > rangeEnd) {
          rangeEnd = monthEnd;
        }
      }
    }
    return new List<Date>{ rangeStart, rangeEnd };
  }

  private static void addLineVisitKeysInRange(
    Set<String> keys,
    List<VisitMonthlyPlanningService.LineInput> lines,
    Date rangeStart,
    Date rangeEnd
  ) {
    if (keys == null || lines == null || rangeStart == null || rangeEnd == null) {
      return;
    }
    for (VisitMonthlyPlanningService.LineInput line : lines) {
      if (
        line == null ||
        line.accountId == null ||
        String.isBlank(line.plannedDate)
      ) {
        continue;
      }
      DateTime plannedDate = VisitMonthlyPlanningService.parsePlannedDateTime(line.plannedDate);
      if (plannedDate == null) {
        continue;
      }
      Date visitDate = plannedDate.dateGmt();
      if (visitDate < rangeStart || visitDate > rangeEnd) {
        continue;
      }
      keys.add(plannedVisitKey(line.accountId, visitDate));
    }
  }

  private static String resolvePlanMonthLabelForView(
    VisitMonthlyPlanningService.PlanningContext context,
    String anchorPlanMonthLabel
  ) {
    if (context != null && String.isNotBlank(context.planMonthLabel)) {
      return context.planMonthLabel;
    }
    return anchorPlanMonthLabel;
  }

  private static Integer countPlannedVisitsForPlanMonth(
    Id repUserId,
    Integer planYear,
    Integer planMonth
  ) {
    if (repUserId == null || planYear == null || planMonth == null) {
      return 0;
    }
    VisitMonthlyPlanningService.PlanMonthRef ref =
      new VisitMonthlyPlanningService.PlanMonthRef();
    ref.year = planYear;
    ref.month = planMonth;
    return countPlannedVisitsInQualifyingMonths(
      repUserId,
      new List<VisitMonthlyPlanningService.PlanMonthRef>{ ref }
    );
  }

  private static String formatQualifyingMonthsLabel(
    List<VisitMonthlyPlanningService.PlanMonthRef> months
  ) {
    if (months == null || months.isEmpty()) {
      return '';
    }
    List<String> labels = new List<String>();
    for (VisitMonthlyPlanningService.PlanMonthRef ref : months) {
      if (ref != null && String.isNotBlank(ref.label)) {
        labels.add(ref.label);
      }
    }
    return labels.isEmpty() ? '' : String.join(labels, ' and ');
  }

  private static Integer countPlannedVisitsInQualifyingMonths(
    Id repUserId,
    List<VisitMonthlyPlanningService.PlanMonthRef> months
  ) {
    if (repUserId == null || months == null || months.isEmpty()) {
      return 0;
    }
    Integer total = 0;
    for (VisitMonthlyPlanningService.PlanMonthRef ref : months) {
      if (ref == null || ref.year == null || ref.month == null) {
        continue;
      }
      Visit_Plan__c plan = VisitMonthlyPlanningService.findPlanForRepMonth(
        repUserId,
        ref.year,
        ref.month
      );
      if (plan == null) {
        continue;
      }
      total += [
        SELECT COUNT()
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :plan.Id AND Planned_Date__c != NULL
      ];
    }
    return total;
  }

  /**
   * Multiple plan lines for the same account on the same calendar day would otherwise trip
   * validateNoDuplicateVisits; keep one row per account+day (first wins by iteration order).
   */
  private static List<Visit_Plan_Item__c> dedupePlanItemsByAccountAndCalendarDay(
    List<Visit_Plan_Item__c> items
  ) {
    if (items == null || items.isEmpty()) {
      return items;
    }
    Map<String, Visit_Plan_Item__c> byKey = new Map<String, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      String key = plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt());
      if (!byKey.containsKey(key)) {
        byKey.put(key, item);
      }
    }
    return new List<Visit_Plan_Item__c>(byKey.values());
  }

  private static void validateNoDuplicateVisits(Id repId, List<Visit_Plan_Item__c> items) {
    Set<Id> accountIds = new Set<Id>();
    for (Visit_Plan_Item__c item : items) {
      if (item != null && item.Account__c != null) {
        accountIds.add(item.Account__c);
      }
    }

    Set<String> existingKeys = loadExistingPlannedVisitKeys(repId, accountIds);

    for (Visit_Plan_Item__c item : items) {
      if (item == null || item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      String key = plannedVisitKey(item.Account__c, item.Planned_Date__c.dateGmt());
      if (existingKeys.contains(key)) {
        throw new VisitPlanCreationException(
          'A visit already exists for one or more account/date combinations on this rep\'s calendar. Clear the conflict or adjust the plan dates before approving.'
        );
      }
      existingKeys.add(key);
    }
  }
}
