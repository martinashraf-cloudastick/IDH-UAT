trigger DirectorCategoryAccountTargetRevenueTrigger on AccountTargetRevenue__c (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('AccountTargetRevenue__c', Trigger.new, Trigger.oldMap);
}