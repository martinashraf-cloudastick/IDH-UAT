public class MergeAccountsHelper {
    
    @InvocableMethod
    public static void mergeAccounts(List<MergeRequest> requests){
       for (MergeRequest req : requests) {
            if (req.masterId == null || req.duplicateIds == null) {
                throw new IllegalArgumentException('Master Record ID and at least one Duplicate Record ID are required.');
            }
            
            // Retrieve master record
            Account masterRecord = [SELECT Id FROM Account WHERE Id = :req.masterId LIMIT 1];

            // Retrieve duplicate records
            List<Account> duplicateRecords = [SELECT Id FROM Account WHERE Id =:req.duplicateIds LIMIT 3];

            if (!duplicateRecords.isEmpty()) {
                try {
                    Database.merge(masterRecord, duplicateRecords);
                } catch (Exception e) {
                    System.debug('Merge failed: ' + e.getMessage());
                    throw new IllegalArgumentException('Merge operation failed: ' + e.getMessage());
                }
            }
        } 
    }
    
    public class MergeRequest{
        @InvocableVariable(required=true)
        public Id masterId;
        @InvocableVariable(required=true)
        Public Id duplicateIds;
        public MergeRequest(){
            
        }
    }
}