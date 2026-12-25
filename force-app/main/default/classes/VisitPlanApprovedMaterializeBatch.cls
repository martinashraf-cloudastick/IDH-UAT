/**
 * Scans approved visit plans month-by-month and enqueues visit materialization where missing.
 */
public without sharing class VisitPlanApprovedMaterializeBatch implements Database.Batchable<VisitMonthlyPlanningService.PlanMonthRef> {
  @TestVisible
  private static List<VisitMonthlyPlanningService.PlanMonthRef> planMonthsOverride;

  public Iterable<VisitMonthlyPlanningService.PlanMonthRef> start(
    Database.BatchableContext context
  ) {
    if (planMonthsOverride != null) {
      return planMonthsOverride;
    }
    List<VisitMonthlyPlanningService.PlanMonthRef> months = new List<VisitMonthlyPlanningService.PlanMonthRef>();
    Integer anchorYear = Date.today().year();
    for (Integer year = anchorYear - 1; year <= anchorYear + 1; year++) {
      for (Integer month = 1; month <= 12; month++) {
        VisitMonthlyPlanningService.PlanMonthRef ref = new VisitMonthlyPlanningService.PlanMonthRef();
        ref.year = year;
        ref.month = month;
        ref.label = year + '-' + month;
        months.add(ref);
      }
    }
    return months;
  }

  public void execute(
    Database.BatchableContext context,
    List<VisitMonthlyPlanningService.PlanMonthRef> scope
  ) {
    if (scope == null || scope.isEmpty() || scope[0] == null) {
      return;
    }
    VisitMonthlyPlanningService.PlanMonthRef monthRef = scope[0];
    VisitPlanMaterializeScan.materializeMissingVisitsForApprovedPlans(
      false,
      monthRef.year,
      monthRef.month
    );
  }

  public void finish(Database.BatchableContext context) {
  }
}