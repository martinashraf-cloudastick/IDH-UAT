// Scans approved plans whose lines lack Planned (Automatically) visits and enqueues materialization.
// Set dryRun = true first to see counts/notes without enqueueing jobs.
Boolean dryRun = false;
Integer planYear = null;
Integer planMonth = null;

VisitMonthlyPlanningService.MaterializeApprovedPlansReport report =
  VisitMonthlyPlanningService.materializeMissingVisitsForApprovedPlans(
    dryRun,
    planYear,
    planMonth
  );
System.debug(
  'approvedPlansWithMissingVisits=' +
    report.approvedPlansWithMissingVisits +
    ' materializationScheduled=' +
    report.materializationScheduled
);
for (String note : report.notes) {
  System.debug(note);
}