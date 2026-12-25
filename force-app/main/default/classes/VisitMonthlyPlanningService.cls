/**
 * Core business logic for monthly visit planning.
 */
public with sharing class VisitMonthlyPlanningService {

  @TestVisible
  private static Date referenceDateOverride;

  @TestVisible
  private static Boolean planningWindowBypassOverride;

  @TestVisible
  private static Integer planningWindowStartOverride;

  @TestVisible
  private static Integer planningWindowEndOverride;

  @TestVisible
  private static Decimal dailyActivitiesTestDefault;

  @TestVisible
  private static Integer minVisitsRequiredTestOverride;

  @TestVisible
  private static Map<Id, Map<Id, List<Visit_Plan_Item__c>>> planItemsListsByAuvCache;

  private static final Integer DEFAULT_WINDOW_START_DAY = 23;
  private static final Integer DEFAULT_WINDOW_END_DAY = 7;

  public static void setReferenceDateForTest(Date value) {
    referenceDateOverride = value;
  }

  public static void setPlanningWindowBypassForTest(Boolean value) {
    planningWindowBypassOverride = value;
  }

  public static void setPlanningWindowDaysForTest(Integer startDay, Integer endDay) {
    planningWindowStartOverride = startDay;
    planningWindowEndOverride = endDay;
  }

  public static void setDailyActivitiesTestDefault(Decimal value) {
    dailyActivitiesTestDefault = value;
  }

  public static void setMinVisitsRequiredForTest(Integer value) {
    minVisitsRequiredTestOverride = value;
  }

  @TestVisible
  public static void resetTestState() {
    referenceDateOverride = null;
    planningWindowBypassOverride = null;
    planningWindowStartOverride = null;
    planningWindowEndOverride = null;
    dailyActivitiesTestDefault = null;
    minVisitsRequiredTestOverride = null;
    planItemsListsByAuvCache = null;
    VisitPlanRepOffDaysService.clearTestCaches();
    VisitPlanApprovalService.clearMaterializedPlanMonthKeysTestCache();
  }

  private class PlanningWindowSettings {
    public Integer startDay { get; set; }
    public Integer endDay { get; set; }
    public Boolean wrapsMonth { get; set; }
    public String label { get; set; }
  }

  private class PlanningWindowRange {
    public Date startDate { get; set; }
    public Date endDate { get; set; }
  }

  private static Date getReferenceDate() {
    return referenceDateOverride != null ? referenceDateOverride : Date.today();
  }

  public class PlanMonthRef {
    @AuraEnabled public Integer year { get; set; }
    @AuraEnabled public Integer month { get; set; }
    @AuraEnabled public String label { get; set; }
  }

  public class PlanningContext {
    @AuraEnabled public Boolean windowOpen { get; set; }
    @AuraEnabled public Integer planYear { get; set; }
    @AuraEnabled public Integer planMonth { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public String minDate { get; set; }
    @AuraEnabled public String maxDate { get; set; }
    @AuraEnabled public String earliestPlanDate { get; set; }
    @AuraEnabled public String nextWindowOpenDate { get; set; }
    @AuraEnabled public Boolean canEdit { get; set; }
    @AuraEnabled public Boolean addOnly { get; set; }
    @AuraEnabled public Boolean windowBypassEnabled { get; set; }
    @AuraEnabled public Boolean isActivePlanningMonth { get; set; }
    @AuraEnabled public Integer windowStartDay { get; set; }
    @AuraEnabled public Integer windowEndDay { get; set; }
    @AuraEnabled public String windowLabel { get; set; }
    @AuraEnabled public List<PlanMonthRef> allowedPlanMonths { get; set; }
    @AuraEnabled public List<PlanMonthRef> editablePlanMonths { get; set; }
    @AuraEnabled public List<PlanMonthRef> browseablePlanMonths { get; set; }
    @AuraEnabled public List<String> repOffDates { get; set; }
    @AuraEnabled public Decimal dailyActivities { get; set; }
    @AuraEnabled public Integer planningWorkingDaysRemaining { get; set; }
    @AuraEnabled public Integer minVisitsRequired { get; set; }
    @AuraEnabled public Integer materializedVisitCount { get; set; }
    @AuraEnabled public List<String> materializedVisitKeys { get; set; }
    @AuraEnabled public List<String> pendingPlanVisitKeys { get; set; }
    @AuraEnabled public String minVisitCountRangeStart { get; set; }
    @AuraEnabled public String minVisitCountRangeEnd { get; set; }
    @AuraEnabled public Boolean allowMultipleVisitsPerAccount { get; set; }
  }

  public class AccountPlanningRow {
    @AuraEnabled public Id assignedUserVisitsId { get; set; }
    @AuraEnabled public Id accountId { get; set; }
    @AuraEnabled public String externalIdClean { get; set; }
    @AuraEnabled public String externalId { get; set; }
    @AuraEnabled public String accountName { get; set; }
    @AuraEnabled public String region { get; set; }
    @AuraEnabled public String area { get; set; }
    @AuraEnabled public String specialty { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public String accountType { get; set; }
    @AuraEnabled public String shippingStreet { get; set; }
    @AuraEnabled public String externalIdCleanRegion { get; set; }
    @AuraEnabled public Decimal priorityGrowth { get; set; }
    @AuraEnabled public String magoDisplayLabel { get; set; }
    @AuraEnabled public VisitPlanMagoService.MagoGrowth mago { get; set; }
    @AuraEnabled public String plannedDate { get; set; }
    @AuraEnabled public Id planItemId { get; set; }
    @AuraEnabled public List<String> additionalPlannedDates { get; set; }
    @AuraEnabled public List<Id> additionalPlanItemIds { get; set; }
  }

  public class PlanningDataResult {
    @AuraEnabled public PlanningContext context { get; set; }
    @AuraEnabled public Id planId { get; set; }
    @AuraEnabled public String planStatus { get; set; }
    @AuraEnabled public String userCompany { get; set; }
    @AuraEnabled public List<AccountPlanningRow> accounts { get; set; }
    @AuraEnabled public Boolean showMokhtabar { get; set; }
    @AuraEnabled public Boolean showAlborg { get; set; }
    @AuraEnabled public Boolean showBorgscan { get; set; }
  }

  public class LineInput {
    @AuraEnabled public Id assignedUserVisitsId { get; set; }
    @AuraEnabled public Id accountId { get; set; }
    @AuraEnabled public String accountName { get; set; }
    @AuraEnabled public String externalIdClean { get; set; }
    @AuraEnabled public String plannedDate { get; set; }
    @AuraEnabled public Id planItemId { get; set; }
    @AuraEnabled public Decimal priorityGrowth { get; set; }
  }

  public static PlanningContext buildPlanningContext(Date referenceDate) {
    Date today = referenceDate == null ? Date.today() : referenceDate;
    Integer day = today.day();
    Boolean bypassWindow = isPlanningWindowBypassEnabled();
    PlanningWindowSettings window = getPlanningWindowSettings();
    PlanningContext ctx = new PlanningContext();
    ctx.windowBypassEnabled = bypassWindow;
    ctx.windowStartDay = window.startDay;
    ctx.windowEndDay = window.endDay;
    ctx.windowLabel = window.label;
    ctx.windowOpen = bypassWindow || isPlanningWindowOpen(day, window);

    Date planMonthStart = resolveDefaultPlanMonthStart(today, window);

    if (planMonthStart != null) {
      ctx.planYear = planMonthStart.year();
      ctx.planMonth = planMonthStart.month();
      ctx.planMonthLabel = DateTime.newInstance(planMonthStart, Time.newInstance(0, 0, 0, 0))
        .format('MMMM yyyy');
      ctx.minDate = formatIsoDate(planMonthStart);
      ctx.maxDate = formatIsoDate(planMonthStart.addMonths(1).addDays(-1));
    }

    ctx.earliestPlanDate = formatRepSchedulingEarliestDate(today, ctx.planYear, ctx.planMonth);
    ctx.nextWindowOpenDate = formatIsoDate(computeNextWindowOpen(today, window));
    ctx.allowedPlanMonths = resolveAllowedPlanMonths(today, window);
    ctx.editablePlanMonths = resolveEditablePlanMonths(today, window);
    ctx.canEdit = ctx.windowOpen;
    return ctx;
  }

  public static PlanningContext buildManagerReviewViewContext(
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    return buildManagerReviewViewContext(repUserId, viewYear, viewMonth, null, null);
  }

  public static PlanningContext buildManagerReviewViewContext(
    Id repUserId,
    Integer viewYear,
    Integer viewMonth,
    Integer anchorPlanYear,
    Integer anchorPlanMonth
  ) {
    PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
    List<PlanMonthRef> qualifyingMonths = resolveManagerQualifyingPlanMonths(
      repUserId,
      anchorPlanYear,
      anchorPlanMonth,
      windowCtx
    );

    PlanningContext viewCtx = buildPlanningContextForPlanMonth(viewYear, viewMonth);
    applyWindowContext(viewCtx, windowCtx);
    // Managers may place visits on any calendar day in the viewed plan month (read/write UX).
    viewCtx.earliestPlanDate = viewCtx.minDate;
    viewCtx.allowedPlanMonths = qualifyingMonths;
    viewCtx.browseablePlanMonths = qualifyingMonths;
    viewCtx.isActivePlanningMonth = isAllowedPlanMonth(
      viewYear,
      viewMonth,
      qualifyingMonths
    );
    viewCtx.canEdit = false;
    if (repUserId != null) {
      VisitPlanRepOffDaysService.applyToPlanningContext(viewCtx, repUserId);
      if (viewYear != null && viewMonth != null) {
        Date monthStart = Date.newInstance(viewYear, viewMonth, 1);
        Date monthEnd = monthStart.addMonths(1).addDays(-1);
        applyMaterializedVisitCounts(viewCtx, repUserId, monthStart, monthEnd);
        applyPendingPlanVisitCounts(viewCtx, repUserId, monthStart, monthEnd);
      }
    }
    return viewCtx;
  }

  public static Visit_Plan__c findPlanForRepMonth(
    Id userId,
    Integer planYear,
    Integer planMonth
  ) {
    return findExistingPlan(userId, planYear, planMonth);
  }

  public static Visit_Plan__c ensurePlanRecordForRepMonth(
    Id userId,
    Integer planYear,
    Integer planMonth
  ) {
    return findOrCreateDraftPlan(userId, planYear, planMonth);
  }

  public static Boolean isPlanMonthInList(
    Integer planYear,
    Integer planMonth,
    List<PlanMonthRef> months
  ) {
    return isAllowedPlanMonth(planYear, planMonth, months);
  }

  public static PlanningContext buildPlanningContextForPlanMonth(
    Integer year,
    Integer month
  ) {
    PlanningContext ctx = new PlanningContext();
    Date planMonthStart = Date.newInstance(year, month, 1);
    ctx.planYear = year;
    ctx.planMonth = month;
    ctx.planMonthLabel = DateTime.newInstance(planMonthStart, Time.newInstance(0, 0, 0, 0))
      .format('MMMM yyyy');
    ctx.minDate = formatIsoDate(planMonthStart);
    ctx.maxDate = formatIsoDate(planMonthStart.addMonths(1).addDays(-1));
    ctx.earliestPlanDate = formatRepSchedulingEarliestDate(getReferenceDate(), year, month);
    ctx.canEdit = true;
    return ctx;
  }

  public static void validatePlanItemDates(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId
  ) {
    validateDatesInPlanMonth(
      lines,
      ctx,
      repUserId,
      null,
      shouldSkipMaterializedRescheduleCheck(false, repUserId)
    );
  }

  public static void validatePlanItemDates(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId,
    Id planId
  ) {
    validateDatesInPlanMonth(
      lines,
      ctx,
      repUserId,
      planId,
      shouldSkipMaterializedRescheduleCheck(false, repUserId)
    );
  }

  public static void validatePlanItemDates(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId,
    Id planId,
    Boolean addOnlyPlanMode
  ) {
    validateDatesInPlanMonth(
      lines,
      ctx,
      repUserId,
      planId,
      shouldSkipMaterializedRescheduleCheck(addOnlyPlanMode, repUserId)
    );
  }

  @TestVisible
  private static Boolean shouldSkipMaterializedRescheduleCheck(
    Boolean addOnlyPlanMode,
    Id repUserId
  ) {
    if (addOnlyPlanMode == true) {
      return true;
    }
    return VisitPlanRepOffDaysService.allowsMultipleVisitsPerAccount(repUserId);
  }

  public static PlanningDataResult loadPlanningData(Id userId) {
    return loadPlanningData(userId, null, null);
  }

  public static PlanningDataResult loadPlanningData(
    Id userId,
    Integer planYear,
    Integer planMonth
  ) {
    if (userId == null) {
      userId = UserInfo.getUserId();
    }

    PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
    Integer viewYear = planYear != null ? planYear : windowCtx.planYear;
    Integer viewMonth = planMonth != null ? planMonth : windowCtx.planMonth;

    PlanningDataResult result = new PlanningDataResult();
    result.accounts = new List<AccountPlanningRow>();

    windowCtx.browseablePlanMonths = resolveBrowseablePlanMonths(
      userId,
      windowCtx.allowedPlanMonths
    );

    if (viewYear == null || viewMonth == null) {
      result.context = windowCtx;
      return result;
    }

    PlanningContext viewCtx = buildPlanningContextForPlanMonth(viewYear, viewMonth);
    applyWindowContext(viewCtx, windowCtx);
    viewCtx.browseablePlanMonths = windowCtx.browseablePlanMonths;
    viewCtx.isActivePlanningMonth = isAllowedPlanMonth(
      viewYear,
      viewMonth,
      windowCtx.editablePlanMonths
    );
    VisitPlanRepOffDaysService.applyToPlanningContext(viewCtx, userId);
    applyMinimumVisitRequirements(viewCtx, userId, viewYear, viewMonth);
    viewCtx.allowMultipleVisitsPerAccount = VisitPlanRepOffDaysService.allowsMultipleVisitsPerAccount(
      userId
    );
    result.context = viewCtx;

    User rep = [
      SELECT Id, Company__c, ManagerId
      FROM User
      WHERE Id = :userId
      LIMIT 1
    ];
    result.userCompany = rep.Company__c;
    result.showMokhtabar = VisitPlanMagoService.showMokhtabarColumns(rep.Company__c);
    result.showAlborg = VisitPlanMagoService.showAlborgColumns(rep.Company__c);
    result.showBorgscan = VisitPlanMagoService.showBorgscanColumns(rep.Company__c);

    Visit_Plan__c plan = findExistingPlan(userId, viewYear, viewMonth);
    reconcileMaterializedVisitsForAllowedMonths(userId, viewCtx.allowedPlanMonths);

    if (plan != null) {
      result.planId = plan.Id;
      result.planStatus = plan.Status__c;
      Boolean bypassAllowsLockedEdit =
        viewCtx.isActivePlanningMonth &&
        viewCtx.windowOpen &&
        isPlanningWindowBypassEnabled() &&
        plan.Status__c == 'Approved';
      if (bypassAllowsLockedEdit) {
        result.planStatus = 'Draft';
        viewCtx.canEdit = true;
        viewCtx.addOnly = false;
      } else if (plan.Status__c == 'Submitted') {
        viewCtx.canEdit = false;
        viewCtx.addOnly = false;
      } else if (isAddOnlyPlan(plan)) {
        viewCtx.canEdit = viewCtx.isActivePlanningMonth && viewCtx.windowOpen;
        viewCtx.addOnly = viewCtx.canEdit;
      } else {
        viewCtx.canEdit =
          viewCtx.isActivePlanningMonth &&
          viewCtx.windowOpen &&
          (plan.Status__c == 'Draft' || plan.Status__c == 'Rejected');
        viewCtx.addOnly = false;
      }
      if (!bypassAllowsLockedEdit) {
        mergeCommittedApprovedPlanLineKeys(viewCtx, plan);
      }
    } else {
      result.planStatus = 'Draft';
      viewCtx.canEdit = viewCtx.isActivePlanningMonth && viewCtx.windowOpen;
      viewCtx.addOnly = false;
    }

    result.accounts = buildAccountPlanningRowsForUser(
      userId,
      viewYear,
      viewMonth,
      result.planId
    );
    return result;
  }

  public static List<AccountPlanningRow> buildAccountPlanningRowsForUser(
    Id userId,
    Integer viewYear,
    Integer viewMonth,
    Id planId
  ) {
    Map<Id, List<Visit_Plan_Item__c>> itemsByAuv = loadPlanItemsListsByAuv(planId);

    User rep = [
      SELECT Id, Company__c
      FROM User
      WHERE Id = :userId
      LIMIT 1
    ];

    Date magoCurrentMonth = Date.newInstance(viewYear, viewMonth, 1).addMonths(-1);
    Date magoPriorMonth = magoCurrentMonth.addMonths(-1);
    List<Assigned_User_Visits__c> assignments = [
      SELECT
        Id,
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
        Account__r.External_Id_Clean_Region__c
      FROM Assigned_User_Visits__c
      WHERE User__c = :userId AND Status__c = 'Active' AND Account__c != NULL
      ORDER BY Account__r.Name ASC NULLS LAST
    ];

    Set<String> regionKeys = new Set<String>();
    for (Assigned_User_Visits__c auv : assignments) {
      if (auv.Account__r != null && auv.Account__r.External_Id_Clean_Region__c != null) {
        regionKeys.add(auv.Account__r.External_Id_Clean_Region__c);
      }
    }

    Map<String, VisitPlanMagoService.BrandRevenueTotals> currentTotals =
      VisitPlanMagoService.aggregateByExtIdRegion(
        regionKeys,
        magoCurrentMonth.year(),
        magoCurrentMonth.month()
      );
    Map<String, VisitPlanMagoService.BrandRevenueTotals> priorTotals =
      VisitPlanMagoService.aggregateByExtIdRegion(
        regionKeys,
        magoPriorMonth.year(),
        magoPriorMonth.month()
      );

    Boolean allowMultipleVisitsPerAccount = VisitPlanRepOffDaysService.allowsMultipleVisitsPerAccount(
      userId
    );
    List<AccountPlanningRow> rows = new List<AccountPlanningRow>();
    for (Assigned_User_Visits__c auv : assignments) {
      AccountPlanningRow row = new AccountPlanningRow();
      row.assignedUserVisitsId = auv.Id;
      row.accountId = auv.Account__c;
      row.externalIdClean = auv.Account__r.External_Id_Clean__c;
      row.externalId = auv.Account__r.External_Id__c;
      row.accountName = auv.Account__r.Name;
      row.region = auv.Account__r.Region__c;
      row.area = auv.Account__r.Area__c;
      row.specialty = auv.Account__r.Speciality__r != null
        ? auv.Account__r.Speciality__r.Name
        : null;
      row.category = auv.Account__r.Category__c;
      row.accountType = auv.Account__r.AccountType__c;
      row.shippingStreet = auv.Account__r.ShippingStreet;
      row.externalIdCleanRegion = auv.Account__r.External_Id_Clean_Region__c;

      String extKey = VisitPlanMagoService.normalizeExtId(row.externalIdCleanRegion);
      VisitPlanMagoService.BrandRevenueTotals current = extKey != null &&
        currentTotals.containsKey(extKey)
        ? currentTotals.get(extKey)
        : new VisitPlanMagoService.BrandRevenueTotals();
      VisitPlanMagoService.BrandRevenueTotals prior = extKey != null && priorTotals.containsKey(extKey)
        ? priorTotals.get(extKey)
        : new VisitPlanMagoService.BrandRevenueTotals();
      row.mago = VisitPlanMagoService.computeGrowth(current, prior);
      row.priorityGrowth = VisitPlanMagoService.computePriorityGrowth(
        row.mago,
        rep.Company__c,
        row.accountType
      );

      if (itemsByAuv.containsKey(auv.Id)) {
        List<Visit_Plan_Item__c> auvItems = itemsByAuv.get(auv.Id);
        if (allowMultipleVisitsPerAccount && auvItems.size() > 1) {
          Visit_Plan_Item__c primary = auvItems[0];
          row.planItemId = primary.Id;
          row.plannedDate = primary.Planned_Date__c != null
            ? formatIsoDate(primary.Planned_Date__c.dateGmt())
            : null;
          applyStoredSortGrowth(row, primary);
          row.additionalPlannedDates = new List<String>();
          row.additionalPlanItemIds = new List<Id>();
          for (Integer i = 1; i < auvItems.size(); i++) {
            Visit_Plan_Item__c extra = auvItems[i];
            if (extra.Planned_Date__c != null) {
              row.additionalPlannedDates.add(formatIsoDate(extra.Planned_Date__c.dateGmt()));
              row.additionalPlanItemIds.add(extra.Id);
            }
          }
        } else {
          Visit_Plan_Item__c item = auvItems[0];
          row.planItemId = item.Id;
          row.plannedDate = item.Planned_Date__c != null
            ? formatIsoDate(item.Planned_Date__c.dateGmt())
            : null;
          applyStoredSortGrowth(row, item);
        }
      }
      row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
      rows.add(row);
    }

    applyMaterializedPlannedDatesToRows(rows, userId, viewYear, viewMonth);

    rows.sort(new AccountPlanningRowComparator());
    return rows;
  }

  @TestVisible
  private static void reconcileMaterializedVisitsForAllowedMonths(
    Id repUserId,
    List<PlanMonthRef> allowedPlanMonths
  ) {
    if (repUserId == null || allowedPlanMonths == null) {
      return;
    }
    for (PlanMonthRef ref : allowedPlanMonths) {
      if (ref == null || ref.year == null || ref.month == null) {
        continue;
      }
      Visit_Plan__c monthPlan = findExistingPlan(repUserId, ref.year, ref.month);
      if (monthPlan != null) {
        reconcilePlanItemsWithMaterializedVisits(
          monthPlan.Id,
          repUserId,
          ref.year,
          ref.month
        );
      }
    }
  }

  @TestVisible
  private static void reconcilePlanItemsWithMaterializedVisits(
    Id planId,
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    if (planId == null || repUserId == null || viewYear == null || viewMonth == null) {
      return;
    }
    Date monthStart = Date.newInstance(viewYear, viewMonth, 1);
    Date monthEnd = monthStart.addMonths(1).addDays(-1);
    Map<Id, DateTime> visitsByAccount = VisitPlanApprovalService.loadMaterializedVisitDateTimesByAccount(
      repUserId,
      monthStart,
      monthEnd
    );
    if (visitsByAccount.isEmpty()) {
      return;
    }

    Map<Id, Visit_Plan_Item__c> itemsByAccount = new Map<Id, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : [
      SELECT Id, Account__c, Planned_Date__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Account__c != NULL
    ]) {
      itemsByAccount.put(item.Account__c, item);
    }

    List<Visit_Plan_Item__c> toUpdate = new List<Visit_Plan_Item__c>();
    for (Id accountId : visitsByAccount.keySet()) {
      Visit_Plan_Item__c item = itemsByAccount.get(accountId);
      if (item != null && item.Planned_Date__c == null) {
        item.Planned_Date__c = visitsByAccount.get(accountId);
        toUpdate.add(item);
      }
    }
    if (!toUpdate.isEmpty()) {
      update toUpdate;
    }
  }

  public static void applyMaterializedPlannedDatesToRows(
    List<AccountPlanningRow> rows,
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    if (rows == null || rows.isEmpty() || repUserId == null || viewYear == null || viewMonth == null) {
      return;
    }
    Date monthStart = Date.newInstance(viewYear, viewMonth, 1);
    Date monthEnd = monthStart.addMonths(1).addDays(-1);
    Map<Id, DateTime> visitsByAccount = VisitPlanApprovalService.loadMaterializedVisitDateTimesByAccount(
      repUserId,
      monthStart,
      monthEnd
    );
    if (visitsByAccount.isEmpty()) {
      return;
    }
    for (AccountPlanningRow row : rows) {
      if (row == null || row.accountId == null || String.isNotBlank(row.plannedDate)) {
        continue;
      }
      DateTime visitDate = visitsByAccount.get(row.accountId);
      if (visitDate != null) {
        row.plannedDate = formatPlannedDateForUi(visitDate);
      }
    }
  }

  private static void applyStoredSortGrowth(AccountPlanningRow row, Visit_Plan_Item__c item) {
    if (
      item != null &&
      item.Sort_Growth__c != null &&
      item.Sort_Growth__c < VisitPlanMagoService.getSortLastPlaceholder() &&
      (row.priorityGrowth == null ||
      row.priorityGrowth >= VisitPlanMagoService.getSortLastPlaceholder())
    ) {
      row.priorityGrowth = item.Sort_Growth__c;
    }
  }

  public static Visit_Plan__c saveDraft(
    Id userId,
    Id planId,
    Integer planYear,
    Integer planMonth,
    List<LineInput> lines
  ) {
    PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
    if (!windowCtx.windowOpen) {
      throw new AuraHandledException(
        'Visit planning is not open. The window is from the ' + windowCtx.windowLabel + ' of each month.'
      );
    }
    assertEditablePlanMonth(planYear, planMonth, windowCtx);

    PlanningContext ctx = buildPlanMonthContext(planYear, planMonth, windowCtx, userId);
    Visit_Plan__c plan = resolveEditablePlan(userId, planId, planYear, planMonth);
    Boolean addOnly = isAddOnlyPlan(plan);
    validatePlannedDates(lines, ctx, userId, plan.Id, addOnly);
    upsertPlanItems(plan.Id, lines, ctx, addOnly);
    if (addOnly && plan.Status__c != 'Draft') {
      Set<Id> scheduledAuvScope = new Set<Id>();
      if (lines != null) {
        for (LineInput line : lines) {
          if (
            line != null &&
            line.assignedUserVisitsId != null &&
            String.isNotBlank(line.plannedDate)
          ) {
            scheduledAuvScope.add(line.assignedUserVisitsId);
          }
        }
      }
      if (!scheduledAuvScope.isEmpty()) {
        syncPlanHeaderForPendingItems(plan, userId, scheduledAuvScope);
      }
    }
    return reloadPlan(plan.Id);
  }

  public static Visit_Plan__c submitPlan(
    Id userId,
    Id planId,
    Integer planYear,
    Integer planMonth,
    List<LineInput> lines
  ) {
    PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
    if (!windowCtx.windowOpen) {
      throw new AuraHandledException(
        'Visit planning is not open. The window is from the ' + windowCtx.windowLabel + ' of each month.'
      );
    }
    assertEditablePlanMonth(planYear, planMonth, windowCtx);
    if (lines == null || lines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    List<LineInput> scheduledLines = filterScheduledLines(lines);
    if (scheduledLines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    PlanningContext ctx = buildPlanMonthContext(planYear, planMonth, windowCtx, userId);
    Visit_Plan__c plan = resolveEditablePlan(userId, planId, planYear, planMonth);
    Boolean addOnlySubmit = isAddOnlyPlan(plan);
    validatePlannedDates(scheduledLines, ctx, userId, plan.Id, addOnlySubmit);

    User rep = [SELECT Id, ManagerId FROM User WHERE Id = :userId LIMIT 1];
    if (rep.ManagerId == null) {
      throw new AuraHandledException('Your user record does not have a manager assigned.');
    }

    Boolean addOnlyPost = isAddOnlyPlan(plan);
    upsertPlanItems(plan.Id, scheduledLines, ctx, addOnlyPost);
    if (addOnlyPost) {
      VisitPlanApprovalService.assertHasPlanItemsNeedingVisits(plan.User__c, plan.Id);
    } else {
      Integer visitsTowardMinimum = VisitPlanApprovalService.countVisitsTowardMinimumFromContext(
        userId,
        ctx,
        scheduledLines
      );
      assertMinimumScheduledVisits(userId, planYear, planMonth, ctx, visitsTowardMinimum);
    }
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, userId, planYear, planMonth);

    plan.Status__c = 'Submitted';
    plan.Manager__c = rep.ManagerId;
    plan.Submitted_Date__c = System.now();
    plan.Rejection_Reason__c = null;
    update plan;
    enqueueManagerSubmitNotification(plan.Id);
    return plan;
  }

  private static void enqueueManagerSubmitNotification(Id planId) {
    if (planId == null) {
      return;
    }
    if (Test.isRunningTest()) {
      VisitPlanNotificationService.notifyManagerOnSubmit(planId);
      return;
    }
    System.enqueueJob(new VisitPlanManagerNotifyQueueable(planId));
  }

  private static Visit_Plan__c findExistingPlan(Id userId, Integer planYear, Integer planMonth) {
    List<Visit_Plan__c> existing = [
      SELECT
        Id,
        Status__c,
        Plan_Year__c,
        Plan_Month__c,
        User__c,
        Approved_Date__c,
        Approved_By__c,
        Submitted_Date__c
      FROM Visit_Plan__c
      WHERE
        User__c = :userId
        AND Plan_Year__c = :planYear
        AND Plan_Month__c = :planMonth
        AND Status__c IN ('Draft', 'Submitted', 'Approved', 'Rejected')
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
    if (!existing.isEmpty()) {
      return existing[0];
    }
    List<Visit_Plan__c> byOwner = [
      SELECT
        Id,
        Status__c,
        Plan_Year__c,
        Plan_Month__c,
        User__c,
        Approved_Date__c,
        Approved_By__c,
        Submitted_Date__c
      FROM Visit_Plan__c
      WHERE
        OwnerId = :userId
        AND Plan_Year__c = :planYear
        AND Plan_Month__c = :planMonth
        AND Status__c IN ('Draft', 'Submitted', 'Approved', 'Rejected')
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
    return byOwner.isEmpty() ? null : byOwner[0];
  }

  private static Visit_Plan__c findOrCreateDraftPlan(Id userId, Integer planYear, Integer planMonth) {
    Visit_Plan__c existing = findExistingPlan(userId, planYear, planMonth);
    if (existing != null) {
      return existing;
    }

    Visit_Plan__c plan = new Visit_Plan__c(
      User__c = userId,
      Plan_Year__c = planYear,
      Plan_Month__c = planMonth,
      Status__c = 'Draft'
    );
    insert plan;
    return plan;
  }

  private static Visit_Plan__c resolveEditablePlan(
    Id userId,
    Id planId,
    Integer planYear,
    Integer planMonth
  ) {
    Visit_Plan__c plan;
    if (planId != null) {
      plan = reloadPlan(planId);
    } else {
      plan = findOrCreateDraftPlan(userId, planYear, planMonth);
    }

    if (plan.User__c != userId) {
      throw new AuraHandledException('You can only edit your own visit plan.');
    }
    reopenLockedPlanForTest(plan);
    if (plan.Status__c == 'Submitted') {
      throw new AuraHandledException('This plan is awaiting manager approval.');
    }
    if (isAddOnlyPlan(plan)) {
      PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
      if (!windowCtx.windowOpen) {
        throw new AuraHandledException(
          'Visit planning is not open. The window is from the ' + windowCtx.windowLabel + ' of each month.'
        );
      }
      assertEditablePlanMonth(planYear, planMonth, windowCtx);
      return plan;
    }
    if (plan.Status__c == 'Rejected') {
      plan.Status__c = 'Draft';
      update plan;
    }
    return plan;
  }

  private static Map<Id, List<Visit_Plan_Item__c>> loadPlanItemsListsByAuv(Id planId) {
    Map<Id, List<Visit_Plan_Item__c>> byAuv = new Map<Id, List<Visit_Plan_Item__c>>();
    if (planId == null) {
      return byAuv;
    }
    if (
      Test.isRunningTest() &&
      planItemsListsByAuvCache != null &&
      planItemsListsByAuvCache.containsKey(planId)
    ) {
      return planItemsListsByAuvCache.get(planId);
    }
    List<Visit_Plan_Item__c> items = [
      SELECT Id, Assigned_User_Visits__c, Account__c, Planned_Date__c, Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId
      ORDER BY Planned_Date__c ASC NULLS LAST
    ];
    for (Visit_Plan_Item__c item : items) {
      if (item.Assigned_User_Visits__c == null) {
        continue;
      }
      if (!byAuv.containsKey(item.Assigned_User_Visits__c)) {
        byAuv.put(item.Assigned_User_Visits__c, new List<Visit_Plan_Item__c>());
      }
      byAuv.get(item.Assigned_User_Visits__c).add(item);
    }
    if (Test.isRunningTest()) {
      if (planItemsListsByAuvCache == null) {
        planItemsListsByAuvCache = new Map<Id, Map<Id, List<Visit_Plan_Item__c>>>();
      }
      planItemsListsByAuvCache.put(planId, byAuv);
    }
    return byAuv;
  }

  private static Map<Id, Visit_Plan_Item__c> loadPlanItemsByAuv(Id planId) {
    Map<Id, Visit_Plan_Item__c> byAuv = new Map<Id, Visit_Plan_Item__c>();
    if (planId == null) {
      return byAuv;
    }
    for (List<Visit_Plan_Item__c> auvItems : loadPlanItemsListsByAuv(planId).values()) {
      if (auvItems != null && !auvItems.isEmpty()) {
        byAuv.put(auvItems[0].Assigned_User_Visits__c, auvItems[0]);
      }
    }
    return byAuv;
  }

  @TestVisible
  private static String planItemLineKey(Id auvId, Date plannedDate) {
    if (auvId == null || plannedDate == null) {
      return null;
    }
    return String.valueOf(auvId) + '|' + formatIsoDate(plannedDate);
  }

  private static void invalidatePlanItemsCache(Id planId) {
    if (planId != null && planItemsListsByAuvCache != null) {
      planItemsListsByAuvCache.remove(planId);
    }
  }

  @TestVisible
  private static Visit_Plan_Item__c resolvePlanItemForLine(
    LineInput line,
    Map<Id, Visit_Plan_Item__c> existingByItemId,
    Map<String, Visit_Plan_Item__c> existingByAuvDateKey,
    Map<Id, Visit_Plan_Item__c> existingByAuvOnly,
    Boolean allowMultiple,
    Id planId
  ) {
    if (line == null || line.assignedUserVisitsId == null) {
      return null;
    }
    if (line.planItemId != null && existingByItemId.containsKey(line.planItemId)) {
      return existingByItemId.get(line.planItemId);
    }
    DateTime newPlannedDate = parsePlannedDateTime(line.plannedDate);
    if (newPlannedDate == null) {
      return null;
    }
    Date plannedDay = newPlannedDate.dateGmt();
    if (allowMultiple) {
      String key = planItemLineKey(line.assignedUserVisitsId, plannedDay);
      if (String.isNotBlank(key) && existingByAuvDateKey.containsKey(key)) {
        return existingByAuvDateKey.get(key);
      }
      return null;
    }
    return existingByAuvOnly.get(line.assignedUserVisitsId);
  }

  private static Set<Id> upsertPlanItems(
    Id planId,
    List<LineInput> lines,
    PlanningContext ctx
  ) {
    return upsertPlanItems(planId, lines, ctx, false);
  }

  private static Set<Id> upsertPlanItems(
    Id planId,
    List<LineInput> lines,
    PlanningContext ctx,
    Boolean addOnlyMode
  ) {
    Set<Id> touchedAuvIds = new Set<Id>();
    if (planId == null) {
      return touchedAuvIds;
    }

    Boolean allowMultiple = ctx != null && ctx.allowMultipleVisitsPerAccount == true;
    Map<Id, List<Visit_Plan_Item__c>> planItemsByAuvList = loadPlanItemsListsByAuv(planId);
    Map<Id, Visit_Plan_Item__c> existingByAuv = new Map<Id, Visit_Plan_Item__c>();
    Map<Id, Visit_Plan_Item__c> existingByItemId = new Map<Id, Visit_Plan_Item__c>();
    Map<String, Visit_Plan_Item__c> existingByAuvDateKey = new Map<String, Visit_Plan_Item__c>();
    for (List<Visit_Plan_Item__c> auvItems : planItemsByAuvList.values()) {
      if (auvItems != null && !auvItems.isEmpty()) {
        existingByAuv.put(auvItems[0].Assigned_User_Visits__c, auvItems[0]);
      }
      if (auvItems == null) {
        continue;
      }
      for (Visit_Plan_Item__c item : auvItems) {
        if (item.Id != null) {
          existingByItemId.put(item.Id, item);
        }
        if (
          item.Assigned_User_Visits__c != null &&
          item.Planned_Date__c != null
        ) {
          existingByAuvDateKey.put(
            planItemLineKey(
              item.Assigned_User_Visits__c,
              item.Planned_Date__c.dateGmt()
            ),
            item
          );
        }
      }
    }
    List<Visit_Plan_Item__c> toUpsert = new List<Visit_Plan_Item__c>();
    Set<Id> retainedItemIds = new Set<Id>();
    Set<Id> seenAuvForRoster = new Set<Id>();
    Set<String> materializedKeys = addOnlyMode
      ? loadMaterializedKeysForPlanningContext(planId, ctx)
      : null;

    if (lines != null) {
      for (LineInput line : lines) {
        if (line == null || line.assignedUserVisitsId == null || line.accountId == null) {
          continue;
        }
        touchedAuvIds.add(line.assignedUserVisitsId);
        DateTime newPlannedDate = String.isBlank(line.plannedDate)
          ? null
          : parsePlannedDateTime(line.plannedDate);
        if (newPlannedDate == null) {
          seenAuvForRoster.add(line.assignedUserVisitsId);
          if (!allowMultiple) {
            Visit_Plan_Item__c existing = existingByAuv.get(line.assignedUserVisitsId);
            if (existing != null) {
              if (
                addOnlyMode &&
                existing.Planned_Date__c != null &&
                isApprovedMaterializedVisit(
                  materializedKeys,
                  existing.Account__c,
                  existing.Planned_Date__c
                )
              ) {
                retainedItemIds.add(existing.Id);
              } else {
                existing.Account__c = line.accountId;
                existing.Planned_Date__c = null;
                existing.Sort_Growth__c = line.priorityGrowth;
                toUpsert.add(existing);
                if (existing.Id != null) {
                  retainedItemIds.add(existing.Id);
                }
              }
            }
          }
          continue;
        }

        Visit_Plan_Item__c existing = resolvePlanItemForLine(
          line,
          existingByItemId,
          existingByAuvDateKey,
          existingByAuv,
          allowMultiple,
          planId
        );

        if (addOnlyMode && existing != null && existing.Id != null && existing.Planned_Date__c != null) {
          Boolean approvedVisit = isApprovedMaterializedVisit(
            materializedKeys,
            existing.Account__c,
            existing.Planned_Date__c
          );
          if (approvedVisit) {
            if (!plannedDatesEqualOnCalendarDay(existing.Planned_Date__c, newPlannedDate)) {
              throw new AuraHandledException(
                'Manager-approved visits cannot be changed or removed. You can only add new visits.'
              );
            }
            retainedItemIds.add(existing.Id);
            continue;
          }
        }

        if (existing == null) {
          existing = new Visit_Plan_Item__c(
            Visit_Plan__c = planId,
            Assigned_User_Visits__c = line.assignedUserVisitsId
          );
        }
        existing.Account__c = line.accountId;
        existing.Planned_Date__c = newPlannedDate;
        existing.Sort_Growth__c = line.priorityGrowth;
        toUpsert.add(existing);
        if (existing.Id != null) {
          retainedItemIds.add(existing.Id);
        }
        seenAuvForRoster.add(line.assignedUserVisitsId);
      }
    }

    if (!addOnlyMode) {
      List<Visit_Plan_Item__c> toDelete = new List<Visit_Plan_Item__c>();
      if (allowMultiple) {
        for (Visit_Plan_Item__c item : existingByItemId.values()) {
          if (!retainedItemIds.contains(item.Id)) {
            toDelete.add(item);
          }
        }
      } else {
        for (Visit_Plan_Item__c item : existingByAuv.values()) {
          if (!seenAuvForRoster.contains(item.Assigned_User_Visits__c)) {
            toDelete.add(item);
          }
        }
      }

      if (!toDelete.isEmpty()) {
        delete toDelete;
        invalidatePlanItemsCache(planId);
      }
    }
    if (!toUpsert.isEmpty()) {
      upsert toUpsert;
      invalidatePlanItemsCache(planId);
    }
    return touchedAuvIds;
  }

  private static Set<String> loadMaterializedKeysForPlanningContext(
    Id planId,
    PlanningContext ctx
  ) {
    List<Visit_Plan__c> plans = [
      SELECT User__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
    if (plans.isEmpty() || plans[0].User__c == null || ctx == null) {
      return new Set<String>();
    }
    Date rangeStart;
    Date rangeEnd;
    if (
      String.isNotBlank(ctx.minVisitCountRangeStart) &&
      String.isNotBlank(ctx.minVisitCountRangeEnd)
    ) {
      rangeStart = Date.valueOf(ctx.minVisitCountRangeStart);
      rangeEnd = Date.valueOf(ctx.minVisitCountRangeEnd);
    } else if (String.isNotBlank(ctx.minDate) && String.isNotBlank(ctx.maxDate)) {
      rangeStart = Date.valueOf(ctx.minDate);
      rangeEnd = Date.valueOf(ctx.maxDate);
    } else {
      return new Set<String>();
    }
    return VisitPlanApprovalService.loadMaterializedVisitKeysInDateRange(
      plans[0].User__c,
      rangeStart,
      rangeEnd
    );
  }

  @TestVisible
  private static Boolean isExemptFromEarliestPlanDate(
    LineInput line,
    DateTime plannedDateTime,
    Set<String> materializedKeys,
    Map<Id, Visit_Plan_Item__c> existingByAuv
  ) {
    if (line == null || plannedDateTime == null || line.accountId == null) {
      return false;
    }
    String key = VisitPlanApprovalService.plannedVisitKey(
      line.accountId,
      plannedDateTime.dateGmt()
    );
    if (materializedKeys != null && materializedKeys.contains(key)) {
      return true;
    }
    if (
      line.assignedUserVisitsId != null &&
      existingByAuv != null &&
      existingByAuv.containsKey(line.assignedUserVisitsId)
    ) {
      Visit_Plan_Item__c existing = existingByAuv.get(line.assignedUserVisitsId);
      if (existing != null && existing.Planned_Date__c != null) {
        return plannedDatesEqualOnCalendarDay(existing.Planned_Date__c, plannedDateTime);
      }
    }
    return false;
  }

  @TestVisible
  private static Boolean isApprovedMaterializedVisit(
    Set<String> materializedKeys,
    Id accountId,
    DateTime plannedDate
  ) {
    if (
      materializedKeys == null ||
      materializedKeys.isEmpty() ||
      accountId == null ||
      plannedDate == null
    ) {
      return false;
    }
    return materializedKeys.contains(
      VisitPlanApprovalService.plannedVisitKey(accountId, plannedDate.dateGmt())
    );
  }

  @TestVisible
  private static Boolean plannedDatesEqualOnCalendarDay(DateTime left, DateTime right) {
    if (left == null && right == null) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return left.dateGmt() == right.dateGmt();
  }

  private static List<LineInput> filterScheduledLines(List<LineInput> lines) {
    List<LineInput> scheduled = new List<LineInput>();
    if (lines == null) {
      return scheduled;
    }
    for (LineInput line : lines) {
      if (
        line != null &&
        line.assignedUserVisitsId != null &&
        line.accountId != null &&
        !String.isBlank(line.plannedDate)
      ) {
        scheduled.add(line);
      }
    }
    return scheduled;
  }

  private static void validatePlannedDates(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId,
    Id planId,
    Boolean addOnlyPlanMode
  ) {
    List<LineInput> scheduledLines = filterScheduledLines(lines);
    if (scheduledLines.isEmpty()) {
      return;
    }
    validateDatesInPlanMonth(
      scheduledLines,
      ctx,
      repUserId,
      planId,
      shouldSkipMaterializedRescheduleCheck(addOnlyPlanMode, repUserId)
    );
  }

  private static void validateDatesInPlanMonth(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId,
    Id planId,
    Boolean skipMaterializedRescheduleCheck
  ) {
    Date minDate = Date.valueOf(ctx.minDate);
    Date maxDate = Date.valueOf(ctx.maxDate);
    Date earliestPlanDate = String.isNotBlank(ctx.earliestPlanDate)
      ? Date.valueOf(ctx.earliestPlanDate)
      : getReferenceDate().addDays(1);
    Set<String> repOffDates = repUserId != null
      ? new Set<String>(VisitPlanRepOffDaysService.getRepOffDates(repUserId, minDate, maxDate))
      : new Set<String>();
    List<Date> calendarRange = resolvePlanningWindowCalendarRange(
      ctx.allowedPlanMonths,
      earliestPlanDate,
      maxDate
    );
    Set<String> windowMaterializedKeys = repUserId != null
      ? VisitPlanApprovalService.loadMaterializedVisitKeysInDateRange(
          repUserId,
          calendarRange[0],
          calendarRange[1]
        )
      : new Set<String>();
    Set<String> planMonthMaterializedKeys = repUserId != null
      ? VisitPlanApprovalService.loadMaterializedVisitKeysInDateRange(
          repUserId,
          minDate,
          maxDate
        )
      : new Set<String>();
    Map<Id, Visit_Plan_Item__c> existingByAuv = loadPlanItemsByAuv(planId);
    for (LineInput line : lines) {
      DateTime plannedDateTime = parsePlannedDateTime(line.plannedDate);
      if (plannedDateTime == null) {
        continue;
      }
      Date plannedDate = plannedDateTime.dateGmt();
      if (plannedDate < earliestPlanDate) {
        if (
          !isExemptFromEarliestPlanDate(
            line,
            plannedDateTime,
            windowMaterializedKeys,
            existingByAuv
          )
        ) {
          throw new AuraHandledException(
            'Visits can only be scheduled from the start of the open plan month onward (not before).'
          );
        }
      }
      if (plannedDate < minDate || plannedDate > maxDate) {
        throw new AuraHandledException(
          'Planned dates must fall within ' + ctx.planMonthLabel + ' only.'
        );
      }
      if (repOffDates.contains(formatIsoDate(plannedDate))) {
        throw new AuraHandledException(
          'Visits cannot be planned on the rep\'s days off.'
        );
      }
    }
    if (!skipMaterializedRescheduleCheck) {
      assertNoRescheduleOfMaterializedAccounts(
        filterScheduledLines(lines),
        planMonthMaterializedKeys
      );
    }
  }

  private static void assertNoRescheduleOfMaterializedAccounts(
    List<LineInput> lines,
    Set<String> materializedKeys
  ) {
    if (lines == null || lines.isEmpty() || materializedKeys == null || materializedKeys.isEmpty()) {
      return;
    }
    for (LineInput line : lines) {
      if (line == null || line.accountId == null || String.isBlank(line.plannedDate)) {
        continue;
      }
      DateTime plannedDateTime = parsePlannedDateTime(line.plannedDate);
      if (plannedDateTime == null) {
        continue;
      }
      String lineKey = VisitPlanApprovalService.plannedVisitKey(
        line.accountId,
        plannedDateTime.dateGmt()
      );
      for (String materializedKey : materializedKeys) {
        if (String.isBlank(materializedKey) || !materializedKey.startsWith(String.valueOf(line.accountId) + '|')) {
          continue;
        }
        if (materializedKey != lineKey) {
          throw new AuraHandledException(
            formatMaterializedVisitBlockedMessage(line)
          );
        }
      }
    }
  }

  @TestVisible
  private static String formatMaterializedVisitBlockedMessage(LineInput line) {
    String name = line != null ? line.accountName : null;
    String extId = line != null ? line.externalIdClean : null;
    if (line != null && line.accountId != null && (String.isBlank(name) || String.isBlank(extId))) {
      for (Account acc : [
        SELECT Name, External_Id_Clean__c
        FROM Account
        WHERE Id = :line.accountId
        WITH SECURITY_ENFORCED
        LIMIT 1
      ]) {
        if (String.isBlank(name)) {
          name = acc.Name;
        }
        if (String.isBlank(extId)) {
          extId = acc.External_Id_Clean__c;
        }
      }
    }
    String displayName = String.isBlank(name) ? '—' : name;
    String displayExtId = String.isBlank(extId) ? '—' : extId;
    return 'This account already has a manager-approved visit in this plan month and cannot be scheduled again. '
      + 'Account: ' + displayName + ' (External Id Clean: ' + displayExtId + ').';
  }

  private static PlanningWindowSettings getPlanningWindowSettings() {
    Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getInstance();
    PlanningWindowSettings window = new PlanningWindowSettings();
    window.startDay = normalizeWindowDay(
      planningWindowStartOverride != null
        ? Decimal.valueOf(planningWindowStartOverride)
        : settings?.Window_Start_Day__c,
      DEFAULT_WINDOW_START_DAY
    );
    window.endDay = normalizeWindowDay(
      planningWindowEndOverride != null
        ? Decimal.valueOf(planningWindowEndOverride)
        : settings?.Window_End_Day__c,
      DEFAULT_WINDOW_END_DAY
    );
    window.wrapsMonth = window.startDay > window.endDay;
    window.label = formatPlanningWindowLabel(window);
    return window;
  }

  private static Integer normalizeWindowDay(Decimal configuredDay, Integer defaultDay) {
    if (configuredDay == null) {
      return defaultDay;
    }
    Integer day = configuredDay.intValue();
    if (day < 1 || day > 31) {
      return defaultDay;
    }
    return day;
  }

  private static Boolean isPlanningWindowOpen(Integer day, PlanningWindowSettings window) {
    if (window.wrapsMonth) {
      return day >= window.startDay || day <= window.endDay;
    }
    return day >= window.startDay && day <= window.endDay;
  }

  private static Date resolveDefaultPlanMonthStart(Date today, PlanningWindowSettings window) {
    Date editable = resolveEditablePlanMonthStart(today, window);
    if (editable != null) {
      return editable;
    }
    return today.toStartOfMonth();
  }

  @TestVisible
  private static Date resolveEditablePlanMonthStart(Date today, PlanningWindowSettings window) {
    if (today == null || window == null) {
      return null;
    }
    Boolean windowOpen = isPlanningWindowOpen(today.day(), window);
    if (!windowOpen && !isPlanningWindowBypassEnabled()) {
      return null;
    }
    if (!windowOpen && isPlanningWindowBypassEnabled()) {
      return today.toStartOfMonth();
    }
    if (window.wrapsMonth) {
      if (today.day() >= window.startDay) {
        // e.g. Oct 23 window start → plan November, not October.
        return today.toStartOfMonth().addMonths(1);
      }
      // e.g. Nov 1–7 → still planning the month that contains the window end.
      return today.toStartOfMonth();
    }
    return today.toStartOfMonth();
  }

  @TestVisible
  private static List<PlanMonthRef> resolveEditablePlanMonths(
    Date today,
    PlanningWindowSettings window
  ) {
    List<PlanMonthRef> months = new List<PlanMonthRef>();
    Date editableStart = resolveEditablePlanMonthStart(today, window);
    if (editableStart != null) {
      months.add(toPlanMonthRef(editableStart));
    }
    return months;
  }

  private static List<PlanMonthRef> resolveAllowedPlanMonths(
    Date today,
    PlanningWindowSettings window
  ) {
    List<PlanMonthRef> months = new List<PlanMonthRef>();
    if (window.wrapsMonth) {
      if (today.day() >= window.startDay) {
        months.add(toPlanMonthRef(today.toStartOfMonth()));
        months.add(toPlanMonthRef(today.toStartOfMonth().addMonths(1)));
      } else {
        months.add(toPlanMonthRef(today.toStartOfMonth().addMonths(-1)));
        months.add(toPlanMonthRef(today.toStartOfMonth()));
      }
      return months;
    }

    months.add(toPlanMonthRef(today.toStartOfMonth()));
    return months;
  }

  private static PlanMonthRef toPlanMonthRef(Date monthStart) {
    PlanMonthRef ref = new PlanMonthRef();
    ref.year = monthStart.year();
    ref.month = monthStart.month();
    ref.label = DateTime.newInstance(monthStart, Time.newInstance(0, 0, 0, 0))
      .format('MMMM yyyy');
    return ref;
  }

  private static List<PlanMonthRef> resolveBrowseablePlanMonths(
    Id userId,
    List<PlanMonthRef> planningWindowMonths
  ) {
    Map<String, PlanMonthRef> byKey = new Map<String, PlanMonthRef>();
    Date rangeStart = null;
    Date rangeEnd = null;

    if (planningWindowMonths != null) {
      for (PlanMonthRef ref : planningWindowMonths) {
        addPlanMonthRef(byKey, ref);
        if (ref == null || ref.year == null || ref.month == null) {
          continue;
        }
        Date monthStart = Date.newInstance(ref.year, ref.month, 1);
        if (rangeStart == null || monthStart < rangeStart) {
          rangeStart = monthStart;
        }
        if (rangeEnd == null || monthStart > rangeEnd) {
          rangeEnd = monthStart;
        }
      }
    }

    if (rangeStart == null || rangeEnd == null) {
      Date fallback = getReferenceDate().toStartOfMonth();
      rangeStart = fallback;
      rangeEnd = fallback;
    }

    Date browseStart = Date.newInstance(rangeStart.year(), 1, 1);
    if (userId != null) {
      List<Visit_Plan__c> earliestPlans = [
        SELECT Plan_Year__c, Plan_Month__c
        FROM Visit_Plan__c
        WHERE
          (User__c = :userId OR OwnerId = :userId)
          AND Plan_Year__c != NULL
          AND Plan_Month__c != NULL
        ORDER BY Plan_Year__c ASC, Plan_Month__c ASC
        LIMIT 1
      ];
      if (!earliestPlans.isEmpty()) {
        Date earliestPlanMonth = Date.newInstance(
          Integer.valueOf(earliestPlans[0].Plan_Year__c),
          Integer.valueOf(earliestPlans[0].Plan_Month__c),
          1
        );
        Date earliestPlanYearStart = Date.newInstance(earliestPlanMonth.year(), 1, 1);
        if (earliestPlanYearStart < browseStart) {
          browseStart = earliestPlanYearStart;
        }
        if (earliestPlanMonth > rangeEnd) {
          rangeEnd = earliestPlanMonth;
        }
      }
    }

    for (Date cursor = browseStart; cursor <= rangeEnd; cursor = cursor.addMonths(1)) {
      addPlanMonthRef(byKey, toPlanMonthRef(cursor));
    }

    List<PlanMonthRef> months = new List<PlanMonthRef>(byKey.values());
    months.sort(new PlanMonthRefComparator());
    return months;
  }

  private static List<PlanMonthRef> resolveManagerQualifyingPlanMonths(
    Id repUserId,
    Integer anchorYear,
    Integer anchorMonth,
    PlanningContext windowCtx
  ) {
    Map<String, PlanMonthRef> byKey = new Map<String, PlanMonthRef>();
    PlanningWindowSettings window = getPlanningWindowSettings();

    mergePlanMonthRefs(byKey, windowCtx != null ? windowCtx.allowedPlanMonths : null);

    if (anchorYear != null && anchorMonth != null) {
      mergePlanMonthRefs(
        byKey,
        resolveAllowedPlanMonths(Date.newInstance(anchorYear, anchorMonth, 15), window)
      );
    }

    Set<String> qualifyingKeys = new Set<String>(byKey.keySet());
    if (repUserId != null && !qualifyingKeys.isEmpty()) {
      for (Visit_Plan__c plan : [
        SELECT Plan_Year__c, Plan_Month__c
        FROM Visit_Plan__c
        WHERE
          (User__c = :repUserId OR OwnerId = :repUserId)
          AND Plan_Year__c != NULL
          AND Plan_Month__c != NULL
          AND Status__c IN ('Draft', 'Submitted', 'Approved', 'Rejected')
      ]) {
        Integer planYear = Integer.valueOf(plan.Plan_Year__c);
        Integer planMonth = Integer.valueOf(plan.Plan_Month__c);
        if (qualifyingKeys.contains(planMonthKey(planYear, planMonth))) {
          addPlanMonthRef(byKey, toPlanMonthRef(Date.newInstance(planYear, planMonth, 1)));
        }
      }
    }

    List<PlanMonthRef> months = new List<PlanMonthRef>(byKey.values());
    months.sort(new PlanMonthRefComparator());
    return months;
  }

  private static void mergePlanMonthRefs(
    Map<String, PlanMonthRef> byKey,
    List<PlanMonthRef> refs
  ) {
    if (refs == null) {
      return;
    }
    for (PlanMonthRef ref : refs) {
      addPlanMonthRef(byKey, ref);
    }
  }

  private static void addPlanMonthRef(Map<String, PlanMonthRef> byKey, PlanMonthRef ref) {
    if (ref == null || ref.year == null || ref.month == null) {
      return;
    }
    byKey.put(planMonthKey(ref.year, ref.month), ref);
  }

  private static String planMonthKey(Integer year, Integer month) {
    return String.valueOf(year) + '-' + String.valueOf(month);
  }

  private class PlanMonthRefComparator implements Comparator<PlanMonthRef> {
    public Integer compare(PlanMonthRef left, PlanMonthRef right) {
      if (left == null && right == null) {
        return 0;
      }
      if (left == null) {
        return -1;
      }
      if (right == null) {
        return 1;
      }
      if (left.year == right.year) {
        if (left.month == right.month) {
          return 0;
        }
        return left.month < right.month ? -1 : 1;
      }
      return left.year < right.year ? -1 : 1;
    }
  }

  private static Boolean isAllowedPlanMonth(
    Integer year,
    Integer month,
    List<PlanMonthRef> allowedMonths
  ) {
    if (year == null || month == null || allowedMonths == null) {
      return false;
    }
    for (PlanMonthRef allowed : allowedMonths) {
      if (allowed != null && allowed.year == year && allowed.month == month) {
        return true;
      }
    }
    return false;
  }

  /**
   * Reps may schedule any day in the currently open target plan month while the planning window
   * is open (including dates that have already passed within that month), so unresolved drafts
   * are not blocked when a manager approves late.
   */
  @TestVisible
  private static Date resolveRepSchedulingEarliestDate(
    Date today,
    Integer planYear,
    Integer planMonth
  ) {
    if (today == null) {
      today = getReferenceDate();
    }
    if (planYear == null || planMonth == null) {
      return today.addDays(1);
    }
    PlanningWindowSettings window = getPlanningWindowSettings();
    Boolean windowOpen =
      isPlanningWindowBypassEnabled() || isPlanningWindowOpen(today.day(), window);
    if (!windowOpen) {
      return today.addDays(1);
    }
    List<PlanMonthRef> editableMonths = resolveEditablePlanMonths(today, window);
    if (isAllowedPlanMonth(planYear, planMonth, editableMonths)) {
      return Date.newInstance(planYear, planMonth, 1);
    }
    return today.addDays(1);
  }

  private static String formatRepSchedulingEarliestDate(
    Date today,
    Integer planYear,
    Integer planMonth
  ) {
    return formatIsoDate(resolveRepSchedulingEarliestDate(today, planYear, planMonth));
  }

  private static void applyWindowContext(PlanningContext target, PlanningContext windowCtx) {
    target.windowOpen = windowCtx.windowOpen;
    target.windowBypassEnabled = windowCtx.windowBypassEnabled;
    target.nextWindowOpenDate = windowCtx.nextWindowOpenDate;
    if (target.planYear != null && target.planMonth != null) {
      target.earliestPlanDate = formatRepSchedulingEarliestDate(
        getReferenceDate(),
        target.planYear,
        target.planMonth
      );
    } else {
      target.earliestPlanDate = windowCtx.earliestPlanDate;
    }
    target.windowStartDay = windowCtx.windowStartDay;
    target.windowEndDay = windowCtx.windowEndDay;
    target.windowLabel = windowCtx.windowLabel;
    target.allowedPlanMonths = windowCtx.allowedPlanMonths;
    target.editablePlanMonths = windowCtx.editablePlanMonths;
  }

  private static void assertEditablePlanMonth(
    Integer planYear,
    Integer planMonth,
    PlanningContext windowCtx
  ) {
    if (!isAllowedPlanMonth(planYear, planMonth, windowCtx.editablePlanMonths)) {
      throw new AuraHandledException(
        'You can only plan visits for the current planning target month. Use the arrows to view other months.'
      );
    }
  }

  private static PlanningContext buildPlanMonthContext(
    Integer planYear,
    Integer planMonth,
    PlanningContext windowCtx,
    Id userId
  ) {
    PlanningContext ctx = buildPlanningContextForPlanMonth(planYear, planMonth);
    applyWindowContext(ctx, windowCtx);
    VisitPlanRepOffDaysService.applyToPlanningContext(ctx, userId);
    applyMinimumVisitRequirements(ctx, userId, planYear, planMonth);
    ctx.allowMultipleVisitsPerAccount = VisitPlanRepOffDaysService.allowsMultipleVisitsPerAccount(
      userId
    );
    return ctx;
  }

  @TestVisible
  private static PlanningContext buildPlanMonthContextForTest(
    Integer planYear,
    Integer planMonth,
    Id userId,
    Date referenceDate
  ) {
    setReferenceDateForTest(referenceDate);
    PlanningContext windowCtx = buildPlanningContext(getReferenceDate());
    return buildPlanMonthContext(planYear, planMonth, windowCtx, userId);
  }

  @TestVisible
  private static void applyMinimumVisitRequirements(
    PlanningContext ctx,
    Id repUserId,
    Integer planYear,
    Integer planMonth
  ) {
    if (ctx == null || repUserId == null || planYear == null || planMonth == null) {
      return;
    }

    List<User> reps = Database.queryWithBinds(
      'SELECT Daily_Activities__c FROM User WHERE Id = :repUserId LIMIT 1',
      new Map<String, Object>{ 'repUserId' => repUserId },
      AccessLevel.SYSTEM_MODE
    );
    Decimal dailyActivities = reps.isEmpty() ? null : reps[0].Daily_Activities__c;
    ctx.dailyActivities = resolveDailyActivities(dailyActivities);

    Date today = getReferenceDate();
    PlanningWindowSettings window = getPlanningWindowSettings();
    PlanningWindowRange windowRange = getCurrentPlanningWindowRange(today, window);
    if (windowRange.startDate == null || windowRange.endDate == null) {
      ctx.planningWorkingDaysRemaining = 0;
      ctx.minVisitsRequired = 0;
      return;
    }

    // Minimum is based on the plan month being viewed (e.g. all of October minus off days),
    // not the remainder of the current month plus the plan month.
    Date rangeStart = Date.newInstance(planYear, planMonth, 1);
    Date rangeEnd = rangeStart.addMonths(1).addDays(-1);

    Integer workingDays = VisitPlanRepOffDaysService.countWorkingDays(
      repUserId,
      rangeStart,
      rangeEnd
    );
    ctx.planningWorkingDaysRemaining = workingDays;
    ctx.minVisitsRequired = computeMinimumVisitsFromDailyActivities(
      ctx.dailyActivities,
      workingDays
    );
    ctx.minVisitCountRangeStart = formatIsoDate(rangeStart);
    ctx.minVisitCountRangeEnd = formatIsoDate(rangeEnd);
    applyMaterializedVisitCounts(ctx, repUserId, rangeStart, rangeEnd);
    applyPendingPlanVisitCounts(ctx, repUserId, rangeStart, rangeEnd);
  }

  @TestVisible
  private static List<Date> resolvePlanningWindowCalendarRange(
    List<PlanMonthRef> allowedPlanMonths,
    Date minimumRangeStart,
    Date minimumRangeEnd
  ) {
    Date rangeStart = minimumRangeStart;
    Date rangeEnd = minimumRangeEnd;
    if (allowedPlanMonths != null) {
      for (PlanMonthRef ref : allowedPlanMonths) {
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

  @TestVisible
  private static Boolean isVisitKeyInDateRange(String key, Date rangeStart, Date rangeEnd) {
    if (String.isBlank(key) || rangeStart == null || rangeEnd == null) {
      return false;
    }
    List<String> parts = key.split('\\|');
    if (parts.size() != 2) {
      return false;
    }
    Date visitDate = Date.valueOf(parts[1]);
    return visitDate >= rangeStart && visitDate <= rangeEnd;
  }

  private static void applyMaterializedVisitCounts(
    PlanningContext ctx,
    Id repUserId,
    Date rangeStart,
    Date rangeEnd
  ) {
    Set<String> keys = VisitPlanApprovalService.loadMaterializedVisitKeysInDateRange(
      repUserId,
      rangeStart,
      rangeEnd
    );
    ctx.materializedVisitCount = keys.size();
    ctx.materializedVisitKeys = new List<String>(keys);
  }

  /**
   * Green/locked in UI: visit rows plus plan lines that existed when the manager last approved.
   * New lines added after that approval (submit additions) stay pending (blue) until re-approved.
   */
  @TestVisible
  public static void mergeCommittedApprovedPlanLineKeys(
    PlanningContext ctx,
    Visit_Plan__c plan
  ) {
    if (ctx == null || plan == null || plan.Id == null) {
      return;
    }
    if (!planHasPriorApproval(plan)) {
      return;
    }
    DateTime approvalCutoff = plan.Approved_Date__c;
    if (approvalCutoff == null) {
      return;
    }
    Set<String> keys = new Set<String>();
    if (ctx.materializedVisitKeys != null) {
      keys.addAll(ctx.materializedVisitKeys);
    }
    for (Visit_Plan_Item__c item : [
      SELECT Account__c, Planned_Date__c, CreatedDate
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :plan.Id AND Planned_Date__c != NULL
    ]) {
      if (item.Account__c == null || item.Planned_Date__c == null) {
        continue;
      }
      if (item.CreatedDate > approvalCutoff) {
        continue;
      }
      keys.add(
        VisitPlanApprovalService.plannedVisitKey(
          item.Account__c,
          item.Planned_Date__c.dateGmt()
        )
      );
    }
    ctx.materializedVisitKeys = new List<String>(keys);
    ctx.materializedVisitCount = keys.size();
    alignPendingKeysWithMaterialized(ctx);
  }

  private static void alignPendingKeysWithMaterialized(PlanningContext ctx) {
    if (ctx == null || ctx.pendingPlanVisitKeys == null || ctx.pendingPlanVisitKeys.isEmpty()) {
      return;
    }
    Set<String> materialized = ctx.materializedVisitKeys != null
      ? new Set<String>(ctx.materializedVisitKeys)
      : new Set<String>();
    List<String> stillPending = new List<String>();
    for (String key : ctx.pendingPlanVisitKeys) {
      if (!materialized.contains(key)) {
        stillPending.add(key);
      }
    }
    ctx.pendingPlanVisitKeys = stillPending;
  }

  private static void applyPendingPlanVisitCounts(
    PlanningContext ctx,
    Id repUserId,
    Date rangeStart,
    Date rangeEnd
  ) {
    Set<String> pending = VisitPlanApprovalService.loadPendingPlanVisitKeys(
      repUserId,
      ctx.allowedPlanMonths,
      rangeStart,
      rangeEnd
    );
    ctx.pendingPlanVisitKeys = new List<String>(pending);
  }

  @TestVisible
  private static Decimal resolveDailyActivities(Decimal dailyActivities) {
    if (dailyActivities != null) {
      return dailyActivities;
    }
    if (Test.isRunningTest()) {
      return dailyActivitiesTestDefault != null ? dailyActivitiesTestDefault : 0;
    }
    if (dailyActivitiesTestDefault != null) {
      return dailyActivitiesTestDefault;
    }
    return 1;
  }

  @TestVisible
  private static Integer computeMinimumVisitsFromDailyActivities(
    Decimal dailyActivities,
    Integer workingDays
  ) {
    Decimal daily = resolveDailyActivities(dailyActivities);
    if (daily <= 0 || workingDays == null || workingDays <= 0) {
      return 0;
    }
    return (daily * workingDays).round().intValue();
  }

  private static void assertMinimumScheduledVisits(
    Id repUserId,
    Integer planYear,
    Integer planMonth,
    PlanningContext ctx,
    Integer scheduledCount
  ) {
    applyMinimumVisitRequirements(ctx, repUserId, planYear, planMonth);
    Integer minimum = ctx.minVisitsRequired == null ? 0 : ctx.minVisitsRequired;
    if (Test.isRunningTest() && minVisitsRequiredTestOverride != null) {
      minimum = minVisitsRequiredTestOverride;
    }
    if (minimum <= 0) {
      return;
    }
    Integer scheduled = scheduledCount == null ? 0 : scheduledCount;
    if (scheduled < minimum) {
      throw new AuraHandledException(
        'Plan at least ' +
        minimum +
        ' visits before submitting (' +
        formatMinimumVisitRequirementDetail(ctx) +
        '). You have ' +
        scheduled +
        ' visits counted toward the minimum (including any already approved).'
      );
    }
  }

  private static String formatMinimumVisitRequirementDetail(PlanningContext ctx) {
    Decimal daily = ctx.dailyActivities == null ? 0 : ctx.dailyActivities;
    Integer days = ctx.planningWorkingDaysRemaining == null ? 0 : ctx.planningWorkingDaysRemaining;
    String monthLabel = String.isNotBlank(ctx.planMonthLabel) ? ctx.planMonthLabel : 'the plan month';
    return String.valueOf(daily) +
      ' daily activities × ' +
      days +
      ' working days in ' +
      monthLabel +
      ' (excluding your days off)';
  }

  private static PlanningWindowRange getCurrentPlanningWindowRange(
    Date today,
    PlanningWindowSettings window
  ) {
    PlanningWindowRange range = new PlanningWindowRange();
    if (today == null || window == null || !isPlanningWindowOpen(today.day(), window)) {
      return range;
    }

    if (window.wrapsMonth) {
      if (today.day() >= window.startDay) {
        range.startDate = Date.newInstance(today.year(), today.month(), window.startDay);
        Date nextMonth = today.toStartOfMonth().addMonths(1);
        range.endDate = Date.newInstance(
          nextMonth.year(),
          nextMonth.month(),
          window.endDay
        );
      } else {
        Date previousMonth = today.toStartOfMonth().addMonths(-1);
        range.startDate = Date.newInstance(
          previousMonth.year(),
          previousMonth.month(),
          window.startDay
        );
        range.endDate = Date.newInstance(today.year(), today.month(), window.endDay);
      }
      return range;
    }

    range.startDate = Date.newInstance(today.year(), today.month(), window.startDay);
    range.endDate = Date.newInstance(today.year(), today.month(), window.endDay);
    return range;
  }

  private static String formatPlanningWindowLabel(PlanningWindowSettings window) {
    if (window.wrapsMonth) {
      return formatOrdinal(window.startDay) +
        ' through the ' +
        formatOrdinal(window.endDay);
    }
    return formatOrdinal(window.startDay) + ' through ' + formatOrdinal(window.endDay);
  }

  private static String formatOrdinal(Integer day) {
    Integer mod100 = Math.mod(day, 100);
    Integer mod10 = Math.mod(day, 10);
    if (mod100 >= 11 && mod100 <= 13) {
      return String.valueOf(day) + 'th';
    }
    if (mod10 == 1) {
      return String.valueOf(day) + 'st';
    }
    if (mod10 == 2) {
      return String.valueOf(day) + 'nd';
    }
    if (mod10 == 3) {
      return String.valueOf(day) + 'rd';
    }
    return String.valueOf(day) + 'th';
  }

  private static Boolean isPlanningWindowBypassEnabled() {
    if (planningWindowBypassOverride != null) {
      return planningWindowBypassOverride;
    }
    Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getInstance();
    return settings != null && settings.Bypass_Planning_Window__c == true;
  }

  @TestVisible
  private static Boolean planHasPriorApproval(Visit_Plan__c plan) {
    return plan != null && plan.Approved_Date__c != null;
  }

  @TestVisible
  private static Boolean isAddOnlyPlan(Visit_Plan__c plan) {
    return plan != null &&
      (plan.Status__c == 'Approved' || planHasPriorApproval(plan));
  }

  private static Visit_Plan__c reloadPlan(Id planId) {
    if (planId == null) {
      return null;
    }
    return [
      SELECT
        Id,
        Status__c,
        User__c,
        Plan_Year__c,
        Plan_Month__c,
        Approved_Date__c,
        Approved_By__c,
        Submitted_Date__c,
        Manager__c
      FROM Visit_Plan__c
      WHERE Id = :planId
      LIMIT 1
    ];
  }

  /**
   * When a plan was approved (or partially materialized) and has lines without Visit__c rows,
   * reopen the header as Draft so the rep can submit and the manager can approve additions.
   */
  @TestVisible
  private static void syncPlanHeaderForPendingItems(Visit_Plan__c plan, Id repUserId) {
    syncPlanHeaderForPendingItems(plan, repUserId, null);
  }

  @TestVisible
  private static void syncPlanHeaderForPendingItems(
    Visit_Plan__c plan,
    Id repUserId,
    Set<Id> scopeAuvIds
  ) {
    if (plan == null || plan.Id == null || repUserId == null) {
      return;
    }
    Visit_Plan__c header = [
      SELECT Id, Status__c, Plan_Year__c, Plan_Month__c, Approved_Date__c, Submitted_Date__c
      FROM Visit_Plan__c
      WHERE Id = :plan.Id
      LIMIT 1
    ];
    if (header.Status__c == 'Submitted') {
      return;
    }
    if (!isAddOnlyPlan(header) && header.Status__c != 'Approved') {
      return;
    }

    List<Visit_Plan_Item__c> items;
    if (scopeAuvIds != null && !scopeAuvIds.isEmpty()) {
      items = [
        SELECT Id, Account__c, Planned_Date__c, CreatedDate, LastModifiedDate
        FROM Visit_Plan_Item__c
        WHERE
          Visit_Plan__c = :header.Id
          AND Planned_Date__c != NULL
          AND Assigned_User_Visits__c IN :scopeAuvIds
      ];
    } else if (header.Approved_Date__c != null) {
      DateTime approvalCutoff = header.Approved_Date__c;
      items = [
        SELECT Id, Account__c, Planned_Date__c, CreatedDate, LastModifiedDate
        FROM Visit_Plan_Item__c
        WHERE
          Visit_Plan__c = :header.Id
          AND Planned_Date__c != NULL
          AND (CreatedDate > :approvalCutoff OR LastModifiedDate > :approvalCutoff)
      ];
    } else {
      items = [
        SELECT Id, Account__c, Planned_Date__c, CreatedDate, LastModifiedDate
        FROM Visit_Plan_Item__c
        WHERE Visit_Plan__c = :header.Id AND Planned_Date__c != NULL
      ];
    }
    if (items.isEmpty()) {
      return;
    }

    List<Visit_Plan_Item__c> needingVisits = VisitPlanApprovalService.filterPlanItemsNeedingVisitsForPlan(
      repUserId,
      header,
      items
    );
    if (needingVisits.isEmpty()) {
      return;
    }

    if (header.Status__c != 'Draft') {
      header.Status__c = 'Draft';
      header.Submitted_Date__c = null;
      update header;
    }
  }

  private static Boolean reopenLockedPlanForTest(Visit_Plan__c plan) {
    if (!isPlanningWindowBypassEnabled() || plan == null) {
      return false;
    }
    if (plan.Status__c != 'Approved') {
      return false;
    }

    plan.Status__c = 'Draft';
    plan.Submitted_Date__c = null;
    plan.Approved_Date__c = null;
    plan.Approved_By__c = null;
    plan.Manager__c = null;
    plan.Rejection_Reason__c = null;
    update plan;
    return true;
  }

  private static Date computeNextWindowOpen(Date today, PlanningWindowSettings window) {
    if (isPlanningWindowOpen(today.day(), window)) {
      return today;
    }
    if (window.wrapsMonth) {
      return Date.newInstance(today.year(), today.month(), window.startDay);
    }
    if (today.day() < window.startDay) {
      return Date.newInstance(today.year(), today.month(), window.startDay);
    }
    Date nextMonth = today.toStartOfMonth().addMonths(1);
    return Date.newInstance(nextMonth.year(), nextMonth.month(), window.startDay);
  }

  private static String formatIsoDate(Date value) {
    if (value == null) {
      return null;
    }
    return String.valueOf(value);
  }

  public static String formatPlannedDateForUi(DateTime value) {
    if (value == null) {
      return null;
    }
    return formatIsoDate(value.dateGmt());
  }

  public static String formatPlannedDateTime(DateTime value) {
    if (value == null) {
      return null;
    }
    return formatDateTimeParts(
      value.yearGmt(),
      value.monthGmt(),
      value.dayGmt(),
      value.hourGmt(),
      value.minuteGmt()
    );
  }

  public static DateTime parsePlannedDateTime(String value) {
    if (String.isBlank(value)) {
      return null;
    }

    String normalized = value.trim().replace('T', ' ');
    List<String> parts = normalized.split(' ');
    if (parts.isEmpty()) {
      return null;
    }

    List<String> dateParts = parts[0].split('-');
    if (dateParts.size() != 3) {
      return null;
    }

    Integer hour = 9;
    Integer minute = 0;
    if (parts.size() > 1 && String.isNotBlank(parts[1])) {
      List<String> timeParts = parts[1].split(':');
      hour = Integer.valueOf(timeParts[0]);
      minute = timeParts.size() > 1 ? Integer.valueOf(timeParts[1]) : 0;
    }

    return DateTime.newInstanceGmt(
      Integer.valueOf(dateParts[0]),
      Integer.valueOf(dateParts[1]),
      Integer.valueOf(dateParts[2]),
      hour,
      minute,
      0
    );
  }

  private static String formatDateTimeParts(
    Integer year,
    Integer month,
    Integer day,
    Integer hour,
    Integer minute
  ) {
    return String.valueOf(year) +
      '-' +
      twoDigit(month) +
      '-' +
      twoDigit(day) +
      ' ' +
      twoDigit(hour) +
      ':' +
      twoDigit(minute) +
      ':00';
  }

  private static String twoDigit(Integer value) {
    String text = String.valueOf(value == null ? 0 : value);
    return text.length() == 1 ? '0' + text : text;
  }

  public class UnmaterializedVisitPlanReport {
    @AuraEnabled public Integer approvedScanned { get; set; }
    @AuraEnabled public Integer approvedReopenedToDraft { get; set; }
    @AuraEnabled public Integer submittedWithPendingVisits { get; set; }
    @AuraEnabled public List<String> notes { get; set; }

    public UnmaterializedVisitPlanReport() {
      approvedScanned = 0;
      approvedReopenedToDraft = 0;
      submittedWithPendingVisits = 0;
      notes = new List<String>();
    }
  }

  public class MaterializeApprovedPlansReport {
    @AuraEnabled public Integer approvedPlansWithMissingVisits { get; set; }
    @AuraEnabled public Boolean materializationScheduled { get; set; }
    @AuraEnabled public List<String> notes { get; set; }

    public MaterializeApprovedPlansReport() {
      approvedPlansWithMissingVisits = 0;
      materializationScheduled = false;
      notes = new List<String>();
    }
  }

  /**
   * Admin / one-off: find approved or submitted plans whose scheduled lines lack Visit__c rows.
   * When applyReopen is true, approved (or previously approved) headers move to Draft for resubmit.
   */
  public static UnmaterializedVisitPlanReport reconcileUnmaterializedVisitPlans(
    Boolean applyReopen
  ) {
    return reconcileUnmaterializedVisitPlans(applyReopen, null, null);
  }

  /**
   * Admin / recovery: enqueue visit creation for all approved plans that still lack materialized visits.
   * Optional plan year/month scopes the scan (recommended per month in large orgs).
   */
  public static MaterializeApprovedPlansReport materializeMissingVisitsForApprovedPlans(
    Boolean dryRun
  ) {
    return materializeMissingVisitsForApprovedPlans(dryRun, null, null);
  }

  public static MaterializeApprovedPlansReport materializeMissingVisitsForApprovedPlans(
    Boolean dryRun,
    Integer planYear,
    Integer planMonth
  ) {
    MaterializeApprovedPlansReport report = new MaterializeApprovedPlansReport();
    Map<Id, Visit_Plan__c> approvedWithPendingLines = loadApprovedPlansWithUnmaterializedLines(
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
    List<Id> planIds = new List<Id>(approvedWithPendingLines.keySet());
    System.enqueueJob(new VisitPlanBulkMaterializeQueueable(planIds));
    report.materializationScheduled = true;
    return report;
  }

  private static void addMaterializeNote(
    MaterializeApprovedPlansReport report,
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

  private static Map<Id, Visit_Plan__c> loadApprovedPlansWithUnmaterializedLines(
    Integer planYear,
    Integer planMonth
  ) {
    Map<String, Set<String>> materializedKeysByRepMonth = new Map<String, Set<String>>();
    Map<Id, Set<String>> materializedKeysByRepForMonth = planYear != null && planMonth != null
      ? loadMaterializedKeysByRepForCalendarMonth(planYear, planMonth)
      : null;
    List<Visit_Plan_Item__c> materializeItems = queryPlanItemsForMaterialize(
      planYear,
      planMonth
    );
    return collectPlansWithUnmaterializedLines(
      materializeItems,
      materializedKeysByRepMonth,
      materializedKeysByRepForMonth
    );
  }

  public static UnmaterializedVisitPlanReport reconcileUnmaterializedVisitPlans(
    Boolean applyReopen,
    Integer planYear,
    Integer planMonth
  ) {
    UnmaterializedVisitPlanReport report = new UnmaterializedVisitPlanReport();
    Map<Id, Visit_Plan__c> approvedWithPendingLines = loadApprovedPlansWithUnmaterializedLines(
      planYear,
      planMonth
    );

    List<Visit_Plan__c> plansToUpdate = new List<Visit_Plan__c>();
    for (Visit_Plan__c plan : approvedWithPendingLines.values()) {
      report.approvedScanned++;
      String label = formatPlanReconcileLabel(plan);
      if (applyReopen == true) {
        plan.Status__c = 'Draft';
        plan.Submitted_Date__c = null;
        plansToUpdate.add(plan);
        report.approvedReopenedToDraft++;
        addReconcileNote(report, label + ' → Draft');
      } else {
        addReconcileNote(report, label + ' (would reopen to Draft)');
      }
    }
    if (applyReopen == true && !plansToUpdate.isEmpty()) {
      update plansToUpdate;
    }

    Map<String, Set<String>> materializedKeysByRepMonth = new Map<String, Set<String>>();
    Map<Id, Set<String>> materializedKeysByRepForMonth = planYear != null && planMonth != null
      ? loadMaterializedKeysByRepForCalendarMonth(planYear, planMonth)
      : null;
    List<Visit_Plan_Item__c> submittedItems = queryPlanItemsForReconcile(
      'Submitted',
      planYear,
      planMonth
    );
    Map<Id, Visit_Plan__c> submittedWithPendingLines = collectPlansWithUnmaterializedLines(
      submittedItems,
      materializedKeysByRepMonth,
      materializedKeysByRepForMonth
    );
    for (Visit_Plan__c plan : submittedWithPendingLines.values()) {
      report.submittedWithPendingVisits++;
      addReconcileNote(
        report,
        formatPlanReconcileLabel(plan) +
          ' submitted — manager approval will create visits'
      );
    }
    return report;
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

  private static List<Visit_Plan_Item__c> queryPlanItemsForReconcile(
    String planStatus,
    Integer planYear,
    Integer planMonth
  ) {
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
          AND Visit_Plan__r.Status__c = :planStatus
          AND Visit_Plan__r.Plan_Year__c = :planYear
          AND Visit_Plan__r.Plan_Month__c = :planMonth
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
      WHERE Planned_Date__c != NULL AND Visit_Plan__r.Status__c = :planStatus
    ];
  }

  private static String formatPlanReconcileLabel(Visit_Plan__c plan) {
    return String.valueOf(plan.Plan_Year__c) +
      '-' +
      String.valueOf(plan.Plan_Month__c) +
      ' plan ' +
      plan.Id;
  }

  private static void addReconcileNote(
    UnmaterializedVisitPlanReport report,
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

  private static Map<Id, Set<String>> loadMaterializedKeysByRepForCalendarMonth(
    Integer planYear,
    Integer planMonth
  ) {
    Map<Id, Set<String>> keysByRep = new Map<Id, Set<String>>();
    if (planYear == null || planMonth == null) {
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
    for (Visit__c visit : [
      SELECT Assigned_To__c, Account__c, Visit_Date__c
      FROM Visit__c
      WHERE
        Assigned_To__c != NULL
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
    return keysByRep;
  }

  private static Map<Id, Visit_Plan__c> collectPlansWithUnmaterializedLines(
    List<Visit_Plan_Item__c> items,
    Map<String, Set<String>> materializedKeysByRepMonth,
    Map<Id, Set<String>> materializedKeysByRepForMonth
  ) {
    Map<Id, Visit_Plan__c> plansWithPending = new Map<Id, Visit_Plan__c>();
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
      if (repId == null) {
        continue;
      }
      Integer planYear = plan.Plan_Year__c == null ? null : Integer.valueOf(plan.Plan_Year__c);
      Integer planMonth = plan.Plan_Month__c == null ? null : Integer.valueOf(plan.Plan_Month__c);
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

  private class AccountPlanningRowComparator implements Comparator<AccountPlanningRow> {
    public Integer compare(AccountPlanningRow a, AccountPlanningRow b) {
      Decimal ga = a.priorityGrowth == null ? 999999 : a.priorityGrowth;
      Decimal gb = b.priorityGrowth == null ? 999999 : b.priorityGrowth;
      if (ga == gb) {
        String na = a.accountName == null ? '' : a.accountName;
        String nb = b.accountName == null ? '' : b.accountName;
        return na.compareTo(nb);
      }
      if (ga < gb) {
        return -1;
      }
      if (ga > gb) {
        return 1;
      }
      return 0;
    }
  }
}
