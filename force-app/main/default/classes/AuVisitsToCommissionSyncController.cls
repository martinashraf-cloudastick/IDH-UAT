public with sharing class AuVisitsToCommissionSyncController {

  @AuraEnabled(cacheable=true)
  public static Boolean canCopyVisitsToCommission() {
    return Schema.sObjectType.Assigned_User_Visits__c.isAccessible() &&
      Schema.sObjectType.Assigned_User__c.isAccessible() &&
      Schema.sObjectType.Assigned_User__c.isCreateable() &&
      Schema.sObjectType.Assigned_User__c.isUpdateable();
  }

  @AuraEnabled
  public static AuVisitsToCommissionSyncService.SyncResult copyVisitsToCommission() {
    if (!canCopyVisitsToCommission()) {
      throw new AuraHandledException(
        'You do not have permission to copy Assigned User Visits to Assigned User (commission).'
      );
    }
    try {
      return AuVisitsToCommissionSyncService.syncActiveVisitsToCommission();
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }
}
