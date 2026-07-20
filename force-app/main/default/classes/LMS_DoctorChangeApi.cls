@RestResource(urlMapping='/DoctorChange/Update')
global with sharing class LMS_DoctorChangeApi {
    
    @HttpPost
    global static ResponseWrapper updateVisits() {
        ResponseWrapper response = new ResponseWrapper();
        RestRequest request = RestContext.request;
        List<RequestWrapper> requestDTOList = (List<RequestWrapper>) JSON.deserialize(request.requestBody.toString(), List<RequestWrapper>.class);
        
        try {
            if (requestDTOList == null || requestDTOList.isEmpty()) {
                throw new CustomException('Request body is empty');
            }
            
            Map<String, String> visitDoctorMap = new Map<String, String>();
            for (RequestWrapper dto : requestDTOList) {
                if (String.isBlank(dto.visitId) || String.isBlank(dto.doctorId)) {
                    throw new CustomException('Missing required fields in one or more entries');
                }
                visitDoctorMap.put(dto.visitId, dto.doctorId);
            }
            
            List<Opportunity> oppList = [SELECT Id, Visit_Id__c, doctorId__c FROM Opportunity WHERE Visit_Id__c IN :visitDoctorMap.keySet()];
            
            for (Opportunity opp : oppList) {
                opp.doctorId__c = visitDoctorMap.get(opp.Visit_Id__c);
            }
            
            if (!oppList.isEmpty()) {
                update oppList;
            }
            
            response.success = true;
            response.message = 'Visits updated successfully';
        }
        catch (CustomException ex) {
            response.success = false;
            response.message = ex.getMessage();
        } 
        catch (Exception ex) {
            response.success = false;
            response.message = 'An error occurred: ' + ex.getMessage();
        }
        
        return response;
    }
    
    // Wrapper class for request body
    global class RequestWrapper {
        public String visitId; 
        public String doctorId;      
    }
    
    // Wrapper class for response
    global class ResponseWrapper {
        public Boolean success;
        public String message;
    }
    
    // Custom exception handling
    global class CustomException extends Exception {}
}