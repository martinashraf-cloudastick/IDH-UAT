trigger DirectorCategoryAssignedUserTrigger on Assigned_User__c (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Assigned_User__c', Trigger.new, Trigger.oldMap);
}