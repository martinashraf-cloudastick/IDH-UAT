public class AccountActivityTriggerHandler {

    public static void isAfterInsert(
        List<Account_Activity__c> oldRecords,
        List<Account_Activity__c> newRecords,
        Map<Id, Account_Activity__c> oldMap,
        Map<Id, Account_Activity__c> newMap
    ) {
        AccountActivityHelperClass.giveAccountActivityAccess(newRecords, null);
    }

    public static void isAfterUpdate(
        List<Account_Activity__c> oldRecords,
        List<Account_Activity__c> newRecords,
        Map<Id, Account_Activity__c> oldMap,
        Map<Id, Account_Activity__c> newMap
    ) {
        AccountActivityHelperClass.giveAccountActivityAccess(newRecords, oldMap);
    }
}
