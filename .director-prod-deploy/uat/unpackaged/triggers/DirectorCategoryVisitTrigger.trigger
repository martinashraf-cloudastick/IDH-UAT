trigger DirectorCategoryVisitTrigger on Visit__c (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Visit__c', Trigger.new, Trigger.oldMap);
}