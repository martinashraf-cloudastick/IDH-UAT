trigger AssignedUserTargetRevenueTrigger on AssignedUserTargetRevenue__c (after update) {
    
    // Retrieve custom setting for enabling/disabling trigger behavior
    Trigger_Enabler__c triggerEnablerSettings = Trigger_Enabler__c.getValues('AssignedUserTargetRevenue__c');
    
    // Call the after update handler if enabled in custom settings
    if (Trigger.isAfter && Trigger.isUpdate && triggerEnablerSettings.Is_After_Update__c) {
        System.debug('In Trigger');
        AssignedUserTargetRevenueHandler.isAfterUpdate(Trigger.old, Trigger.new, Trigger.oldMap, Trigger.newMap);
    }else {
        System.debug('fail Trigger');
        
    }
    
    /*
    if (Trigger.isBefore && Trigger.isInsert && triggerEnablerSettings != null && triggerEnablerSettings.Is_Before_Insert__c) {
        AssignedUserTargetRevenueHandler.isBeforeInsert(Trigger.old, Trigger.new, Trigger.oldMap, Trigger.newMap);
    }
     */
}