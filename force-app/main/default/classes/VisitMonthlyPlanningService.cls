/**
 * Core business logic for monthly visit planning.
 */
public with sharing class VisitMonthlyPlanningService {

  @TestVisible
  private static Date referenceDateOverride;

  public static void setReferenceDateForTest(Date value) {
    referenceDateOverride = value;
  }

  private static Date getReferenceDate() {
    return referenceDateOverride != null ? referenceDateOverride : Date.today();
  }

  public class PlanningContext {
    @AuraEnabled public Boolean windowOpen { get; set; }
    @AuraEnabled public Integer planYear { get; set; }
    @AuraEnabled public Integer planMonth { get; set; }
    @AuraEnabled public String planMonthLabel { get; set; }
    @AuraEnabled public String minDate { get; set; }
    @AuraEnabled public String maxDate { get; set; }
    @AuraEnabled public String nextWindowOpenDate { get; set; }
    @AuraEnabled public Boolean canEdit { get; set; }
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
    PlanningContext ctx = new PlanningContext();
    ctx.windowOpen = day >= 23 || day <= 7;

    Date planMonthStart;
    if (day >= 23) {
      planMonthStart = today.toStartOfMonth().addMonths(1);
    } else if (day <= 7) {
      planMonthStart = today.toStartOfMonth();
    }

    if (planMonthStart != null) {
      ctx.planYear = planMonthStart.year();
      ctx.planMonth = planMonthStart.month();
      ctx.planMonthLabel = DateTime.newInstance(planMonthStart, Time.newInstance(0, 0, 0, 0))
        .format('MMMM yyyy');
      ctx.minDate = formatIsoDate(planMonthStart);
      ctx.maxDate = formatIsoDate(planMonthStart.addMonths(1).addDays(-1));
    }

    ctx.nextWindowOpenDate = formatIsoDate(computeNextWindowOpen(today));
    ctx.canEdit = ctx.windowOpen;
    return ctx;
  }

  public static PlanningDataResult loadPlanningData(Id userId) {
    if (userId == null) {
      userId = UserInfo.getUserId();
    }

    PlanningDataResult result = new PlanningDataResult();
    result.context = buildPlanningContext(getReferenceDate());
    result.accounts = new List<AccountPlanningRow>();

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

    if (result.context.planYear == null || result.context.planMonth == null) {
      return result;
    }

    Visit_Plan__c plan = findExistingPlan(
      userId,
      result.context.planYear,
      result.context.planMonth
    );
    if (plan != null) {
      result.planId = plan.Id;
      result.planStatus = plan.Status__c;
      result.context.canEdit =
        result.context.windowOpen &&
        (plan.Status__c == 'Draft' || plan.Status__c == 'Rejected');
    } else {
      result.planStatus = 'Draft';
      result.context.canEdit = result.context.windowOpen;
    }

    Map<Id, Visit_Plan_Item__c> itemsByAuv = loadPlanItemsByAuv(result.planId);

    Date magoCurrentMonth = Date.newInstance(result.context.planYear, result.context.planMonth, 1)
      .addMonths(-1);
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
        row.plannedDate = item.Planned_Date__c != null ? formatIsoDate(item.Planned_Date__c) : null;
      }
      rows.add(row);
    }

    rows.sort(new AccountPlanningRowComparator());
    result.accounts = rows;
    return result;
  }

  public static Visit_Plan__c saveDraft(Id userId, Id planId, List<LineInput> lines) {
    PlanningContext ctx = buildPlanningContext(getReferenceDate());
    if (!ctx.windowOpen) {
      throw new AuraHandledException('Visit planning is not open. The window is from the 23rd through the 7th.');
    }

    Visit_Plan__c plan = resolveEditablePlan(userId, planId, ctx.planYear, ctx.planMonth);
    upsertPlanItems(plan.Id, lines, ctx);
    return plan;
  }

  public static Visit_Plan__c submitPlan(Id userId, Id planId, List<LineInput> lines) {
    PlanningContext ctx = buildPlanningContext(getReferenceDate());
    if (!ctx.windowOpen) {
      throw new AuraHandledException('Visit planning is not open. The window is from the 23rd through the 7th.');
    }
    if (lines == null || lines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    List<LineInput> scheduledLines = filterScheduledLines(lines);
    if (scheduledLines.isEmpty()) {
      throw new AuraHandledException('Add at least one planned visit before submitting.');
    }

    validateDatesInPlanMonth(scheduledLines, ctx);

    User rep = [SELECT Id, ManagerId FROM User WHERE Id = :userId LIMIT 1];
    if (rep.ManagerId == null) {
      throw new AuraHandledException('Your user record does not have a manager assigned.');
    }

    Visit_Plan__c plan = resolveEditablePlan(userId, planId, ctx.planYear, ctx.planMonth);
    upsertPlanItems(plan.Id, scheduledLines, ctx);

    plan.Status__c = 'Submitted';
    plan.Manager__c = rep.ManagerId;
    plan.Submitted_Date__c = System.now();
    plan.Rejection_Reason__c = null;
    update plan;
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
          : Date.valueOf(line.plannedDate);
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

  private static void validateDatesInPlanMonth(List<LineInput> lines, PlanningContext ctx) {
    Date minDate = Date.valueOf(ctx.minDate);
    Date maxDate = Date.valueOf(ctx.maxDate);
    for (LineInput line : lines) {
      Date planned = Date.valueOf(line.plannedDate);
      if (planned < minDate || planned > maxDate) {
        throw new AuraHandledException(
          'Planned dates must fall within ' + ctx.planMonthLabel + ' only.'
        );
      }
    }
  }

  private static Date computeNextWindowOpen(Date today) {
    if (today.day() >= 23 || today.day() <= 7) {
      return today;
    }
    if (today.day() > 7 && today.day() < 23) {
      return Date.newInstance(today.year(), today.month(), 23);
    }
    return today.addDays(1);
  }

  private static String formatIsoDate(Date value) {
    if (value == null) {
      return null;
    }
    return String.valueOf(value);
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
