public without sharing class RequestApprovalFlowController {
    @InvocableMethod(label='Approval Process Response')
    public static List<FlowOutput> respondToApprovalProcess(List<FlowInput> input)
    {
        List<FlowOutput> results = new List<FlowOutput>();
        Id workItemId = input[0].workItemId;
        
        Approval.ProcessWorkitemRequest request = new Approval.ProcessWorkitemRequest();
        request.setWorkitemId(workItemId);
        system.debug('workItemId: ' + workItemId);
        request.setAction(input[0].action);
        system.debug('input[0].action: ' + input[0].action);

        if (input[0].comments != null)
            request.setComments(input[0].comments);
        system.debug('input[0].comments: ' + input[0].comments);
        
        Approval.ProcessResult result =  Approval.process(request);
        if (!result.isSuccess())
            throw new FlowException('Error: ' + result.getErrors()[0].getMessage());
        
        FlowOutput outputResult = new FlowOutput();
        outputResult.result = input[0].action == 'Approve' ? 'Approved Successfully' : 'Rejected Successfully';
        results.add(outputResult);
        system.debug('Result: ' + results);
        return results;
        
    }

    public class FlowInput {
        @InvocableVariable(label='Work Item Id' required=true)
        public Id workItemId;
        @InvocableVariable(label='Action' description='Approve or Reject' required=true)
        public String action;
        @InvocableVariable(label='Comments')
        public String comments;
    }
      
    public class FlowOutput {
        @InvocableVariable(label='Result')
        public String result;
    }

    public class FlowException extends Exception {}
}