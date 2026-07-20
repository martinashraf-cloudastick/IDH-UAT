public with sharing class FlowBatchService {
    
    @InvocableMethod(label='Execute Batch Process' category='Batch Processes')
    public static void executeProcess(List<BatchRequest> requests) {
        for (BatchRequest req : requests) {
            if (req.actionType == 'Revenue') {
                AllocateUserRevenueFromAccountBatch b = new AllocateUserRevenueFromAccountBatch(req.year, req.month);
                Database.executeBatch(b, 10);
            }
            else if (req.actionType == 'Commission') {
                CommissionRateCalculationBatch b = new CommissionRateCalculationBatch(req.year, req.month);
                Database.executeBatch(b, 1);
            }
        }
    }
    
    public class BatchRequest {
        @InvocableVariable(label='Action Type (Revenue or Commission)' required=true)
        public String actionType;
        
        @InvocableVariable(label='Month' required=true)
        public Integer month;
        
        @InvocableVariable(label='Year' required=true)
        public Integer year;
    }
}