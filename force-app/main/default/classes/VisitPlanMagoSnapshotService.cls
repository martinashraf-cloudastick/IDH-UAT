/**
 * Persists rep-equivalent MAGO on plan items so managers can read Sort_Growth__c
 * without live AccountTargetRevenue__c access.
 */
public without sharing class VisitPlanMagoSnapshotService {

  @TestVisible
  private static Boolean skipSnapshotForTest;

  public static void setSkipSnapshotForTest(Boolean value) {
    skipSnapshotForTest = value;
  }

  private class MagoRecomputeBatch {
    public Map<Id, VisitPlanMagoService.MagoAccountKey> keysByAuv;
    public String repCompany;
    public Map<String, VisitPlanMagoService.BrandRevenueTotals> currentTotals;
    public Map<String, VisitPlanMagoService.BrandRevenueTotals> priorTotals;
  }

  public static void ensureMagoOnRows(
    Id planId,
    Id repUserId,
    Integer viewYear,
    Integer viewMonth,
    List<VisitMonthlyPlanningService.AccountPlanningRow> rows
  ) {
    if (planId == null || repUserId == null || rows == null || rows.isEmpty()) {
      return;
    }

    Map<Id, Visit_Plan_Item__c> itemsByAuv = loadItemsByAuv(planId);
    List<Visit_Plan_Item__c> toUpsert = new List<Visit_Plan_Item__c>();
    MagoRecomputeBatch magoBatch = null;

    for (VisitMonthlyPlanningService.AccountPlanningRow row : rows) {
      applyStoredMago(row, itemsByAuv.get(row.assignedUserVisitsId));
      if (!isMagoMissing(row)) {
        continue;
      }

      Visit_Plan_Item__c item = itemsByAuv.get(row.assignedUserVisitsId);
      if (item == null) {
        item = new Visit_Plan_Item__c(
          Visit_Plan__c = planId,
          Assigned_User_Visits__c = row.assignedUserVisitsId,
          Account__c = row.accountId
        );
        itemsByAuv.put(row.assignedUserVisitsId, item);
      }
      if (item.Sort_Growth__c != null && item.Sort_Growth__c < VisitPlanMagoService.getSortLastPlaceholder()) {
        applyStoredMago(row, item);
        continue;
      }

      if (magoBatch == null) {
        magoBatch = buildMagoRecomputeBatch(repUserId, viewYear, viewMonth);
      }
      recomputeRowMago(row, magoBatch);
      if (isMagoMissing(row)) {
        continue;
      }

      item.Sort_Growth__c = row.priorityGrowth;
      toUpsert.add(item);
    }

    if (!toUpsert.isEmpty()) {
      upsert toUpsert;
    }
  }

  public static void snapshotOnSubmit(
    Id planId,
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    if (planId == null || repUserId == null) {
      return;
    }
    if (Test.isRunningTest() && skipSnapshotForTest != false) {
      return;
    }

    List<Visit_Plan_Item__c> scheduledItems = [
      SELECT Id, Assigned_User_Visits__c, Account__c, Planned_Date__c, Sort_Growth__c
      FROM Visit_Plan_Item__c
      WHERE Visit_Plan__c = :planId AND Planned_Date__c != NULL
    ];
    if (scheduledItems.isEmpty()) {
      return;
    }

    List<Visit_Plan_Item__c> itemsNeedingMago = new List<Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : scheduledItems) {
      if (needsMagoRecompute(item.Sort_Growth__c)) {
        itemsNeedingMago.add(item);
      }
    }
    if (itemsNeedingMago.isEmpty()) {
      return;
    }

    List<VisitMonthlyPlanningService.AccountPlanningRow> scheduledRows =
      buildRowsForScheduledItems(repUserId, viewYear, viewMonth, itemsNeedingMago);
    ensureMagoOnRows(planId, repUserId, viewYear, viewMonth, scheduledRows);
  }

  private static Boolean needsMagoRecompute(Decimal sortGrowth) {
    return sortGrowth == null ||
      sortGrowth >= VisitPlanMagoService.getSortLastPlaceholder();
  }

  private static List<VisitMonthlyPlanningService.AccountPlanningRow> buildRowsForScheduledItems(
    Id repUserId,
    Integer viewYear,
    Integer viewMonth,
    List<Visit_Plan_Item__c> scheduledItems
  ) {
    Set<Id> auvIds = new Set<Id>();
    Map<Id, Visit_Plan_Item__c> itemByAuv = new Map<Id, Visit_Plan_Item__c>();
    for (Visit_Plan_Item__c item : scheduledItems) {
      if (item.Assigned_User_Visits__c != null) {
        auvIds.add(item.Assigned_User_Visits__c);
        itemByAuv.put(item.Assigned_User_Visits__c, item);
      }
    }
    if (auvIds.isEmpty()) {
      return new List<VisitMonthlyPlanningService.AccountPlanningRow>();
    }

    List<Assigned_User_Visits__c> assignments = [
      SELECT
        Id,
        Account__c,
        Account__r.External_Id_Clean_Region__c,
        Account__r.AccountType__c
      FROM Assigned_User_Visits__c
      WHERE Id IN :auvIds
    ];

    List<VisitMonthlyPlanningService.AccountPlanningRow> rows =
      new List<VisitMonthlyPlanningService.AccountPlanningRow>();
    for (Assigned_User_Visits__c auv : assignments) {
      Visit_Plan_Item__c item = itemByAuv.get(auv.Id);
      if (item == null) {
        continue;
      }
      VisitMonthlyPlanningService.AccountPlanningRow row =
        new VisitMonthlyPlanningService.AccountPlanningRow();
      row.assignedUserVisitsId = auv.Id;
      row.accountId = auv.Account__c;
      row.accountType = auv.Account__r != null ? auv.Account__r.AccountType__c : null;
      row.externalIdCleanRegion = auv.Account__r != null
        ? auv.Account__r.External_Id_Clean_Region__c
        : null;
      row.plannedDate = item.Planned_Date__c != null
        ? String.valueOf(item.Planned_Date__c.dateGmt())
        : null;
      applyStoredMago(row, item);
      rows.add(row);
    }
    return rows;
  }

  private static MagoRecomputeBatch buildMagoRecomputeBatch(
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    MagoRecomputeBatch batch = new MagoRecomputeBatch();
    batch.keysByAuv = VisitPlanMagoService.getMagoAccountKeysByAuv(repUserId);
    batch.repCompany = VisitPlanMagoService.getRepCompanyForMago(repUserId);
    Date magoCurrentMonth = Date.newInstance(viewYear, viewMonth, 1).addMonths(-1);
    Date magoPriorMonth = magoCurrentMonth.addMonths(-1);
    batch.currentTotals = VisitPlanMagoService.aggregateForManagerReview(
      batch.keysByAuv,
      magoCurrentMonth.year(),
      magoCurrentMonth.month()
    );
    batch.priorTotals = VisitPlanMagoService.aggregateForManagerReview(
      batch.keysByAuv,
      magoPriorMonth.year(),
      magoPriorMonth.month()
    );
    return batch;
  }

  private static void recomputeRowMago(
    VisitMonthlyPlanningService.AccountPlanningRow row,
    MagoRecomputeBatch batch
  ) {
    if (row == null || batch == null || batch.keysByAuv == null) {
      return;
    }

    VisitPlanMagoService.MagoAccountKey key = batch.keysByAuv.get(row.assignedUserVisitsId);
    if (key == null) {
      return;
    }

    String extKey = VisitPlanMagoService.normalizeExtId(key.externalIdCleanRegion);
    VisitPlanMagoService.BrandRevenueTotals current = extKey != null &&
      batch.currentTotals != null &&
      batch.currentTotals.containsKey(extKey)
      ? batch.currentTotals.get(extKey)
      : new VisitPlanMagoService.BrandRevenueTotals();
    VisitPlanMagoService.BrandRevenueTotals prior = extKey != null &&
      batch.priorTotals != null &&
      batch.priorTotals.containsKey(extKey)
      ? batch.priorTotals.get(extKey)
      : new VisitPlanMagoService.BrandRevenueTotals();

    row.mago = VisitPlanMagoService.computeGrowth(current, prior);
    row.priorityGrowth = VisitPlanMagoService.computePriorityGrowth(
      row.mago,
      batch.repCompany,
      key.accountType
    );
    row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
  }

  private static void applyStoredMago(
    VisitMonthlyPlanningService.AccountPlanningRow row,
    Visit_Plan_Item__c item
  ) {
    if (
      item == null ||
      item.Sort_Growth__c == null ||
      item.Sort_Growth__c >= VisitPlanMagoService.getSortLastPlaceholder()
    ) {
      return;
    }
    if (
      row.priorityGrowth == null ||
      row.priorityGrowth >= VisitPlanMagoService.getSortLastPlaceholder()
    ) {
      row.priorityGrowth = item.Sort_Growth__c;
      row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
    }
  }

  private static Boolean isMagoMissing(VisitMonthlyPlanningService.AccountPlanningRow row) {
    return row == null ||
      row.magoDisplayLabel == null ||
      row.priorityGrowth == null ||
      row.priorityGrowth >= VisitPlanMagoService.getSortLastPlaceholder();
  }

  private static Map<Id, Visit_Plan_Item__c> loadItemsByAuv(Id planId) {
    Map<Id, Visit_Plan_Item__c> byAuv = new Map<Id, Visit_Plan_Item__c>();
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
}
