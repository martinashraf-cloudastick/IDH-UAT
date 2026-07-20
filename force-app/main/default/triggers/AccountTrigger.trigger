trigger AccountTrigger on Account (before insert, after insert, after update) {
    
    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('Account');
    
    if(Trigger.isAfter && Trigger.isInsert  && triggerEnablerSettings.Is_After_Insert__c)
        AccountTriggerHandler.isAfterInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    
    else if(Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings.Is_Before_Insert__c)
        AccountTriggerHandler.isBeforeInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
        
    else if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c)
        AccountTriggerHandler.isAfterUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    
}