public class AssignedUsersTriggerHandler {
  
  public static void isAfterInsert(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      AssignedUserHelperClass.giveAccess(newRecords);
      AssignedUserHelperClass.giveAssignedUserAccess(newRecords);
      AssignedUserVisitsSyncService.syncFromAssignedUsers(newRecords);
  }
  
  public static void isBeforeInsert(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
    
  }
  
  public static void isAfterUpdate(List<Assigned_User__c> oldRecords, List<Assigned_User__c> newRecords, Map<Id, Assigned_User__c> oldMap, Map<Id, Assigned_User__c> newMap) {
      AssignedUserHelperClass.giveAccess(newRecords);
      AssignedUserHelperClass.giveAssignedUserAccess(newRecords);
      AssignedUserVisitsSyncService.syncFromAssignedUsers(newRecords);
  }
  
}