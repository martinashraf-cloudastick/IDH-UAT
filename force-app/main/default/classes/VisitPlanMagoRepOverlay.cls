/**
 * Supplies rep-equivalent MAGO values for manager review screens.
 */
public without sharing class VisitPlanMagoRepOverlay {

  public static void mergeRepMagoInto(
    List<VisitMonthlyPlanningService.AccountPlanningRow> targetRows,
    Id repUserId,
    Decimal planYear,
    Decimal planMonth
  ) {
    if (targetRows == null || targetRows.isEmpty() || repUserId == null || planYear == null || planMonth == null) {
      return;
    }

    Map<Id, VisitMonthlyPlanningService.AccountPlanningRow> magoByAuv = buildMagoByAuv(
      repUserId,
      Integer.valueOf(planYear),
      Integer.valueOf(planMonth)
    );

    for (VisitMonthlyPlanningService.AccountPlanningRow row : targetRows) {
      VisitMonthlyPlanningService.AccountPlanningRow magoRow = magoByAuv.get(row.assignedUserVisitsId);
      if (magoRow == null || String.isBlank(magoRow.magoDisplayLabel)) {
        continue;
      }
      row.mago = magoRow.mago;
      row.priorityGrowth = magoRow.priorityGrowth;
      row.magoDisplayLabel = magoRow.magoDisplayLabel;
    }
  }

  private static Map<Id, VisitMonthlyPlanningService.AccountPlanningRow> buildMagoByAuv(
    Id repUserId,
    Integer viewYear,
    Integer viewMonth
  ) {
    Map<Id, VisitMonthlyPlanningService.AccountPlanningRow> magoByAuv =
      new Map<Id, VisitMonthlyPlanningService.AccountPlanningRow>();

    String repCompany = VisitPlanMagoService.getRepCompanyForMago(repUserId);
    Map<Id, VisitPlanMagoService.MagoAccountKey> magoKeysByAuv =
      VisitPlanMagoService.getMagoAccountKeysByAuv(repUserId);
    Date magoCurrentMonth = Date.newInstance(viewYear, viewMonth, 1).addMonths(-1);
    Date magoPriorMonth = magoCurrentMonth.addMonths(-1);
    Map<String, VisitPlanMagoService.BrandRevenueTotals> currentTotals =
      VisitPlanMagoService.aggregateForManagerReview(
        magoKeysByAuv,
        magoCurrentMonth.year(),
        magoCurrentMonth.month()
      );
    Map<String, VisitPlanMagoService.BrandRevenueTotals> priorTotals =
      VisitPlanMagoService.aggregateForManagerReview(
        magoKeysByAuv,
        magoPriorMonth.year(),
        magoPriorMonth.month()
      );

    for (Id auvId : magoKeysByAuv.keySet()) {
      VisitPlanMagoService.MagoAccountKey magoKey = magoKeysByAuv.get(auvId);
      VisitMonthlyPlanningService.AccountPlanningRow row =
        new VisitMonthlyPlanningService.AccountPlanningRow();
      row.assignedUserVisitsId = auvId;
      row.externalIdCleanRegion = magoKey.externalIdCleanRegion;
      row.accountType = magoKey.accountType;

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
        repCompany,
        row.accountType
      );
      row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
      magoByAuv.put(row.assignedUserVisitsId, row);
    }

    return magoByAuv;
  }
}
