trigger AssignedUserVisitsTrigger on Assigned_User_Visits__c (after insert, after update, after delete) {
    Trigger_Enabler__c triggerEnablerSettings = Trigger_Enabler__c.getValues('Assigned_User_Visits__c');
    if (triggerEnablerSettings == null) {
        triggerEnablerSettings = new Trigger_Enabler__c(
            Is_After_Insert__c = true,
            Is_After_Update__c = true,
            Is_After_Delete__c = true
        );
    }
    if (Trigger.isAfter && Trigger.isInsert && triggerEnablerSettings.Is_After_Insert__c) {
        AssignedUserVisitsTriggerHandler.isAfterInsert(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c) {
        AssignedUserVisitsTriggerHandler.isAfterUpdate(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isDelete && triggerEnablerSettings.Is_After_Delete__c) {
        AssignedUserVisitsTriggerHandler.isAfterDelete(Trigger.old);
    }
}