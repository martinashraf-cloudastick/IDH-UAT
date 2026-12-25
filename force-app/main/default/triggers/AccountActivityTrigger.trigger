trigger AccountActivityTrigger on Account_Activity__c (after insert, after update) {
    Trigger_Enabler__c triggerEnablerSettings = Trigger_Enabler__c.getValues('Account_Activity__c');
    if (triggerEnablerSettings == null) {
        return;
    }

    if (Trigger.isAfter && Trigger.isInsert && triggerEnablerSettings.Is_After_Insert__c) {
        AccountActivityTriggerHandler.isAfterInsert(
            Trigger.Old,
            Trigger.New,
            Trigger.OldMap,
            Trigger.NewMap
        );
    } else if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c) {
        AccountActivityTriggerHandler.isAfterUpdate(
            Trigger.Old,
            Trigger.New,
            Trigger.OldMap,
            Trigger.NewMap
        );
    }
}
