trigger AssignedUsers on Assigned_User__c (before insert, after insert, after update) {
    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('Assigned_User__c');
    
    if(Trigger.isAfter && Trigger.isInsert  && triggerEnablerSettings.Is_After_Insert__c)
    AssignedUsersTriggerHandler.isAfterInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    
    else if(Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings.Is_Before_Insert__c)
    AssignedUsersTriggerHandler.isBeforeInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
        
    else if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c)
        AssignedUsersTriggerHandler.isAfterUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);

}