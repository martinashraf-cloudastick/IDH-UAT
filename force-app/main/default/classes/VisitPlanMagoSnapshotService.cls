/**
 * Persists rep-equivalent MAGO on plan items so managers can read Sort_Growth__c
 * without live AccountTargetRevenue__c access.
 */
public without sharing class VisitPlanMagoSnapshotService {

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

      recomputeRowMago(row, repUserId, viewYear, viewMonth);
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
    ensureMagoOnRows(planId, repUserId, viewYear, viewMonth, rows);
  }

  private static void recomputeRowMago(
    VisitMonthlyPlanningService.AccountPlanningRow row,
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    Map<Id, VisitPlanMagoService.MagoAccountKey> keysByAuv =
      VisitPlanMagoService.getMagoAccountKeysByAuv(repUserId);
    VisitPlanMagoService.MagoAccountKey key = keysByAuv.get(row.assignedUserVisitsId);
    if (key == null) {
      return;
    }

    String repCompany = VisitPlanMagoService.getRepCompanyForMago(repUserId);
    String regionForMago = key.externalIdCleanRegion;
    String accountTypeForMago = key.accountType;
    String extKey = VisitPlanMagoService.normalizeExtId(regionForMago);

    Date magoCurrentMonth = Date.newInstance(viewYear, viewMonth, 1).addMonths(-1);
    Date magoPriorMonth = magoCurrentMonth.addMonths(-1);
    Map<String, VisitPlanMagoService.BrandRevenueTotals> currentTotals =
      VisitPlanMagoService.aggregateForManagerReview(
        keysByAuv,
        magoCurrentMonth.year(),
        magoCurrentMonth.month()
      );
    Map<String, VisitPlanMagoService.BrandRevenueTotals> priorTotals =
      VisitPlanMagoService.aggregateForManagerReview(
        keysByAuv,
        magoPriorMonth.year(),
        magoPriorMonth.month()
      );

    VisitPlanMagoService.BrandRevenueTotals current = extKey != null && currentTotals.containsKey(extKey)
      ? currentTotals.get(extKey)
      : new VisitPlanMagoService.BrandRevenueTotals();
    VisitPlanMagoService.BrandRevenueTotals prior = extKey != null && priorTotals.containsKey(extKey)
      ? priorTotals.get(extKey)
      : new VisitPlanMagoService.BrandRevenueTotals();

    row.mago = VisitPlanMagoService.computeGrowth(current, prior);
    row.priorityGrowth = VisitPlanMagoService.computePriorityGrowth(
      row.mago,
      repCompany,
      accountTypeForMago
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
