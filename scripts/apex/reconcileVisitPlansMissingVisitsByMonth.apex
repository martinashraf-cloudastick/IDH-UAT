// Run per plan month in production (avoids governor limits). Adjust year/month or repeat for each month.
Integer planYear = 2026;
Integer planMonth = 12;
Boolean applyReopen = true;

VisitMonthlyPlanningService.UnmaterializedVisitPlanReport report =
  VisitMonthlyPlanningService.reconcileUnmaterializedVisitPlans(applyReopen, planYear, planMonth);
System.debug(
  planYear +
    '-' +
    planMonth +
    ' approvedScanned=' +
    report.approvedScanned +
    ' reopened=' +
    report.approvedReopenedToDraft +
    ' submittedPending=' +
    report.submittedWithPendingVisits
);
for (String note : report.notes) {
  System.debug(note);
}