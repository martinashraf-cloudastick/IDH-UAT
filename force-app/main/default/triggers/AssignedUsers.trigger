trigger AssignedUsers on Assigned_User__c (before insert, after insert, before update, after update, after delete) {
    AssignedUsersTriggerHandler.handle(
        Trigger.operationType,
        Trigger.old,
        Trigger.new,
        Trigger.oldMap,
        Trigger.newMap
    );
}