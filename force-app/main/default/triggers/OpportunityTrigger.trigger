trigger OpportunityTrigger on Opportunity (before insert, before update, after insert, after update) {

    Trigger_Enabler__c triggerEnablerSettings = new Trigger_Enabler__c();
    triggerEnablerSettings = Trigger_Enabler__c.getValues('Opportunity');

    if(Trigger.isAfter && Trigger.isInsert  && triggerEnablerSettings.Is_After_Insert__c)
        OpportunityTriggerHandler.isAfterInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);

    else if(Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings.Is_Before_Insert__c)
        OpportunityTriggerHandler.isBeforeInsert(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);

    else if(Trigger.isBefore && Trigger.isUpdate && triggerEnablerSettings.Is_Before_Update__c)
        OpportunityTriggerHandler.isBeforeUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);

    else if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c)
        OpportunityTriggerHandler.isAfterUpdate(Trigger.Old, Trigger.New, Trigger.OldMap, Trigger.NewMap);
}