@RestResource(urlMapping='/Visit/Update')
global with sharing class LMS_UpdateVisitApi {
    
    @HttpPost
    global static ResponseWrapper updateVisit() {
        ResponseWrapper response = new ResponseWrapper();
        response.status = 'SUCCESS';
        response.status_code = '200';
        
        try {
            List<VisitWrapper> visits = (List<VisitWrapper>) JSON.deserialize(
                RestContext.request.requestBody.toString(),
                List<VisitWrapper>.class
            );            
            if(visits == null || visits.isEmpty()) {
                throw new CustomException('Request body cannot be empty');
            }

            response = updateVisits(visits);
        }
        catch (CustomException ex) {
            response.status = 'ERROR';
            response.status_code = '400';
            response.message = 'Failed to parse visits: ' + ex.getMessage();
        }
        catch (Exception ex) {
            response.status = 'ERROR';
            response.status_code = '500';
            response.message = 'Unexpected error: ' + ex.getMessage();
        }
        
        return response;
    }

    private static ResponseWrapper updateVisits(List<VisitWrapper> visits) {
        ResponseWrapper response = new ResponseWrapper();
        response.status = 'SUCCESS';
        response.status_code = '200';
        response.message = 'Visits updated successfully';
        
        try {
            Id standardPricebookId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;
            
            Map<String, String> visitIdToOppIdMap = new Map<String, String>();
            Set<String> visitIds = new Set<String>();
            for(VisitWrapper visit : visits) {
                if(String.isNotBlank(visit.visitId)) {
                    visitIds.add(visit.visitId);
                }
            }
            
            List<Opportunity> existingOpps = [
                SELECT Id, Visit_Id__c 
                FROM Opportunity 
                WHERE Visit_Id__c IN :visitIds
            ];
            
            for(Opportunity opp : existingOpps) {
                visitIdToOppIdMap.put(opp.Visit_Id__c, opp.Id);
            }
            
            List<Opportunity> oppsToUpdate = new List<Opportunity>();
            Map<String, List<ServiceWrapper>> serviceMap = new Map<String, List<ServiceWrapper>>();
            
            Id lmsVisitRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
            Map<String, Id> accountMapId = getDoctorId(visits);
            
            for(VisitWrapper visit : visits) {
                if(!visitIdToOppIdMap.containsKey(visit.visitId)) {
                    continue; // Skip if opportunity doesn't exist
                }
                Id accountId = visit.doctorId == null ? visit.companyId == null ? visit.branchId : visit.companyId : visit.doctorId;
                Opportunity opp = new Opportunity(
                    Id = visitIdToOppIdMap.get(visit.visitId),
                    RecordTypeId = lmsVisitRecordTypeId,
                    Name = visit.visitNumber,
                    CloseDate = Date.valueOf(visit.visitDate),
                    StageName = 'Closed Won',
                    AccountId = (Id)accountId,
                    Pricebook2Id = standardPricebookId
                );
                serviceMap.put(opp.Id, visit.service);
                opp.visitDate__c = Date.valueOf(visit.visitDate);
                opp.visitNumber__c = visit.visitNumber;
                opp.Visit_Id__c = visit.visitId;
                opp.customerId__c = visit.customerId;
                opp.patientType__c = visit.patientType;
                opp.companyId__c = visit.companyId != null ? accountMapId.get(visit.companyId) : null;
                opp.doctorId__c = visit.doctorId != null ? accountMapId.get(visit.doctorId) : null;
                opp.branchId__c = visit.branchId != null ? accountMapId.get(visit.branchId) : null;                
                opp.totalValue__c = visit.totalValue;
                opp.patientValue__c = visit.patientValue;
                opp.insuranceValue__c = visit.insuranceValue;
                //opp.discount__c = visit.discount;
                opp.finalValue__c = visit.finalValue;
                opp.finalPatientValue__c = visit.finalPatientValue;
                opp.finalInsuranceValue__c = visit.finalInsuranceValue;
                oppsToUpdate.add(opp);
            }
            
            if(oppsToUpdate.isEmpty()) {
                response.status = 'ERROR';
                response.status_code = '404';
                response.message = 'No matching visits found to update';
                return response;
            }
            
            try {
                update oppsToUpdate;
                
                // Delete existing line items
                List<OpportunityLineItem> existingLineItems = [
                    SELECT Id FROM OpportunityLineItem 
                    WHERE OpportunityId IN :serviceMap.keySet()
                ];
                
                if(!existingLineItems.isEmpty()) {
                    delete existingLineItems;
                }
                
                // Process new line items
                Set<String> productExternalIds = new Set<String>();
                for(List<ServiceWrapper> services : serviceMap.values()) {
                    for(ServiceWrapper service : services) {
                        if(service.codeId != null) {
                            productExternalIds.add(service.codeId);
                        }
                        
                        if(service.profileService != null) {
                            for(ProfileServiceWrapper profileService : service.profileService) {
                                if(profileService.codeId != null) {
                                    productExternalIds.add(profileService.codeId);
                                }
                            }
                        }
                    }
                }
                
                Map<String, Id> externalIdToProductIdMap = new Map<String, Id>();
                List<Id> product2Ids = new List<Id>();
                if(!productExternalIds.isEmpty()) {
                    List<Product2> products = [SELECT Id, ExternalId FROM Product2 WHERE ExternalId IN :productExternalIds];
                    for(Product2 product : products) {
                        externalIdToProductIdMap.put(product.ExternalId, product.Id);
                        product2Ids.add(product.Id);
                    }
                }
                
                List<PricebookEntry> pricebookEntries = new List<PricebookEntry>();
                if(!product2Ids.isEmpty()) {
                    pricebookEntries = [
                        SELECT Id, Product2Id, UnitPrice 
                        FROM PricebookEntry 
                        WHERE Pricebook2Id = :standardPricebookId 
                        AND Product2Id IN :product2Ids
                        AND IsActive = true
                    ];
                }
                
                Map<Id, Id> productToPricebookEntryMap = new Map<Id, Id>();
                for(PricebookEntry pbe : pricebookEntries) {
                    productToPricebookEntryMap.put(pbe.Product2Id, pbe.Id);
                }
                
                for(String oppId : serviceMap.keySet()) {
                    List<ServiceWrapper> services = serviceMap.get(oppId);
                    
                    if(services != null) {
                        List<OpportunityLineItem> mainServiceOliList = new List<OpportunityLineItem>();
                        Map<Integer, Id> serviceIndexToOliIdMap = new Map<Integer, Id>();
                        
                        Integer serviceIndex = 0;
                        for(ServiceWrapper service : services) {
                            if(service.codeId != null && externalIdToProductIdMap.containsKey(service.codeId) 
                               && productToPricebookEntryMap.containsKey(externalIdToProductIdMap.get(service.codeId))) {
                                OpportunityLineItem oli = new OpportunityLineItem(
                                    OpportunityId = oppId,
                                    PricebookEntryId = productToPricebookEntryMap.get(externalIdToProductIdMap.get(service.codeId)),
                                    Quantity = 1,
                                    UnitPrice = service.totalValue,
                                    Service_Id__c = service.serviceId,
                                    Patient_Value__c = service.patientValue,
                                    Final_Value__c = service.finalValue,
                                    Insurance_Value__c = service.insuranceValue,
                                    Discount__c = service.discount,
                                    Final_Patient_Value__c = service.finalPatientValue,
                                    Final_Insurance_Value__c = service.finalInsuranceValue
                                );
                                mainServiceOliList.add(oli);
                                serviceIndex++;
                            }
                        }
                        
                        if(!mainServiceOliList.isEmpty()) {
                            try {
                                insert mainServiceOliList;
                                
                                for(Integer j = 0; j < mainServiceOliList.size(); j++) {
                                    Id oliId = mainServiceOliList[j].Id;
                                    serviceIndexToOliIdMap.put(j, oliId);
                                }
                                
                                List<OpportunityLineItem> profileServiceOliList = new List<OpportunityLineItem>();
                                
                                serviceIndex = 0;
                                for(ServiceWrapper service : services) {
                                    if(service.codeId != null && externalIdToProductIdMap.containsKey(service.codeId) 
                                       && productToPricebookEntryMap.containsKey(externalIdToProductIdMap.get(service.codeId))) {
                                        Id mainServiceOliId = serviceIndexToOliIdMap.get(serviceIndex);
                                        
                                        if(service.profileService != null && !service.profileService.isEmpty()) {
                                            for(ProfileServiceWrapper profileService : service.profileService) {
                                                if(profileService.codeId != null && externalIdToProductIdMap.containsKey(profileService.codeId) 
                                                   && productToPricebookEntryMap.containsKey(externalIdToProductIdMap.get(profileService.codeId))) {
                                                    OpportunityLineItem profileOli = new OpportunityLineItem(
                                                        OpportunityId = oppId,
                                                        PricebookEntryId = productToPricebookEntryMap.get(externalIdToProductIdMap.get(profileService.codeId)),
                                                        Quantity = 1,
                                                        UnitPrice = profileService.totalValue,
                                                        Service_Id__c = profileService.serviceId,
                                                        Is_ProfileService__c = true,
                                                        ProfileService_Product__c = mainServiceOliId
                                                    );
                                                    profileServiceOliList.add(profileOli);
                                                }
                                            }
                                        }
                                        serviceIndex++;
                                    }
                                }
                                
                                if(!profileServiceOliList.isEmpty()) {
                                    try {
                                        insert profileServiceOliList;
                                    } catch(Exception ex) {
                                        response.status = 'ERROR';
                                        response.status_code = '400';
                                        response.message = 'Failed to insert profile service line items: ' + ex.getMessage();
                                        return response;
                                    }
                                }
                                
                            } catch(Exception ex) {
                                response.status = 'ERROR';
                                response.status_code = '400';
                                response.message = 'Failed to insert main service line items: ' + ex.getMessage();
                                return response;
                            }
                        }
                    }
                }
                
            } catch(Exception ex) {
                response.status = 'ERROR';
                response.status_code = '400';
                response.message = 'Failed to update opportunities: ' + ex.getMessage();
                return response;
            }
            
        } catch(Exception ex) {
            response.status = 'ERROR';
            response.status_code = '500';
            response.message = 'Error updating visits: ' + ex.getMessage();
        }
        
        return response;
    }

    private static Map<String, Id> getDoctorId(List<VisitWrapper> visits) {
        List<String> accountIds = new List<String>();
        for(VisitWrapper visit : visits) {
            if(String.isNotBlank(visit.doctorId)) {
                accountIds.add(visit.doctorId);
            }
            if(String.isNotBlank(visit.companyId)) {
                accountIds.add(visit.companyId);
            }
            if(String.isNotBlank(visit.branchId)) {
                accountIds.add(visit.branchId);
            }
        }
        List<Account> accounts = [SELECT Id, External_Id__c FROM Account WHERE External_Id__c IN :accountIds];
        Map<String, Id> accountMap = new Map<String, Id>();
        for(Account acc : accounts) {
            accountMap.put(acc.External_Id__c, acc.Id);
        }
        return accountMap;
    }
    
    global class VisitWrapper {
        public String visitDate;
        public String visitId;
        public String visitNumber;
        public String customerId;
        public String patientType;
        public String companyId;
        public String doctorId;
        public String branchId;
        public Decimal totalValue;
        public Decimal patientValue;
        public Decimal insuranceValue;
        public Decimal discount;
        public Decimal finalValue;
        public Decimal finalPatientValue;
        public Decimal finalInsuranceValue;
        public List<ServiceWrapper> service;
    }
    
    global class ServiceWrapper {
        public String serviceId;
        public String codeId;
        public Decimal totalValue;
        public Decimal patientValue;
        public Decimal finalValue;
        public Decimal insuranceValue;
        public Decimal discount;
        public Decimal finalPatientValue;
        public Decimal finalInsuranceValue;
        public List<ProfileServiceWrapper> profileService;
    }
    
    global class ProfileServiceWrapper {
        public String serviceId;
        public String codeId;
        public Decimal totalValue;
    }
    
    global class ResponseWrapper {
        public String status;
        public String status_code;
        public String message;
        public String data;
    }

    global class CustomException extends Exception {}
}