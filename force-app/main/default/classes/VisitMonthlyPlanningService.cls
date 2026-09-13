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

  @TestVisible
  public static void resetTestState() {
    referenceDateOverride = null;
    planningWindowBypassOverride = null;
    planningWindowStartOverride = null;
    planningWindowEndOverride = null;
  }

  private class PlanningWindowSettings {
    public Integer startDay { get; set; }
    public Integer endDay { get; set; }
    public Boolean wrapsMonth { get; set; }
    public String label { get; set; }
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
    @AuraEnabled public Boolean windowBypassEnabled { get; set; }
    @AuraEnabled public Boolean isActivePlanningMonth { get; set; }
    @AuraEnabled public Integer windowStartDay { get; set; }
    @AuraEnabled public Integer windowEndDay { get; set; }
    @AuraEnabled public String windowLabel { get; set; }
    @AuraEnabled public List<PlanMonthRef> allowedPlanMonths { get; set; }
    @AuraEnabled public List<PlanMonthRef> browseablePlanMonths { get; set; }
    @AuraEnabled public List<String> repOffDates { get; set; }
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
    @AuraEnabled public String plannedDate { get; set; }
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

    Date planMonthStart = resolvePlanMonthStart(today, window);

    if (planMonthStart != null) {
      ctx.planYear = planMonthStart.year();
      ctx.planMonth = planMonthStart.month();
      ctx.planMonthLabel = DateTime.newInstance(planMonthStart, Time.newInstance(0, 0, 0, 0))
        .format('MMMM yyyy');
      ctx.minDate = formatIsoDate(planMonthStart);
      ctx.maxDate = formatIsoDate(planMonthStart.addMonths(1).addDays(-1));
    }

    ctx.earliestPlanDate = formatIsoDate(today.addDays(1));
    ctx.nextWindowOpenDate = formatIsoDate(computeNextWindowOpen(today, window));
    ctx.allowedPlanMonths = resolveAllowedPlanMonths(today, window);
    ctx.canEdit = ctx.windowOpen;
    return ctx;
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
    ctx.earliestPlanDate = formatIsoDate(getReferenceDate().addDays(1));
    ctx.canEdit = true;
    return ctx;
  }

  public static void validatePlanItemDates(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId
  ) {
    validateDatesInPlanMonth(lines, ctx, repUserId);
    validateNoDuplicatePlannedDateTimes(lines);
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
      windowCtx.allowedPlanMonths
    );
    VisitPlanRepOffDaysService.applyToPlanningContext(viewCtx, userId);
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
    if (plan != null) {
      result.planId = plan.Id;
      result.planStatus = plan.Status__c;
      Boolean bypassAllowsLockedEdit =
        viewCtx.isActivePlanningMonth &&
        viewCtx.windowOpen &&
        isPlanningWindowBypassEnabled() &&
        (plan.Status__c == 'Submitted' || plan.Status__c == 'Approved');
      if (bypassAllowsLockedEdit) {
        result.planStatus = 'Draft';
        viewCtx.canEdit = true;
      } else {
        viewCtx.canEdit =
          viewCtx.isActivePlanningMonth &&
          viewCtx.windowOpen &&
          (plan.Status__c == 'Draft' || plan.Status__c == 'Rejected');
      }
    } else {
      result.planStatus = 'Draft';
      viewCtx.canEdit = viewCtx.isActivePlanningMonth && viewCtx.windowOpen;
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
    Map<Id, Visit_Plan_Item__c> itemsByAuv = loadPlanItemsByAuv(planId);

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
        Visit_Plan_Item__c item = itemsByAuv.get(auv.Id);
        row.planItemId = item.Id;
        row.plannedDate = item.Planned_Date__c != null
          ? formatPlannedDateTime(item.Planned_Date__c)
          : null;
        applyStoredSortGrowth(row, item);
      }
      row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
      rows.add(row);
    }

    rows.sort(new AccountPlanningRowComparator());
    return rows;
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
    if (!isAllowedPlanMonth(planYear, planMonth, windowCtx.allowedPlanMonths)) {
      throw new AuraHandledException(
        'You can only plan visits for months in the current planning window.'
      );
    }

    PlanningContext ctx = buildPlanMonthContext(planYear, planMonth, windowCtx, userId);
    Visit_Plan__c plan = resolveEditablePlan(userId, planId, planYear, planMonth);
    validatePlannedDates(lines, ctx, userId);
    upsertPlanItems(plan.Id, lines, ctx);
    return plan;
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
    if (!isAllowedPlanMonth(planYear, planMonth, windowCtx.allowedPlanMonths)) {
      throw new AuraHandledException(
        'You can only plan visits for months in the current planning window.'
      );
    }
    if (lines == null || lines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    List<LineInput> scheduledLines = filterScheduledLines(lines);
    if (scheduledLines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    PlanningContext ctx = buildPlanMonthContext(planYear, planMonth, windowCtx, userId);
    validatePlannedDates(scheduledLines, ctx, userId);

    User rep = [SELECT Id, ManagerId FROM User WHERE Id = :userId LIMIT 1];
    if (rep.ManagerId == null) {
      throw new AuraHandledException('Your user record does not have a manager assigned.');
    }

    Visit_Plan__c plan = resolveEditablePlan(userId, planId, planYear, planMonth);
    upsertPlanItems(plan.Id, scheduledLines, ctx);
    VisitPlanMagoSnapshotService.snapshotOnSubmit(plan.Id, userId, planYear, planMonth);

    plan.Status__c = 'Submitted';
    plan.Manager__c = rep.ManagerId;
    plan.Submitted_Date__c = System.now();
    plan.Rejection_Reason__c = null;
    update plan;
    VisitPlanNotificationService.notifyManagerOnSubmit(plan.Id);
    return plan;
  }

  private static Visit_Plan__c findExistingPlan(Id userId, Integer planYear, Integer planMonth) {
    List<Visit_Plan__c> existing = [
      SELECT Id, Status__c, Plan_Year__c, Plan_Month__c, User__c
      FROM Visit_Plan__c
      WHERE
        User__c = :userId
        AND Plan_Year__c = :planYear
        AND Plan_Month__c = :planMonth
        AND Status__c IN ('Draft', 'Submitted', 'Approved', 'Rejected')
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
    return existing.isEmpty() ? null : existing[0];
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
      plan = [
        SELECT Id, Status__c, User__c, Plan_Year__c, Plan_Month__c
        FROM Visit_Plan__c
        WHERE Id = :planId
        LIMIT 1
      ];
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
    if (plan.Status__c == 'Approved') {
      throw new AuraHandledException('This plan has already been approved.');
    }
    if (plan.Status__c == 'Rejected') {
      plan.Status__c = 'Draft';
      update plan;
    }
    return plan;
  }

  private static Map<Id, Visit_Plan_Item__c> loadPlanItemsByAuv(Id planId) {
    Map<Id, Visit_Plan_Item__c> byAuv = new Map<Id, Visit_Plan_Item__c>();
    if (planId == null) {
      return byAuv;
    }
    for (Visit_Plan_Item__c item : [
      SELECT Id, Assigned_User_Visits__c, Account__c, Planned_Date__c, Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId
    ]) {
      if (item.Assigned_User_Visits__c != null) {
        byAuv.put(item.Assigned_User_Visits__c, item);
      }
    }
    return byAuv;
  }

  private static void upsertPlanItems(Id planId, List<LineInput> lines, PlanningContext ctx) {
    if (planId == null) {
      return;
    }

    Map<Id, Visit_Plan_Item__c> existingByAuv = loadPlanItemsByAuv(planId);
    List<Visit_Plan_Item__c> toUpsert = new List<Visit_Plan_Item__c>();
    Set<Id> seenAuv = new Set<Id>();

    if (lines != null) {
      for (LineInput line : lines) {
        if (line == null || line.assignedUserVisitsId == null || line.accountId == null) {
          continue;
        }
        seenAuv.add(line.assignedUserVisitsId);
        Visit_Plan_Item__c item = existingByAuv.containsKey(line.assignedUserVisitsId)
          ? existingByAuv.get(line.assignedUserVisitsId)
          : new Visit_Plan_Item__c(
              Visit_Plan__c = planId,
              Assigned_User_Visits__c = line.assignedUserVisitsId
            );
        item.Account__c = line.accountId;
        item.Planned_Date__c = String.isBlank(line.plannedDate)
          ? null
          : parsePlannedDateTime(line.plannedDate);
        item.Sort_Growth__c = line.priorityGrowth;
        toUpsert.add(item);
      }
    }

    List<Visit_Plan_Item__c> toDelete = new List<Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : existingByAuv.values()) {
      if (!seenAuv.contains(item.Assigned_User_Visits__c)) {
        toDelete.add(item);
      }
    }

    if (!toDelete.isEmpty()) {
      delete toDelete;
    }
    if (!toUpsert.isEmpty()) {
      upsert toUpsert;
    }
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
    Id repUserId
  ) {
    List<LineInput> scheduledLines = filterScheduledLines(lines);
    if (scheduledLines.isEmpty()) {
      return;
    }
    validateDatesInPlanMonth(scheduledLines, ctx, repUserId);
    validateNoDuplicatePlannedDateTimes(scheduledLines);
  }

  private static void validateNoDuplicatePlannedDateTimes(List<LineInput> lines) {
    if (lines == null || lines.isEmpty()) {
      return;
    }

    Set<String> usedSlots = new Set<String>();
    for (LineInput line : lines) {
      if (line == null || String.isBlank(line.plannedDate)) {
        continue;
      }
      DateTime plannedDateTime = parsePlannedDateTime(line.plannedDate);
      if (plannedDateTime == null) {
        continue;
      }
      String slotKey = formatPlannedDateTime(plannedDateTime);
      if (usedSlots.contains(slotKey)) {
        throw new AuraHandledException(
          'Two accounts cannot be scheduled for the same day and time. Please choose a different time.'
        );
      }
      usedSlots.add(slotKey);
    }
  }

  private static void validateDatesInPlanMonth(
    List<LineInput> lines,
    PlanningContext ctx,
    Id repUserId
  ) {
    Date minDate = Date.valueOf(ctx.minDate);
    Date maxDate = Date.valueOf(ctx.maxDate);
    Date earliestPlanDate = String.isNotBlank(ctx.earliestPlanDate)
      ? Date.valueOf(ctx.earliestPlanDate)
      : getReferenceDate().addDays(1);
    Set<String> repOffDates = repUserId != null
      ? new Set<String>(VisitPlanRepOffDaysService.getRepOffDates(repUserId, minDate, maxDate))
      : new Set<String>();
    for (LineInput line : lines) {
      DateTime plannedDateTime = parsePlannedDateTime(line.plannedDate);
      if (plannedDateTime == null) {
        continue;
      }
      Date plannedDate = plannedDateTime.dateGmt();
      if (plannedDate < earliestPlanDate) {
        throw new AuraHandledException('Visits can only be planned for future dates.');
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

  private static Date resolvePlanMonthStart(Date today, PlanningWindowSettings window) {
    if (window.wrapsMonth && today.day() >= window.startDay) {
      return today.toStartOfMonth().addMonths(1);
    }
    return today.toStartOfMonth();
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
        WHERE User__c = :userId AND Plan_Year__c != NULL AND Plan_Month__c != NULL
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

  private static void applyWindowContext(PlanningContext target, PlanningContext windowCtx) {
    target.windowOpen = windowCtx.windowOpen;
    target.windowBypassEnabled = windowCtx.windowBypassEnabled;
    target.nextWindowOpenDate = windowCtx.nextWindowOpenDate;
    target.earliestPlanDate = windowCtx.earliestPlanDate;
    target.windowStartDay = windowCtx.windowStartDay;
    target.windowEndDay = windowCtx.windowEndDay;
    target.windowLabel = windowCtx.windowLabel;
    target.allowedPlanMonths = windowCtx.allowedPlanMonths;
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
    return ctx;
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

  private static Boolean reopenLockedPlanForTest(Visit_Plan__c plan) {
    if (!isPlanningWindowBypassEnabled() || plan == null) {
      return false;
    }
    if (plan.Status__c != 'Submitted' && plan.Status__c != 'Approved') {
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
