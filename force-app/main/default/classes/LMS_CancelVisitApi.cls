@RestResource(urlMapping='/Visit/Cancel')
global with sharing class LMS_CancelVisitApi {
    
    // 1. Changed to HttpPost
    @HttpPost
    global static ResponseWrapper cancelVisit() {
        ResponseWrapper resp = new ResponseWrapper();
        // 2. Grab the RestResponse context to set actual HTTP status codes
        RestResponse res = RestContext.response;
        
        try {
            List<CancelVisitWrapper> body = (List<CancelVisitWrapper>) JSON.deserialize(
                RestContext.request.requestBody.toString(),
            List<CancelVisitWrapper>.class
                );
            
            if (body == null || body.isEmpty()) {
                throw new CustomException('Request body cannot be empty');
            }
            
            List<String> visitIds = new List<String>();
            for(CancelVisitWrapper visit : body) {
                if(String.isNotBlank(visit.visitId)) {
                    visitIds.add(visit.visitId);
                }
            }
            
            if(visitIds.isEmpty()) {
                throw new CustomException('No valid visit IDs provided for cancellation');
            }
            
            List<Opportunity> visitsToCancel = [
                SELECT Id, Visit_Id__c, StageName 
                FROM Opportunity 
                WHERE Visit_Id__c IN :visitIds
            ];
            
            if(visitsToCancel.isEmpty()) {
                throw new CustomException('No visits found with the provided IDs');
            }
            
            for(Opportunity opp : visitsToCancel) {
                opp.StageName = 'Closed Lost';
            }
            
            update visitsToCancel;
            
            List<String> cancelledVisitIds = new List<String>();
            for(Opportunity opp : visitsToCancel) {
                cancelledVisitIds.add(opp.Visit_Id__c);
            }
            
            // Set success status
            if(res != null) res.statusCode = 200;
            resp.status = 'SUCCESS';
            resp.status_code = '200';
            resp.message = 'Visit cancellation processed successfully';
            resp.data = JSON.serialize(cancelledVisitIds);
        }
        catch(CustomException ce) {
            // Set Bad Request status
            if(res != null) res.statusCode = 400;
            resp.status = 'ERROR';
            resp.status_code = '400';
            resp.message = ce.getMessage();
        }
        catch(Exception ex) {
            // Set Internal Server Error status
            if(res != null) res.statusCode = 500;
            resp.status = 'ERROR';
            resp.status_code = '500';
            resp.message = 'An unexpected error occurred: ' + ex.getMessage();
            System.debug(LoggingLevel.ERROR, 'Error in cancelVisit: ' + ex.getMessage() + '\n' + ex.getStackTraceString());
        }
        
        return resp;
    }
    
    global class CancelVisitWrapper {
        public String visitId;
    }
    
    global class ResponseWrapper {
        public String status;
        public String status_code;
        public String message;
        public String data;
    }
    
    global class CustomException extends Exception {}
}