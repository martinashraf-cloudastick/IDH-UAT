trigger DirectorCategoryAssignedUserVisitTrigger on Assigned_User_Visits__c (after insert, after update) {
    DirectorCategorySharingTriggerHandler.handleRelatedRecords('Assigned_User_Visits__c', Trigger.new, Trigger.oldMap);
}