public class TerritoryAssignment {
    
    public static void createAssignedUserRecords() {
        // Get users by Territory
        Map<Id, List<Id>> territoryToSalesReps = new Map<Id, List<Id>>();
        for (UserTerritory2Association uta : [
            SELECT UserId, Territory2Id
            FROM UserTerritory2Association
        ]) {
            if (!territoryToSalesReps.containsKey(uta.Territory2Id)) {
                territoryToSalesReps.put(uta.Territory2Id, new List<Id>());
            }
            territoryToSalesReps.get(uta.Territory2Id).add(uta.UserId);
        }
        
        // Get Accounts by Territory
        List<Assigned_User__c> recordsToInsert = new List<Assigned_User__c>();
        for (ObjectTerritory2Association ota : [
            SELECT ObjectId, Territory2Id
            FROM ObjectTerritory2Association
            WHERE Object.Type = 'Account'
        ]) {
            List<Id> repIds = territoryToSalesReps.get(ota.Territory2Id);
            if (repIds != null && !repIds.isEmpty()) {
                for (Id userId : repIds) {
                    Assigned_User__c au = new Assigned_User__c();
                    au.User__c = userId;
                    au.Account__c = ota.ObjectId;
                    au.Type__c = 'Sales Rep';
                    //au.Name = au.User__r.Name;
                    recordsToInsert.add(au);
                }
            }
        }
        
        if (!recordsToInsert.isEmpty()) {
            insert recordsToInsert;
        }
    }
    
}