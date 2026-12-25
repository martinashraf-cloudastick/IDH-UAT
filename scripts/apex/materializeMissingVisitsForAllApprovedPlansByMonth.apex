// Safer for production: one plan month at a time (avoids large SOQL on all history).
Boolean dryRun = false;
Integer planYear = 2026;
Integer planMonth = 12;

VisitMonthlyPlanningService.MaterializeApprovedPlansReport report =
  VisitMonthlyPlanningService.materializeMissingVisitsForApprovedPlans(
    dryRun,
    planYear,
    planMonth
  );
System.debug(
  planYear +
    '-' +
    planMonth +
    ' approvedPlansWithMissingVisits=' +
    report.approvedPlansWithMissingVisits +
    ' materializationScheduled=' +
    report.materializationScheduled
);
for (String note : report.notes) {
  System.debug(note);
}