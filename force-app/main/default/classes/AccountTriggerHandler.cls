public class AccountTriggerHandler {
    public static void isAfterInsert(List<Account> oldRecords, List<Account> newRecords, Map<Id, Account> oldMap, Map<Id, Account> newMap) {
        AccountHelperClass.createInitialTargetRevenues(newRecords);
        // AccountHelperClass.createChildAccounts(newRecords);
        // AccountHelperClass.AssignUserstoCorpAccounts(newRecords);
        // AccountHelperClass.LMS_SendAccounts(newRecords,oldMap);
    }
    
    public static void isBeforeInsert(List<Account> oldRecords, List<Account> newRecords, Map<Id, Account> oldMap, Map<Id, Account> newMap) {
        
    }
    
    public static void isAfterUpdate(List<Account> oldRecords, List<Account> newRecords, Map<Id, Account> oldMap, Map<Id, Account> newMap) {
        AccountHelperClass.handleAfterUpdate(newRecords, oldMap);
        AccountHelperClass.LMS_SendAccounts(newRecords,oldMap);
    }
}