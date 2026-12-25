public class VisitTriggerHandler {
    
    public static void isAfterInsert(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        if (newRecords == null || newRecords.isEmpty()) {
            return;
        }
        List<Visit__c> forNewsletters = new List<Visit__c>();
        for (Visit__c visit : newRecords) {
            if (visit.Visit_Type__c != 'Planned (Automatically)') {
                forNewsletters.add(visit);
            }
        }
        if (!forNewsletters.isEmpty()) {
            VisitHelperClass.matchNewslettersToVisits(forNewsletters);
        }
        VisitHelperClass.giveVisitAccess(newRecords, null);
        Set<Id> accountIds = new Set<Id>();
        for (Visit__c v : newRecords) {
            if (v.Account__c == null) {
                continue;
            }
            // Bulk plan approval inserts many auto-planned visits at once; per-account
            // sharing sync here can exceed SOQL limits (VisitPlanApprovalVisitQueueable).
            if (v.Visit_Type__c == 'Planned (Automatically)') {
                continue;
            }
            accountIds.add(v.Account__c);
        }
        if (!accountIds.isEmpty()) {
            VisitHelperClass.giveVisitAccessFromAccounts(accountIds);
        }
        VisitHelperClass.scheduleAssignmentSharingForAutoPlannedVisits(newRecords);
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
        Set<Id> accountIds = new Set<Id>();
        for (Visit__c v : newRecords) {
            if (v.Account__c == null) {
                continue;
            }
            Visit__c prior = oldMap != null ? oldMap.get(v.Id) : null;
            if (prior == null || v.Account__c != prior.Account__c) {
                accountIds.add(v.Account__c);
            }
        }
        if (!accountIds.isEmpty()) {
            VisitHelperClass.giveVisitAccessFromAccounts(accountIds);
        }
    }
    
    public static void isBeforeUpdate(List<Visit__c> oldRecords, List<Visit__c> newRecords,
    Map<Id, Visit__c> oldMap,    Map<Id, Visit__c> newMap) {
        if (newRecords == null || newRecords.isEmpty()) return;
        //VisitHelperClass.validateUniqueAccountPerDay(newRecords, oldMap);
    }
}