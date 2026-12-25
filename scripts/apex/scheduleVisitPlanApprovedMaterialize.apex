String jobName = 'Visit plan visit materialize daily';
List<CronTrigger> existing = [
  SELECT Id
  FROM CronTrigger
  WHERE CronJobDetail.Name = :jobName
];
for (CronTrigger ct : existing) {
  System.abortJob(ct.Id);
}
// 2:00 AM org time daily
System.schedule(jobName, '0 0 2 * * ?', new VisitPlanApprovedMaterializeSchedulable());
System.debug('Scheduled ' + jobName);