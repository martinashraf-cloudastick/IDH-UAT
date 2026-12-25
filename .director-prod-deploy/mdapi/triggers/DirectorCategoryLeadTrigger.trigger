trigger DirectorCategoryLeadTrigger on Lead (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Lead', Trigger.new, Trigger.oldMap);
}