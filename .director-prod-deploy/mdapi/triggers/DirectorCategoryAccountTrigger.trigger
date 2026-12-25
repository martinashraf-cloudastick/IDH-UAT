trigger DirectorCategoryAccountTrigger on Account (after insert, after update) {
    // The Account itself: new Accounts, Category changes and owner changes.
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Account', Trigger.new, Trigger.oldMap);
    // Records under the Account, when its Category changes (async).
    if (Trigger.isUpdate) {
        DirectorCategorySharingTriggerHandler.handleAccountUpdate(Trigger.new, Trigger.oldMap);
    }
}