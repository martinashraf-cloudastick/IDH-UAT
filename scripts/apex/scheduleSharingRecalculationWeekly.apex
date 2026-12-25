// Weekly hierarchy sharing (Friday 03:00 org default time).
String jobName = 'IDH Sharing Recalculation Nightly';
List<CronTrigger> existing = [
  SELECT Id
  FROM CronTrigger
  WHERE CronJobDetail.Name = :jobName
];
for (CronTrigger ct : existing) {
  System.abortJob(ct.Id);
}
// Seconds Minutes Hours Day-of-month Month Day-of-week
String cron = '0 0 3 ? * FRI';
System.schedule(jobName, cron, new SharingRecalculationScheduler());
System.debug('Scheduled ' + jobName + ' weekly Friday 03:00: ' + cron);