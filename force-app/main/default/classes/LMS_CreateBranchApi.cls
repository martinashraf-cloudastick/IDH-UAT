@RestResource(urlMapping='/Branch/sendToLMS')
global with sharing class LMS_CreateBranchApi {
    
    @HttpPost
    global static ResponseWrapper createRecords() {
        ResponseWrapper response = new ResponseWrapper();
        RestRequest request = RestContext.request;
        List<RequestWrapper> requestDTOList = (List<RequestWrapper>) JSON.deserialize(request.requestBody.toString(), List<RequestWrapper>.class);
        
        List<Account> branchesToInsert = new List<Account>();
        List<String> failedBranches = new List<String>();
        List<String> createdRecords = new List<String>();
        
        try {
            if (requestDTOList == null || requestDTOList.isEmpty()) {
                throw new CustomException('No branch data provided');
            }
            
            RecordType branchRT = [SELECT Id FROM RecordType WHERE DeveloperName='Branch' LIMIT 1];
            Map<String,String> externalIDMap = new Map<String,String>();

            for(Account acc:[Select Id, External_ID__c,external_id_clean__c from Account where record_type_name__c = 'Branch']) {
                externalIDMap.put(acc.external_id_clean__c, acc.External_ID__c);
            }
            system.debug('External ID Map: ' + externalIDMap);
            for (RequestWrapper requestDTO : requestDTOList) {
                try {
                   String companyKey = String.valueOf(requestDTO.companyKey);
                    if (String.isBlank(requestDTO.branchId) || String.isBlank(requestDTO.name) || String.isBlank(companyKey)) {
                        throw new CustomException('Missing required fields for branch: ' + requestDTO.branchId);
                    }

                    Double lat = requestDTO.Latitude != null ? Decimal.valueOf(requestDTO.Latitude) : null;
                    Double lng = requestDTO.Longitude != null ? Decimal.valueOf(requestDTO.Longitude) : null;
                   
                                           
                    Account branch = new Account(
                        RecordTypeId = branchRT.Id,
                        Name = requestDTO.name,
                        Company_key__c = companyKey,
                        Phone = requestDTO.phone,
                        Fax = requestDTO.fax,
                        ShippingStreet = requestDTO.address,
                        Email__c = requestDTO.email,
                        external_Id__c = externalIDMap.containsKey(requestDTO.branchId) ? externalIDMap.get(requestDTO.branchId) : requestDTO.branchId,
                        Region__c = requestDTO.region,
                        area__c = requestDTO.area,
                        Account_Location__Latitude__s = lat,
                        Account_Location__Longitude__s = lng,
                        Arabic_Name__c = requestDTO.arabicName,     
                        TransactionStatus__c = requestDTO.TransactionStatus,   
                        Last_Integration__c = DateTime.now(),        
                        status__c = (requestDTO.isActive == 'True') ? '-1' : '0',
                        sub_Company__c = companyKey != '10' ? companyKey != '15'?'Borgscan':'Al Borg' : 'Al Mokhtabar'
                        );

                    
                    branchesToInsert.add(branch);
                } catch (Exception e) {
                    failedBranches.add('BranchId: ' + requestDTO.branchId + ' Error: ' + e.getMessage());
                }
            }
            
            if (!branchesToInsert.isEmpty()) {
                upsert branchesToInsert External_ID__c;
                for (Account branch : branchesToInsert) {
                    createdRecords.add(branch.Id);
                }
            }
            
            response.success = true;
            response.message = 'Branches processed successfully';
            response.failedRecords = failedBranches;
           // response.createdRecords = createdRecords;
            
        } catch (CustomException ex) {
            response.success = false;
            response.message = ex.getMessage();
        } catch (Exception ex) {
            response.success = false;
            response.message = 'An error occurred: ' + ex.getMessage();
        }
    
        return response;
    }
    
    // Wrapper class for request body
    global class RequestWrapper {
        public String branchId;
        public String name;
        public Decimal companyKey;
        public String address;
        public String phone;
        public String mobile;
        public String fax;
        public String buildingNumber;
        public String isActive;
        public String email;
        public String shipoxId;
        public String area;
        public String region;
        public String zoneId;
        public String RegisteringUserID;
        public String Latitude;
        public String Longitude;
        public String arabicName;
        public String TransactionStatus;
    }

    // Wrapper class for response
    global class ResponseWrapper {
        public Boolean success;
        public String message;
        public List<String> failedRecords;
        //public List<String> createdRecords;
    }

    // Custom exception handling
    global class CustomException extends Exception {}
}