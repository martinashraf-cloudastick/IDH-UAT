try {
  Database.query('SELECT AlMokhtabarWalkInRevenue__c FROM AccountTargetRevenue__c LIMIT 0');
  System.debug('WALKIN_LIMIT0_OK');
} catch (Exception e) {
  System.debug('WALKIN_LIMIT0_FAIL: ' + e.getMessage());
}
try {
  Database.query('SELECT AlMokhtabar_Revenue__c FROM AccountTargetRevenue__c LIMIT 0');
  System.debug('REV_LIMIT0_OK');
} catch (Exception e) {
  System.debug('REV_LIMIT0_FAIL: ' + e.getMessage());
}
