trigger TaskTrigger on Task (before insert, after insert) {
    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('Task');

    if (Trigger.isAfter && Trigger.isInsert && triggerEnablerSettings.Is_After_Insert__c) {
        TaskTriggerHandler.isAfterInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
    else if (Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings.Is_Before_Insert__c) {
        TaskTriggerHandler.isBeforeInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
}