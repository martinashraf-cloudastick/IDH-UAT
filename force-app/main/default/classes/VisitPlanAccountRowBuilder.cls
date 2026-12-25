/**
 * Builds visit-plan account rows with MAGO values using the rep's company context.
 * Runs without sharing so managers see the same MAGO% reps see on their planning screen.
 */
public without sharing class VisitPlanAccountRowBuilder {

  public static List<VisitMonthlyPlanningService.AccountPlanningRow> build(
    Id userId,
    Integer viewYear,
    Integer viewMonth,
    Id planId
  ) {
    Map<Id, Visit_Plan_Item__c> itemsByAuv = loadPlanItemsByAuv(planId);

    String repCompany = VisitPlanMagoService.getRepCompanyForMago(userId);
    Map<Id, VisitPlanMagoService.MagoAccountKey> magoKeysByAuv =
      VisitPlanMagoService.getMagoAccountKeysByAuv(userId);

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

    List<VisitMonthlyPlanningService.AccountPlanningRow> rows =
      new List<VisitMonthlyPlanningService.AccountPlanningRow>();
    for (Assigned_User_Visits__c auv : assignments) {
      VisitMonthlyPlanningService.AccountPlanningRow row =
        new VisitMonthlyPlanningService.AccountPlanningRow();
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

      VisitPlanMagoService.MagoAccountKey magoKey = magoKeysByAuv.get(auv.Id);
      String regionForMago = magoKey != null
        ? magoKey.externalIdCleanRegion
        : row.externalIdCleanRegion;
      String accountTypeForMago = magoKey != null ? magoKey.accountType : row.accountType;
      String extKey = VisitPlanMagoService.normalizeExtId(regionForMago);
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
        accountTypeForMago
      );
      if (itemsByAuv.containsKey(auv.Id)) {
        Visit_Plan_Item__c item = itemsByAuv.get(auv.Id);
        row.planItemId = item.Id;
        row.plannedDate = item.Planned_Date__c != null
          ? VisitMonthlyPlanningService.formatPlannedDateForUi(item.Planned_Date__c)
          : null;
        applyStoredSortGrowth(row, item);
      }
      row.magoDisplayLabel = VisitPlanMagoService.formatMagoDisplay(row.priorityGrowth);
      rows.add(row);
    }

    VisitMonthlyPlanningService.applyMaterializedPlannedDatesToRows(
      rows,
      userId,
      viewYear,
      viewMonth
    );

    rows.sort(new AccountPlanningRowComparator());
    return rows;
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

  private static void applyStoredSortGrowth(
    VisitMonthlyPlanningService.AccountPlanningRow row,
    Visit_Plan_Item__c item
  ) {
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

  private class AccountPlanningRowComparator implements Comparator<VisitMonthlyPlanningService.AccountPlanningRow> {
    public Integer compare(
      VisitMonthlyPlanningService.AccountPlanningRow a,
      VisitMonthlyPlanningService.AccountPlanningRow b
    ) {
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
