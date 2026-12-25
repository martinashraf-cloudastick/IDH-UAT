System.debug('etcRows=' + [SELECT COUNT() FROM Employee_Time_Card__c]);
System.debug(
  'etcActive=' +
    [
      SELECT COUNT()
      FROM Employee_Time_Card__c
      WHERE Employee__c != NULL AND Employee__r.IsActive = TRUE
    ]
);
for (AggregateResult ar : [
  SELECT Employee__c empId, Employee__r.Name empName
  FROM Employee_Time_Card__c
  WHERE Employee__c != NULL AND Employee__r.IsActive = TRUE
  GROUP BY Employee__c, Employee__r.Name
  ORDER BY Employee__r.Name ASC
  LIMIT 500
]) {
  System.debug(
    'ag=' + ar.get('empName') + ' | ' + ar.get('empId')
  );
}
List<EmployeeTimeCardPaceController.FilterOption> opts =
  EmployeeTimeCardPaceTeamQuery.loadUserFilterOptions();
System.debug('opts=' + opts.size());
for (EmployeeTimeCardPaceController.FilterOption o : opts) {
  System.debug(o.label + ' | ' + o.value);
}
for (Employee_Time_Card__c c : [
  SELECT Employee__r.Name
  FROM Employee_Time_Card__c
  LIMIT 25
]) {
  System.debug('card=' + c.Employee__r.Name);
}