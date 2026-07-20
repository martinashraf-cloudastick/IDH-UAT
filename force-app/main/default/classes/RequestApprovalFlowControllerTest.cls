@isTest
public class RequestApprovalFlowControllerTest {

    @TestSetup
    public static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    @isTest
    static void testApprovalFlowApproveAction() {
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount = 10000
        );
        insert opp;
        
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(opp.Id);
        Approval.ProcessResult result = Approval.process(req);


        List<ProcessInstanceWorkitem> workItems = [
            SELECT Id, ProcessInstance.TargetObjectId
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :opp.Id
            LIMIT 1
        ];

        RequestApprovalFlowController.FlowInput input = new RequestApprovalFlowController.FlowInput();
        input.workItemId = workItems[0].Id;
        input.action = 'Approve';
        input.comments = 'Approved from test';

        List<RequestApprovalFlowController.FlowInput> inputs = new List<RequestApprovalFlowController.FlowInput>{ input };

        Test.startTest();
        List<RequestApprovalFlowController.FlowOutput> outputs = RequestApprovalFlowController.respondToApprovalProcess(inputs);
        Test.stopTest();

    }
}