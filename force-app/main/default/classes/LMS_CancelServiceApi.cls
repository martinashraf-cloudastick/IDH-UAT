@RestResource(urlMapping='/Service/Cancel')
global without sharing class LMS_CancelServiceApi {

    @HttpPost
    global static ResponseWrapper cancelService() {
        ResponseWrapper resp = new ResponseWrapper();
        try {
            List<CancelServiceWrapper> body = (List<CancelServiceWrapper>) JSON.deserialize(
                RestContext.request.requestBody.toString(),
                List<CancelServiceWrapper>.class
            );
            if (body == null || body.isEmpty()) {
                throw new CustomException('Request body cannot be empty');
            }
            
            List<String> ExternalIds = new List<String>();
            
            for(CancelServiceWrapper service : body) {
                if(service.visitId!= '' && service.serviceId!= '' && service.serviceTypeId!= '') {
                    String ExternalId = service.visitId + '_' + service.serviceId + '_'+ service.serviceTypeId;
                    ExternalIds.add(ExternalId);
                }
            }
            
            if(ExternalIds.isEmpty()) {
                throw new CustomException('No valid service IDs provided for cancellation');
            }
            
            List<OpportunityLineItem> oliList = [SELECT Id, OpportunityId, External_Id__c, Service_Id__c, Is_ProfileService__c, ProfileService_Product__c
                FROM OpportunityLineItem 
                WHERE External_Id__c IN :ExternalIds];
            if(oliList.isEmpty()) {
                throw new CustomException('No services found with the provided IDs');
            }
            
            Map<String, Id> oliToOppId = new Map<String, Id>();
            for(OpportunityLineItem oli : oliList) {
                oliToOppId.put(oli.External_Id__c, oli.Id);
            }
            
            // Get all service items for the specified visits and service IDs
            List<OpportunityLineItem> allServiceItems = [
                SELECT Id, OpportunityId, Service_Id__c, Is_ProfileService__c, ProfileService_Product__c
                FROM OpportunityLineItem 
                WHERE External_Id__c IN :ExternalIds
            ];
            
            if(allServiceItems.isEmpty()) {
                throw new CustomException('No services found with the provided IDs');
            }
            
            // Identify main services and profile services
            Set<Id> mainServiceLineItemIds = new Set<Id>();
            List<OpportunityLineItem> profileServicesToDelete = new List<OpportunityLineItem>();
            List<OpportunityLineItem> mainServicesToDelete = new List<OpportunityLineItem>();
            
            for(OpportunityLineItem ol : allServiceItems) {
                if(ol.Is_ProfileService__c == false) {
                    mainServicesToDelete.add(ol);
                    mainServiceLineItemIds.add(ol.Id);
                } else {
                    profileServicesToDelete.add(ol);
                }
            }
            
            // Find all profile services related to the main services being deleted
            List<OpportunityLineItem> relatedProfileServices = new List<OpportunityLineItem>();
            if(!mainServiceLineItemIds.isEmpty()) {
                relatedProfileServices = [
                    SELECT Id, OpportunityId, Service_Id__c, Is_ProfileService__c, ProfileService_Product__c
                    FROM OpportunityLineItem 
                    WHERE ProfileService_Product__c IN :mainServiceLineItemIds
                ];
            }
            
            // Combine all items to delete
            List<OpportunityLineItem> itemsToDelete = new List<OpportunityLineItem>();
            itemsToDelete.addAll(mainServicesToDelete);
            itemsToDelete.addAll(profileServicesToDelete);
            itemsToDelete.addAll(relatedProfileServices);
            
            delete itemsToDelete;
            
            resp.status = 'SUCCESS';
            resp.status_code = '200';
            resp.message = 'Service cancellation processed successfully';
        }
        catch(CustomException ce) {
            resp.status = 'ERROR';
            resp.status_code = '400';
            resp.message = ce.getMessage();
        }
        catch(Exception ex) {
            resp.status = 'ERROR';
            resp.status_code = '500';
            resp.message = 'An unexpected error occurred: ' + ex.getMessage();
            System.debug(LoggingLevel.ERROR, 'Error in cancelService: ' + ex.getMessage() + '\n' + ex.getStackTraceString());
        }
        
        return resp;
    }
    
    global class CancelServiceWrapper {
        public String serviceId;
        public String serviceTypeId;
        public String visitId;
    }
    
    global class ResponseWrapper {
        public String status;
        public String status_code;
        public String message;
    }
    
    global class CustomException extends Exception {}
}