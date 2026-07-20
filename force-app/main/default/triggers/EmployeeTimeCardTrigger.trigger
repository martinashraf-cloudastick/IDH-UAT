trigger EmployeeTimeCardTrigger on Employee_Time_Card__c (after insert, after update) {
    Trigger_Enabler__c te = Trigger_Enabler__c.getInstance('Employee_Time_Card__c');
    if (te == null) {
        return;
    }

    if (Trigger.isAfter && Trigger.isInsert && te.Is_After_Insert__c) {
        EmployeeTimeCardTriggerHandler.isAfterInsert(
            Trigger.old,
            Trigger.new,
            Trigger.oldMap,
            Trigger.newMap
        );
    }

    if (Trigger.isAfter && Trigger.isUpdate && te.Is_After_Update__c) {
        EmployeeTimeCardTriggerHandler.isAfterUpdate(
            Trigger.old,
            Trigger.new,
            Trigger.oldMap,
            Trigger.newMap
        );
    }
}