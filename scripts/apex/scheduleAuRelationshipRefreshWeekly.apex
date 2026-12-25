// Weekly commission AU → AU-for Visits refresh (Friday 03:30 org default time, after sharing).
String jobName = 'IDH AU Relationship Refresh Nightly';
List<CronTrigger> existing = [
  SELECT Id
  FROM CronTrigger
  WHERE CronJobDetail.Name = :jobName
];
for (CronTrigger ct : existing) {
  System.abortJob(ct.Id);
}
String cron = '0 30 3 ? * FRI';
System.schedule(jobName, cron, new AuVisitsRelRefreshScheduler());
System.debug('Scheduled ' + jobName + ' weekly Friday 03:30: ' + cron);