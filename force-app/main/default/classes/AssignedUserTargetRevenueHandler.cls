public class AssignedUserTargetRevenueHandler {
    public static void isAfterUpdate(List<AssignedUserTargetRevenue__c> oldRecords, List<AssignedUserTargetRevenue__c> newRecords, Map<Id, AssignedUserTargetRevenue__c> oldMap, Map<Id, AssignedUserTargetRevenue__c> newMap) {
        System.debug('In AfterUpdate');
        AssignedUserTargetRevenueHelper.handleAssingedUserTargetRevenueRollUp(newRecords, oldMap);
    }
}