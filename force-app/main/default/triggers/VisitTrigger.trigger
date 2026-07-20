trigger VisitTrigger on Visit__c (before insert, after insert, after update) {
    
    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('Visit__c');
    
    if(Trigger.isAfter && Trigger.isInsert && triggerEnablerSettings.Is_After_Insert__c) {
        VisitTriggerHandler.isAfterInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
    if(Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c) {
        VisitTriggerHandler.isAfterUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
    
    else if(Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings.Is_Before_Insert__c) {
        VisitTriggerHandler.isBeforeInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
    }
}