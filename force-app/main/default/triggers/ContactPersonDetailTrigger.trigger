trigger ContactPersonDetailTrigger on Contact_Person_Detail__c (before insert, before update) {
    if (Trigger.isBefore && Trigger.isInsert) {
        ContactPersonDetailTriggerHandler.enforceMaintainAccessOnInsert(Trigger.new);
    }
    ContactPersonDetailTriggerHandler.enforceMaxPerAccount(Trigger.new, Trigger.oldMap);
}