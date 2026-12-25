trigger DirectorCategoryMappingTrigger on Director_Category_Mapping__c (
    before insert, before update, after insert, after update, after delete, after undelete
) {
    if (Trigger.isBefore) {
        DirectorCategorySharingTriggerHandler.validateMappings(Trigger.new);
    } else {
        DirectorCategorySharingTriggerHandler.handleMappingChange(Trigger.new, Trigger.oldMap);
    }
}