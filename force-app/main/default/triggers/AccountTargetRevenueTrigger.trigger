trigger AccountTargetRevenueTrigger on AccountTargetRevenue__c (after update) {
    
    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('AccountTargetRevenue__c');
    
    if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c) {
        AccountTargetRevenueTriggerHandler.isAfterUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
}