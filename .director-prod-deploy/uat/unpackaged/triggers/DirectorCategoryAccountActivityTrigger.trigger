trigger DirectorCategoryAccountActivityTrigger on Account_Activity__c (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Account_Activity__c', Trigger.new, Trigger.oldMap);
}