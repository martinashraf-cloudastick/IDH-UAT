//  Improtante Note: 
//  External_Id__c of Product2 = requestDTO.serviceId + '_'+ requestDTO.serviceTypeId,



@RestResource(urlMapping='/Product/sendToLMS')
global with sharing class LMS_CreateProductApi {
    
    @HttpPost
    global static ResponseWrapper createRecords() {
        ResponseWrapper response = new ResponseWrapper();
        RestRequest request = RestContext.request;
        List<RequestWrapper> requestDTOList = (List<RequestWrapper>) JSON.deserialize(request.requestBody.toString(), List<RequestWrapper>.class);
        
        try {
            if (requestDTOList == null || requestDTOList.isEmpty()) {
                throw new CustomException('Request body cannot be empty');
            }            
            // Get standard pricebook ID
            Id standardPricebookId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;

            List<Service_Category_Id__c> ServicCatgoryIDs = [SELECT Id, codeId__c , name FROM Service_Category_Id__c];

            Map<Decimal, String> serviceCategoryMap = new Map<Decimal, String>();
            for (Service_Category_Id__c ServicCatgoryID : ServicCatgoryIDs) {
                serviceCategoryMap.put(ServicCatgoryID.codeId__c, ServicCatgoryID.name);
            }
            List<String> prodIds = new List<String>();
            List<Product2> prodToInsertList = new List<Product2>(); 
            for (RequestWrapper requestDTO : requestDTOList) {
                    Product2 prodToInsert = new Product2(
                        Name = requestDTO.serviceName,
                        Product_Type__c = String.valueOf(requestDTO.serviceTypeId),
                        Service_Category__c = serviceCategoryMap.get(requestDTO.ServicCatgoryID),
                        ProductCode = requestDTO.serviceId,
                        External_Id__c = requestDTO.serviceId + '_'+ requestDTO.serviceTypeId,
                        serviceTypeId__c = requestDTO.MODALITYID == null ? null : String.valueOf(requestDTO.MODALITYID),
                        IsActive = requestDTO.Active == 'true' ? true : false,
                        Transaction_Status__c = requestDTO.TrancactionStatus,
                        Last_Integration__c = DateTime.now()
                    );
                    prodToInsertList.add(prodToInsert);
                    prodIds.add(prodToInsert.External_Id__c);
            }

            List<Product2> existingProducts = [SELECT Id, External_Id__c FROM Product2 WHERE External_Id__c IN :prodIds];
            Map<String, Product2> existingProductsMap = new Map<String, Product2>();
            for (Product2 prod : existingProducts) {
                existingProductsMap.put(prod.External_Id__c, prod);
            }
            
            if (!prodToInsertList.isEmpty()) {
                upsert prodToInsertList External_Id__c;


                List<PricebookEntry> pricebookEntriesToInsert = new List<PricebookEntry>();
                for (Product2 prod : prodToInsertList) {
                    if(existingProductsMap.containsKey(prod.External_Id__c) ||  (prod.Transaction_Status__c != null && prod.Transaction_Status__c.toLowerCase() == 'update')) {
                        continue;
                    }
                    PricebookEntry pbe = new PricebookEntry(
                        Pricebook2Id = standardPricebookId,
                        Product2Id = prod.Id,
                        UnitPrice = 0,
                        IsActive = true
                    );
                    pricebookEntriesToInsert.add(pbe);
                }
                
                if (!pricebookEntriesToInsert.isEmpty()) {
                    insert pricebookEntriesToInsert;
                }
            }
            
            response.success = true;
            response.message = prodToInsertList.isEmpty() ? 'No new products created, all exist' : 'Products created successfully';
            /*response.recordIds = new List<String>();
            for (Product2 prod : prodToInsertList) {
                response.recordIds.add(prod.Id);
            }*/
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
    
    global class RequestWrapper {
        public String serviceId; 
        public Decimal serviceTypeId;     
        public Decimal ServicCatgoryID; 
        public String serviceName;
        public Decimal MODALITYID ;
        public String TrancactionStatus;
        public String Active;
        
    }
    
    global class ResponseWrapper {
        public Boolean success;
        public String message;
        //public List<String> recordIds;
    }
    
    global class CustomException extends Exception {}
}