@RestResource(urlMapping='/Visit/Create')
@SuppressWarnings('PMD')
global with sharing class CreateUpdateVisitApiHelper {
    
    public static final String DR_TYPE = '_Dr Lead';
    public static final String CORP_TYPE = '_Corporate Lead';
    public static final String HOSP_TYPE = '_Hospital lead';
    public static final String CLIN_TYPE = '_Clinic Lead';
    public static final String LAB_TYPE = '_Lab Lead';
    public static final String Part_TYPE = '_Partner Lead';
    public static final String WALKIN_TYPE = '_Walk-In';
	public static final String Child_TYPE = '_Contracted';    
    
    
    public static final String BR_TYPE = '_Branch';
    public static Map<String,Account> branchAccountMap = new Map<String,Account>();
    
    global CreateUpdateVisitApiHelper() {}
    @HttpPost
    global static ResponseWrapper processRequest() {
        Long apiStartTime = System.currentTimeMillis();
        System.debug('TIMING: API call started at ' + apiStartTime);
        try {
            DateTime startTime = DateTime.now();
            String requestBody = RestContext.request.requestBody.toString();
            
            // Validate that the JSON is properly formatted
            if (requestBody == null || requestBody.trim().length() == 0) {
                ResponseWrapper errorResponse = new ResponseWrapper();
                errorResponse.success = false;
                errorResponse.status = 'ERROR';
                errorResponse.status_code = '400';
                errorResponse.message = 'Request body is empty';
                return errorResponse;
            }
            
            // Try to parse the JSON - handle both direct array and wrapper formats
            Long parseStartTime = System.currentTimeMillis();
            RequestWrapper requestWrapper = new RequestWrapper();
            
            // Check if the JSON starts with '[' (array) or '{' (object)
                if (requestBody.trim().startsWith('[')) {
                    // Direct array of visits
                    List<VisitWrapper> visits = (List<VisitWrapper>) JSON.deserialize(requestBody, List<VisitWrapper>.class);
                    requestWrapper.visits = visits;
                } else {
                    // Standard RequestWrapper format
                    requestWrapper = (RequestWrapper) JSON.deserialize(requestBody, RequestWrapper.class);
                }
                
                Long parseEndTime = System.currentTimeMillis();
                Long parsingTimeMs = (parseEndTime - parseStartTime);
                System.debug('TIMING: JSON parsing took ' + parsingTimeMs + ' ms');
                
                Long apiEndTime = System.currentTimeMillis();
                Long totalApiTimeMs = (apiEndTime - apiStartTime);
                System.debug('TIMING: Total API processing time before createUpdateVisit: ' + totalApiTimeMs + ' ms');
                return createUpdateVisit(requestWrapper);
            } catch (JSONException je) {
                System.debug('TIMING: JSON parsing error');
                ResponseWrapper errorResponse = new ResponseWrapper();
                errorResponse.success = false;
                errorResponse.status = 'ERROR';
                errorResponse.status_code = '400';
                errorResponse.message = 'Invalid JSON format: ' + je.getMessage();
                return errorResponse;
            } catch (Exception e) {
                System.debug('TIMING: General error');
                ResponseWrapper errorResponse = new ResponseWrapper();
                errorResponse.success = false;
                errorResponse.status = 'ERROR';
                errorResponse.status_code = '500';
                errorResponse.message = 'Error processing request: ' + e.getMessage();
                return errorResponse;
            }
        }
        
        
        global static ResponseWrapper createUpdateVisit(RequestWrapper requestWrapper) {
            Long methodStartTime = System.currentTimeMillis();
            ResponseWrapper responseWrapper = new ResponseWrapper();
            responseWrapper.success = true;
            responseWrapper.status = 'SUCCESS';
            responseWrapper.status_code = '200';
            responseWrapper.message = 'Visits created successfully';
            Id standardPricebookId = null;
            Id lmsVisitRecordTypeId = null;
            try {
                Long queryStartTime = System.currentTimeMillis();
                standardPricebookId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;
                lmsVisitRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
                Long queryTimeMs = (System.currentTimeMillis() - queryStartTime);
                System.debug('TIMING: Standard pricebook and record type query took ' + queryTimeMs + ' ms');
            } catch (Exception e) {
                responseWrapper.success = false;
                responseWrapper.status = 'ERROR';
                responseWrapper.status_code = '500';
                responseWrapper.message = 'Failed to find standard pricebook or LMS Visit Record Type: ' + e.getMessage();
                return responseWrapper;
            }
            if(requestWrapper.visits == null || requestWrapper.visits.isEmpty()){
                responseWrapper.success = false;
                responseWrapper.status = 'ERROR';
                responseWrapper.status_code = '400';
                responseWrapper.message = 'No visits provided in request';
                return responseWrapper;
            }
            List<VisitWrapper> visits = requestWrapper.visits;
            Long mappingStartTime = System.currentTimeMillis();
            Long mappingTimeMs = (System.currentTimeMillis() - mappingStartTime);
            System.debug('TIMING: Account mapping queries took ' + mappingTimeMs + ' ms');
            List<Opportunity> oppList = new List<Opportunity>();
            Account accountIdToUse = null;
            for(Account acc :[SELECT Id FROM Account WHERE Name = 'LMS Integration']){
                accountIdToUse = acc;
            }
            
            Map<String, List<ServiceWrapper>> serviceMap = new Map<String, List<ServiceWrapper>>();
            for(VisitWrapper visit : visits){
                if(visit.service != null){
                    serviceMap.put(visit.visitId, visit.service);
                }
                if(visit.visitId == null || visit.visitDate == null){
                    responseWrapper.success = false;
                    responseWrapper.status = 'ERROR';
                    responseWrapper.status_code = '400';
                    responseWrapper.message = 'Invalid visit data';
                    responseWrapper.failedVisits.add(new FailedVisit(visit.visitId, 'Invalid visit data'));
                    continue;
                }
                
                // if(doctorAccountId == null || branchAccountId == null ){
                    //     responseWrapper.success = false;
                    //     responseWrapper.status = 'ERROR';
                    //     responseWrapper.status_code = '400';
                    //     responseWrapper.message = 'Invalid visit Accounts Id';
                    //     responseWrapper.failedVisits.add(new FailedVisit(visit.visitId, 'Invalid visit Accounts Id'));
                    //     continue;
                // }
                
                
              
                // Skip if no valid account ID is found
                if (accountIdToUse == null) {
                    responseWrapper.success = false;
                    responseWrapper.status = 'ERROR';
                    responseWrapper.status_code = '400';
                    responseWrapper.message = 'Invalid visit Accounts Id';
                    responseWrapper.failedVisits.add(new FailedVisit(visit.visitId, 'No valid account found for visit'));
                    continue;
                }
                
                Opportunity opp = new Opportunity(
                    RecordTypeId = lmsVisitRecordTypeId,
                Name = visit.visitNumber != null ? visit.visitNumber : 'Unknown Visit',
                CloseDate = Date.valueOf(visit.visitDate),
                StageName = 'Closed Won',
                AccountId = accountIdToUse.Id,
                Pricebook2Id = standardPricebookId
                    );
                opp.visitDate__c = visit.visitDate != null ? Date.valueOf(visit.visitDate) : null;
                opp.visitNumber__c = visit.visitNumber;
                opp.Visit_Id__c = visit.visitId;
                opp.Customer_Account_Type__c = visit.AccountType;
                opp.customerId__c = visit.customerAccountId;
                opp.patientType__c = visit.patientType;
                opp.companyId__c = String.valueOf(visit.companykey);
                opp.doctorId__c = visit.doctorAccountID;
                opp.branchId__c = visit.branchId;
                opp.totalValue__c = visit.totalValue != null ? visit.totalValue : 0;
                opp.patientValue__c = visit.patientValue != null ? visit.patientValue : 0;
                opp.insuranceValue__c = visit.insuranceValue != null ? visit.insuranceValue : 0;
                opp.discount__c = visit.discountValue != null ? visit.discountValue : 0;
                opp.finalValue__c = visit.finalValue != null ? visit.finalValue : 0;
                opp.finalPatientValue__c = visit.finalPatientValue != null ? visit.finalPatientValue : 0;
                opp.finalInsuranceValue__c = visit.finalInsuranceValue != null ? visit.finalInsuranceValue : 0;
                opp.patientPercent__c = visit.patientPercent != null ? visit.patientPercent : 0;
                opp.Transaction_Status__c = visit.Transaction_Status;
                opp.Revenue_Type__c = visit.visitType;
                opp.patientId__c = visit.patientId;
                opp.childCustomerId__c = visit.childcustomer;
                opp.Revenue_Allocated__c = 'Not Allocated';
                opp.Assigned_User_Revenue_Allocation__c = 'Not Allocated';
                opp.Last_Integration__c = DateTime.now();
                try {
                    opp.Data_Time_Update__c = String.isEmpty(visit.UpdateDataTime) ? null : DateTime.ValueofGmt(visit.UpdateDataTime.replace('T', ' '));
                } catch (Exception e) {
                    opp.Data_Time_Update__c = null;
                    System.debug('TIMING: Error parsing UpdateDataTime');
                }
                oppList.add(opp);
            }
            try {
                Long upsertStartTime = System.currentTimeMillis();
                Database.UpsertResult[] results = Database.upsert(oppList, Opportunity.Visit_Id__c);
                Long upsertTimeMs = (System.currentTimeMillis() - upsertStartTime);
                System.debug('TIMING: Opportunity upsert took ' + upsertTimeMs + ' ms');
                
            } catch (Exception e) {
                responseWrapper.success = false;
                responseWrapper.status = 'ERROR';
                responseWrapper.status_code = '500';
                responseWrapper.message = 'Failed to upsert opportunities: ' + e.getMessage();
                return responseWrapper;
            }
            //--Start Youssef service removal if same opprtunity is sent 
         try {
    Set<Id> oppIds = new Set<Id>();
    for (Opportunity opp : oppList) {
        if (opp.Id != null) {
            oppIds.add(opp.Id);
        }
    }
    if (!oppIds.isEmpty()) {
        List<OpportunityLineItem> existingLineItems = [
            SELECT Id, Allocation_Status__c 
            FROM OpportunityLineItem
            WHERE OpportunityId IN :oppIds
        ];

        List<OpportunityLineItem> itemsToDelete = new List<OpportunityLineItem>();
        List<OpportunityLineItem> itemsToReset = new List<OpportunityLineItem>();

        for (OpportunityLineItem oli : existingLineItems) {
            if (oli.Allocation_Status__c == 'Allocated' || oli.Allocation_Status__c == 'Excluded') {
                oli.Allocation_Status__c  = 'Not Allocated';
                itemsToReset.add(oli);
            } else {
                // Safe to delete
                itemsToDelete.add(oli);
            }
        }

        if (!itemsToDelete.isEmpty()) {
            delete itemsToDelete;
        }
        if (!itemsToReset.isEmpty()) {
            update itemsToReset;
        }
    }
} catch (Exception e) {
    responseWrapper.success = false;
    responseWrapper.status = 'ERROR';
    responseWrapper.status_code = '500';
    responseWrapper.message = 'Failed to delete existing line items: ' + e.getMessage();
    return responseWrapper;
}
       
       // --END     
            
            Set<String> productIds = new Set<String>();
            for(Opportunity opp : oppList){
                if(opp.Visit_Id__c != null){
                    List<ServiceWrapper> serviceWrapper = serviceMap.get(opp.Visit_Id__c);
                    if(serviceWrapper != null){
                        for(ServiceWrapper service : serviceWrapper){
                            if(service.serviceId != null && service.serviceTypeId != null && service.totalValue != null){
                                productIds.add(String.valueOf(service.serviceId) + '_' + String.valueOf(service.serviceTypeId));
                            }
                            if(service.profileService!= null){
                                for(ProfileServiceWrapper profileService : service.profileService){
                                    if(profileService.serviceId != null && profileService.serviceTypeId != null && profileService.totalValue != null){
                                        productIds.add(String.valueOf(profileService.serviceId) + '_' + String.valueOf(profileService.serviceTypeId));
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Long productQueryStartTime = System.currentTimeMillis();
            List<Product2> product2List = [SELECT Id, External_Id__c FROM Product2 WHERE External_Id__c IN :productIds];
            Long productQueryTimeMs = (System.currentTimeMillis() - productQueryStartTime);
            System.debug('TIMING: Product query took ' + productQueryTimeMs + ' ms');
            Map<String, Id> product2Map = new Map<String, Id>();
            List<Id> product2Ids = new List<Id>();
            for(Product2 product2 : product2List){
                product2Ids.add(product2.Id);
                product2Map.put(product2.External_Id__c, product2.Id);
            }
            Long pricebookQueryStartTime = System.currentTimeMillis();
            List<PricebookEntry> pricebookEntries =[
            SELECT Id, Product2Id, UnitPrice 
            FROM PricebookEntry 
            WHERE Pricebook2Id = :standardPricebookId 
            AND Product2Id IN :product2Ids
            AND IsActive = true
        ];
            Long pricebookQueryTimeMs = (System.currentTimeMillis() - pricebookQueryStartTime);
            System.debug('TIMING: Pricebook entries query took ' + pricebookQueryTimeMs + ' ms');
            Map<Id, Id> productToPricebookEntryMap = new Map<Id, Id>();
            for(PricebookEntry pricebookEntry : pricebookEntries){
                productToPricebookEntryMap.put(pricebookEntry.Product2Id, pricebookEntry.Id);
            }
            
            
            List<OpportunityLineItem> oppServiceList = new List<OpportunityLineItem>();
            List<OpportunityLineItem> profileServiceList = new List<OpportunityLineItem>();
            for(Opportunity opp : oppList){
                if(opp.Visit_Id__c == null){
                    continue;
                }else{
                    List<ServiceWrapper> serviceWrapper = serviceMap.get(opp.Visit_Id__c);
                    if(serviceWrapper != null){
                        for(ServiceWrapper service : serviceWrapper){
                            // Check for null service fields
                            if (service.serviceId == null || service.serviceTypeId == null) {
                                responseWrapper.failedVisits.add(new FailedVisit(opp.Visit_Id__c, 'Service has null serviceId or serviceTypeId'));
                                continue;
                            }
                            
                            String externalId = opp.Visit_Id__c + '_' + String.valueOf(service.serviceId) + '_' + String.valueOf(service.serviceTypeId);
                            String productExternalId = String.valueOf(service.serviceId) + '_' + String.valueOf(service.serviceTypeId);
                            Id product2Id = product2Map.get(productExternalId);
                            Id pricebookEntryId = product2Id != null ? productToPricebookEntryMap.get(product2Id) : null;
                            
                            if (product2Id == null || pricebookEntryId == null) {
                                responseWrapper.failedVisits.add(new FailedVisit(opp.Visit_Id__c, 'Product not found: ' + productExternalId));
                                continue;
                            }
                            
                            OpportunityLineItem oppService = new OpportunityLineItem(
                                OpportunityId = opp.Id,
                            PricebookEntryId = pricebookEntryId,
                            Quantity = service.quantity != null ? service.quantity : 1,
                            UnitPrice = service.totalValue != null ? service.totalValue : 0,
                            External_Id__c = externalId,
                            Service_Id__c = service.serviceId,
                            Patient_Value__c = service.patientValue != null ? service.patientValue : 0,
                            Final_Value__c = service.finalValue != null ? service.finalValue : 0,
                            Insurance_Value__c = service.insuranceValue != null ? service.insuranceValue : 0,
                            Discount__c = service.discountValue != null ? service.discountValue : 0,
                            Final_Patient_Value__c = service.finalPatientValue != null ? service.finalPatientValue : 0,
                            Final_Insurance_Value__c = service.finalInsuranceValue != null ? service.finalInsuranceValue : 0
                                );
                            oppServiceList.add(oppService);
                            if(service.profileService != null){
                                for(ProfileServiceWrapper profileService : service.profileService){
                                    // Check for null profile service fields
                                    if (profileService.serviceId == null || profileService.serviceTypeId == null) {
                                        responseWrapper.failedVisits.add(new FailedVisit(opp.Visit_Id__c, 'Profile service has null serviceId or serviceTypeId'));
                                        continue;
                                    }
                                    
                                    String externalIdprofile = opp.Visit_Id__c + '_' + String.valueOf(profileService.serviceId) + '_' + String.valueOf(profileService.serviceTypeId);
                                    String productExternalIdprofile = String.valueOf(profileService.serviceId) + '_' + String.valueOf(profileService.serviceTypeId);
                                    
                                    Id profileProduct2Id = product2Map.get(productExternalIdprofile);
                                    Id profilePricebookEntryId = profileProduct2Id != null ? productToPricebookEntryMap.get(profileProduct2Id) : null;
                                    
                                    if (profileProduct2Id == null || profilePricebookEntryId == null) {
                                        responseWrapper.failedVisits.add(new FailedVisit(opp.Visit_Id__c, 'Profile service product not found: ' + productExternalIdprofile));
                                        continue;
                                    }
                                    
                                    OpportunityLineItem profileServiceLineItem = new OpportunityLineItem(
                                        OpportunityId = opp.Id,
                                    PricebookEntryId = profilePricebookEntryId,
                                    Quantity = profileService.quantity  != null ? profileService.quantity : 1,
                                    UnitPrice = profileService.totalValue != null ? profileService.totalValue : 0,
                                    External_Id__c = externalIdprofile,
                                    Service_Id__c = profileService.serviceId,
                                    Patient_Value__c = profileService.patientValue != null ? profileService.patientValue : 0,
                                    Final_Value__c = profileService.finalValue != null ? profileService.finalValue : 0,
                                    Insurance_Value__c = profileService.insuranceValue != null ? profileService.insuranceValue : 0,
                                    Discount__c = profileService.discountValue != null ? profileService.discountValue : 0,
                                    Final_Patient_Value__c = profileService.finalPatientValue != null ? profileService.finalPatientValue : 0,
                                    Final_Insurance_Value__c = profileService.finalInsuranceValue != null ? profileService.finalInsuranceValue : 0
                                        );
                                    profileServiceList.add(profileServiceLineItem);
                                }
                            }
                        }
                    }
                }
            }
            try{
                Long lineItemUpsertStartTime = System.currentTimeMillis();
                Database.UpsertResult[] serviceResults = Database.upsert(oppServiceList, OpportunityLineItem.External_Id__c);
                Database.UpsertResult[] profileServiceResults = Database.upsert(profileServiceList, OpportunityLineItem.External_Id__c);
                Long lineItemUpsertTimeMs = (System.currentTimeMillis() - lineItemUpsertStartTime);
                System.debug('TIMING: Opportunity line items upsert took ' + lineItemUpsertTimeMs + ' ms');
            }catch(Exception e){
                responseWrapper.success = false;
                responseWrapper.status = 'ERROR';
                responseWrapper.status_code = '500';
                responseWrapper.message = 'Failed to upsert opportunity line items: ' + e.getMessage();
                return responseWrapper;
            }
            Long totalMethodTimeMs = (System.currentTimeMillis() - methodStartTime);
            System.debug('TIMING: Total createUpdateVisit method execution took ' + totalMethodTimeMs + ' ms');
            return responseWrapper;
        }
        
        

        
        /**
         * This method maps each (branchId, customerAccountId) pair from the given visits
         * to the corresponding lowest-level sub-company Account record.
         *
         * It traverses the Account hierarchy in the following order:
         * Company → Region → Area → Sub-company
         *
         * Returns a Map where each Pair(branchId, customerAccountId) maps to the appropriate sub-company Account Id.
         */
        
        global class RequestWrapper {
            public List<VisitWrapper> visits;
        }
        
        global class VisitWrapper {
            public String visitDate;
            public String visitId;
            public String visitNumber;
            public String customerAccountId;
            public String patientType;
            public Decimal companykey;
            public String doctorAccountID;
            public String branchId;
            public Decimal totalValue;
            public Decimal patientValue;
            public Decimal insuranceValue;
            public Decimal discountValue;
            public Decimal finalValue;
            public Decimal finalPatientValue;
            public Decimal finalInsuranceValue;
            public String Transaction_Status;
            public Decimal patientPercent;
            public String UpdateDataTime;
            public String visitType;
            public String patientId;
            public String AccountType;
            public String childCustomer; 
            public List<ServiceWrapper> service;
        }
        
        global class ServiceWrapper {
            public String serviceId;
            public Decimal serviceTypeId;
            public Decimal totalValue;
            public Decimal patientValue;
            public Decimal finalValue;
            public Decimal insuranceValue;
            public Decimal discountValue;
            public Decimal finalPatientValue;
            public Decimal finalInsuranceValue;
            public Decimal quantity;
            public List<ProfileServiceWrapper> profileService;
        }
        
        global class ProfileServiceWrapper {
            public String serviceId;
            public Decimal serviceTypeId;
            public Decimal totalValue;
            public Decimal patientValue;
            public Decimal finalValue;
            public Decimal insuranceValue;
            public Decimal discountValue;
            public Decimal finalPatientValue;
            public Decimal finalInsuranceValue;
            public Decimal quantity;
        }
        
        global class ResponseWrapper {
            public Boolean success;
            public String status;
            public String status_code;
            public String message;
            public List<FailedVisit> failedVisits;
            
            public ResponseWrapper() {
                this.failedVisits = new List<FailedVisit>();
            }
        }
        
        global class FailedVisit {
            public String visitId;
            public String errorMessage;
            
            public FailedVisit(String visitId, String errorMessage) {
                this.visitId = visitId;
                this.errorMessage = errorMessage;
            }
        }
        
        global class CustomException extends Exception {}
    }