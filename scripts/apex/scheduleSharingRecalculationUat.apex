// Schedule weekly hierarchy sharing (Friday 03:00 org time).
// Setup → Apex Jobs: confirm job name "IDH Sharing Recalculation Nightly".
String jobName = 'IDH Sharing Recalculation Nightly';
List<CronTrigger> existing = [
    SELECT Id, CronJobDetail.Name
    FROM CronTrigger
    WHERE CronJobDetail.Name = :jobName
];
if (!existing.isEmpty()) {
    System.abortJob(existing[0].Id);
}
String cron = '0 0 3 ? * FRI';
System.schedule(jobName, cron, new SharingRecalculationScheduler());
System.debug('Scheduled ' + jobName + ' with cron ' + cron);