public class AssignedUsersTriggerHandler {

  public static void handle(
    System.TriggerOperation operationType,
    List<Assigned_User__c> oldRecords,
    List<Assigned_User__c> newRecords,
    Map<Id, Assigned_User__c> oldMap,
    Map<Id, Assigned_User__c> newMap
  ) {
    Trigger_Enabler__c triggerEnablerSettings =
      Trigger_Enabler__c.getValues('Assigned_User__c');
    if (triggerEnablerSettings == null) {
      triggerEnablerSettings = new Trigger_Enabler__c(
        Is_Before_Insert__c = true,
        Is_After_Insert__c = true,
        Is_Before_Update__c = true,
        Is_After_Update__c = true,
        Is_After_Delete__c = true
      );
    }
  if (operationType == System.TriggerOperation.BEFORE_INSERT
        && triggerEnablerSettings.Is_Before_Insert__c) {
      isBeforeInsert(oldRecords, newRecords, oldMap, newMap);
  } else if (operationType == System.TriggerOperation.AFTER_INSERT
        && triggerEnablerSettings.Is_After_Insert__c) {
      isAfterInsert(oldRecords, newRecords, oldMap, newMap);
  } else if (operationType == System.TriggerOperation.BEFORE_UPDATE
        && triggerEnablerSettings.Is_Before_Update__c) {
      isBeforeUpdate(oldRecords, newRecords, oldMap, newMap);
  } else if (operationType == System.TriggerOperation.AFTER_UPDATE
        && triggerEnablerSettings.Is_After_Update__c) {
      isAfterUpdate(oldRecords, newRecords, oldMap, newMap);
  } else if (operationType == System.TriggerOperation.AFTER_DELETE
        && triggerEnablerSettings.Is_After_Delete__c) {
      isAfterDelete(oldRecords);
    }
  }

  public static void isAfterInsert(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      AssignedUserHelperClass.giveAccess(newRecords);
      AssignedUserHelperClass.giveAssignedUserAccess(newRecords);
      if (AssignedUserVisitsSyncService.isAutoSyncFromCommissionEnabled()) {
        AssignedUserVisitsSyncService.syncFromAssignedUsers(newRecords);
      }
  }
  
  public static void isBeforeInsert(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      AssignedUserAssignmentValidator.validateBeforeSave(newRecords, null);
  }

  public static void isBeforeUpdate(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      AssignedUserAssignmentValidator.validateBeforeSave(newRecords, oldMap);
  }
  
  public static void isAfterUpdate(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      revokeAccountSharesForChangedAssignments(newRecords, oldMap);
      AssignedUserHelperClass.giveAccess(newRecords);
      AssignedUserHelperClass.giveAssignedUserAccess(newRecords);
      if (AssignedUserVisitsSyncService.isAutoSyncFromCommissionEnabled()) {
        AssignedUserVisitsSyncService.syncFromAssignedUsers(newRecords);
      }
      // Run again after commission→visit sync so entitled AU-Visits rows are current.
      revokeAccountSharesForChangedAssignments(newRecords, oldMap);
  }

  public static void isAfterDelete(List<Assigned_User__c> oldRecords) {
      revokeAccountSharesForAssignments(oldRecords);
  }

  private static void revokeAccountSharesForChangedAssignments(
    List<Assigned_User__c> newRecords,
    Map<Id, Assigned_User__c> oldMap
  ) {
    if (newRecords == null || newRecords.isEmpty() || oldMap == null) {
      return;
    }
    Set<Id> accountIds = new Set<Id>();
    Set<Id> userIds = new Set<Id>();
    for (Assigned_User__c au : newRecords) {
      Assigned_User__c old = oldMap.get(au.Id);
      if (old == null) {
        continue;
      }
      if (au.User__c != old.User__c
          || au.Account__c != old.Account__c
          || au.Type__c != old.Type__c
          || au.Status__c != old.Status__c) {
        if (old.Account__c != null) {
          accountIds.add(old.Account__c);
        }
        if (au.Account__c != null) {
          accountIds.add(au.Account__c);
        }
        if (old.User__c != null) {
          userIds.add(old.User__c);
        }
        if (au.User__c != null) {
          userIds.add(au.User__c);
        }
      }
    }
    AssignedUserHelperclass.revokeStaleManualAccountShares(accountIds, userIds);
  }

  private static void revokeAccountSharesForAssignments(List<Assigned_User__c> records) {
    if (records == null || records.isEmpty()) {
      return;
    }
    Set<Id> accountIds = new Set<Id>();
    Set<Id> userIds = new Set<Id>();
    for (Assigned_User__c au : records) {
      if (au.Account__c != null) {
        accountIds.add(au.Account__c);
      }
      if (au.User__c != null) {
        userIds.add(au.User__c);
      }
    }
    AssignedUserHelperclass.revokeStaleManualAccountShares(accountIds, userIds);
  }
  
}