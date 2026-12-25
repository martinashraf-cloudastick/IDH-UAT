// One-off (sandbox / small orgs): reopen approved plans with lines that lack auto-planned visits.
// Production: use reconcileVisitPlansMissingVisitsByMonth.apex per Plan_Year__c / Plan_Month__c.
VisitMonthlyPlanningService.UnmaterializedVisitPlanReport report =
  VisitMonthlyPlanningService.reconcileUnmaterializedVisitPlans(true);
System.debug('approvedScanned=' + report.approvedScanned);
System.debug('approvedReopenedToDraft=' + report.approvedReopenedToDraft);
System.debug('submittedWithPendingVisits=' + report.submittedWithPendingVisits);
for (String note : report.notes) {
  System.debug(note);
}