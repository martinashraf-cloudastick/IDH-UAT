// UAT cutover: (1) sync AU-for Visits from commission AU, (2) full hierarchy sharing rebuild.
// Run once as admin. Monitor Setup → Apex Jobs until complete.
Database.executeBatch(new AuVisitsRelRefreshBatch(), 100);
// After relationship refresh, run AssignedUserVisitsSharingBatch manually if needed (not chained in finish()).
// After jobs complete, run scripts/apex/runSharingRecalculationUat.apex for full visit/account/activity rebuild.
System.debug('Started AuVisitsRelRefreshBatch (chains AUV sharing). Run runSharingRecalculationUat.apex when finished if needed.');