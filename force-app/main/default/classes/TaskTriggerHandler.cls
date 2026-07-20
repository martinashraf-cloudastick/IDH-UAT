public class TaskTriggerHandler {

    public static void isAfterInsert(List<Task> oldRecords, List<Task> newRecords, Map<Id, Task> oldMap, Map<Id, Task> newMap) {
        if (newRecords != null && !newRecords.isEmpty()) {
        }
    }

    public static void isBeforeInsert(List<Task> oldRecords, List<Task> newRecords, Map<Id, Task> oldMap, Map<Id, Task> newMap) {
        if (newRecords != null && !newRecords.isEmpty()) {
            			TaskHelperClass.validateSingleTaskPerVisit(newRecords);

        }
    }
}