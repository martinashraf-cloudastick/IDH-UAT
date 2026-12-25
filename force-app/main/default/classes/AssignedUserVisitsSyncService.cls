/**
 * Syncs commission Assigned_User__c records to Assigned_User_Visits__c.
 */
public with sharing class AssignedUserVisitsSyncService {

  @TestVisible
  private static Boolean bypassCommissionToVisitsSync = false;

  /** Skips heavy visit-share work in AUV triggers during commission→visits bulk sync. */
  @TestVisible
  private static Integer bulkSyncDepth = 0;

  public static void setBypassCommissionToVisitsSync(Boolean bypass) {
    bypassCommissionToVisitsSync = bypass != null && bypass;
  }

  public static void enterBulkSync() {
    bulkSyncDepth++;
  }

  public static void exitBulkSync() {
    if (bulkSyncDepth > 0) {
      bulkSyncDepth--;
    }
  }

  public static Boolean isBulkSyncActive() {
    return bulkSyncDepth > 0;
  }

  public static Boolean isAutoSyncFromCommissionEnabled() {
    Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getOrgDefaults();
    if (settings != null && settings.Sync_Commission_AU_To_Visits_AU__c == true) {
      return true;
    }
    settings = Visit_Planning_Settings__c.getInstance();
    return settings != null && settings.Sync_Commission_AU_To_Visits_AU__c == true;
  }

  public static void syncFromAssignedUsers(List<Assigned_User__c> assignedUsers) {
    if (bypassCommissionToVisitsSync) {
      return;
    }
    if (assignedUsers == null || assignedUsers.isEmpty()) {
      return;
    }

    Set<Id> sourceIds = new Set<Id>();
    for (Assigned_User__c au : assignedUsers) {
      if (au.Id != null) {
        sourceIds.add(au.Id);
      }
    }
    if (sourceIds.isEmpty()) {
      return;
    }

    Map<Id, Assigned_User_Visits__c> existingBySource = new Map<Id, Assigned_User_Visits__c>();
    for (Assigned_User_Visits__c auv : [
      SELECT Id, Source_Assigned_User__c, Account__c, User__c, Status__c, Company__c
      FROM Assigned_User_Visits__c
      WHERE Source_Assigned_User__c IN :sourceIds
    ]) {
      existingBySource.put(auv.Source_Assigned_User__c, auv);
    }

    List<Assigned_User_Visits__c> toInsert = new List<Assigned_User_Visits__c>();
    List<Assigned_User_Visits__c> toUpdate = new List<Assigned_User_Visits__c>();
    for (Assigned_User__c au : assignedUsers) {
      if (au.Account__c == null || au.User__c == null) {
        continue;
      }
      Assigned_User_Visits__c auv = existingBySource.containsKey(au.Id)
        ? existingBySource.get(au.Id)
        : new Assigned_User_Visits__c(Source_Assigned_User__c = au.Id);
      auv.Account__c = au.Account__c;
      auv.User__c = au.User__c;
      auv.Status__c = String.isBlank(au.Status__c) ? 'Active' : au.Status__c;
      auv.Company__c = au.Company__c;
      if (auv.Id == null) {
        toInsert.add(auv);
      } else {
        toUpdate.add(auv);
      }
    }

    if (!toInsert.isEmpty()) {
      insert toInsert;
    }
    if (!toUpdate.isEmpty()) {
      update toUpdate;
    }
  }
}
