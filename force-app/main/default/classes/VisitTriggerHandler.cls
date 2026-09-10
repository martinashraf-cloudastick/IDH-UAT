public class VisitTriggerHandler {
    
    public static void isAfterInsert(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        if (newRecords != null && !newRecords.isEmpty()) {
            VisitHelperClass.matchNewslettersToVisits(newRecords);
            VisitHelperClass.giveVisitAccess(newRecords, null);
            VisitHelperClass.giveGeofenceBypassManagerVisitAccess(newRecords, null);
        }
    }
    
    public static void isBeforeInsert(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        if (newRecords == null || newRecords.isEmpty()) return;
        // 1-arg wrapper keeps things simple
        // VisitHelperClass.validateUniqueAccountPerDay(newRecords);
        // (equivalently: VisitHelperClass.validateUniqueAccountPerDay(newRecords, null);)
    }
    
    public static void isAfterUpdate(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        VisitHelperClass.giveVisitAccess(newRecords, oldMap);
        VisitHelperClass.giveGeofenceBypassManagerVisitAccess(newRecords, oldMap);
    }
    
    public static void isBeforeUpdate(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        if (newRecords == null || newRecords.isEmpty()) return;
        //VisitHelperClass.validateUniqueAccountPerDay(newRecords, oldMap);
    }
}