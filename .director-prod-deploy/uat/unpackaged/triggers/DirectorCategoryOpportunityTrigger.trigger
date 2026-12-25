trigger DirectorCategoryOpportunityTrigger on Opportunity (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Opportunity', Trigger.new, Trigger.oldMap);
}