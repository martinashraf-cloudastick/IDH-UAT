public class AccountTargetRevenueTriggerHandler {
    public static void isAfterUpdate(List<AccountTargetRevenue__c> oldRecords, List<AccountTargetRevenue__c> newRecords, Map<Id, AccountTargetRevenue__c> oldMap, Map<Id, AccountTargetRevenue__c> newMap) {

        // Bypass guard: helper DMLs set this while they update AccountTargetRevenue__c
        // records programmatically (see AccountTargetRevenueBypass).
        if (AccountTargetRevenueBypass.skipRollup) return;

        AccountTargetRevenueHelper.RollUpToYear(newRecords, oldMap);
        AccountTargetRevenueHelper.handleRollupCorporateAccount(newRecords, oldMap);
        //AccountTargetRevenueHelper.handleRevenueAllocation(newRecords, oldMap);
        AccountTargetRevenueHelper.handleTargetTotalChange(newRecords, oldRecords);


    }
}