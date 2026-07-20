public class OpportunityTriggerHandler {
    public static void isAfterInsert(List<Opportunity> oldRecords, List<Opportunity> newRecords, Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap) {
        // Add your after insert logic here
        // Example: OpportunityHelperClass.someMethod(newRecords);
    }

    public static void isBeforeInsert(List<Opportunity> oldRecords, List<Opportunity> newRecords, Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap) {
        // Add your before insert logic here
        // Example: OpportunityHelperClass.someMethod(newRecords);
    }

    public static void isBeforeUpdate(List<Opportunity> oldRecords, List<Opportunity> newRecords, Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap) {
        // Detect re-stamped linkage codes and flag for relink (DriftResetBatch consumes it).
        OpportunityHelperClass.flagRelinkOnCodeChange(newRecords, oldMap);
    }

    public static void isAfterUpdate(List<Opportunity> oldRecords, List<Opportunity> newRecords, Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap) {
        // Add your after update logic here
        OpportunityHelperClass.sendAccountMasterData(newRecords,oldMap);
        OpportunityHelperClass.deAllocateAccountRevenue(oldMap, newMap);
        OpportunityHelperClass.deAllocateAssignedUserRevenue(oldMap, newMap);
		OpportunityHelperClass.deAllocateProductTargetRevenue(oldMap, newMap);
    }
}