/**
 * Persists rep-equivalent MAGO on plan items so managers can read Sort_Growth__c
 * without live AccountTargetRevenue__c access.
 */
public without sharing class VisitPlanMagoSnapshotService {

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

    List<VisitMonthlyPlanningService.AccountPlanningRow> rows =
      VisitMonthlyPlanningService.buildAccountPlanningRowsForUser(repUserId, viewYear, viewMonth, planId);
    List<VisitMonthlyPlanningService.AccountPlanningRow> scheduledRows =
      new List<VisitMonthlyPlanningService.AccountPlanningRow>();
    for (VisitMonthlyPlanningService.AccountPlanningRow row : rows) {
      if (row != null && String.isNotBlank(row.plannedDate)) {
        scheduledRows.add(row);
      }
    }
    ensureMagoOnRows(planId, repUserId, viewYear, viewMonth, scheduledRows);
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
