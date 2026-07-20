public class LMS_SendAccountAPI {
    public static void sendAccounts(List<Account> accounts) {
        if (accounts.isEmpty()) return;
        Account mainAccount = [SELECT Id, Name, Category__c, AccountType__c, Speciality_Name__c,
        Company_key__c, Fax, Email__c, Contracted_Mobile__c, Phone,
        CreatedById, ShippingStreet
        FROM Account where Id =:accounts[0].Id
            ];
        accounts[0] = mainAccount;
        List<AccountBaseClass.AccountDTO> dtoList = mapToDTO(accounts);
        ResponseWrapper responseWrapper = SendRequest(dtoList);
        System.debug('ResponseWrapper: ' + responseWrapper);
        
        if (responseWrapper != null && responseWrapper.RESPONSESTATUSCODE == '200' && String.isNotBlank(responseWrapper.IDHID)) {
            Account accToUpdate = accounts[0];
            accToUpdate.External_Id__c = responseWrapper.IDHID;
            try {
                update accToUpdate;
            } catch (DmlException e) {
                System.debug('Failed to update Account with IDHID: ' + e.getMessage());
            }
        } else {
            System.debug('No IDHID returned or unsuccessful response.');
        }
    }
    
    public static List<AccountBaseClass.AccountDTO> mapToDTO(List<Account> accounts) {
        List<AccountBaseClass.AccountDTO> dtoList = new List<AccountBaseClass.AccountDTO>();
        for (Account acc : accounts) {
            AccountBaseClass.AccountDTO dto = new AccountBaseClass.AccountDTO();
            dto.Category = acc.Category__c;
            dto.CustomerType = acc.AccountType__c;
            //dto.Speciality = acc.Speciality_Name__c;
            //dto.buildingNumber = acc.Building_Number__c;
            dto.companyKey = acc.Company_key__c;
            dto.isActive = true;
            dto.fax = String.valueOf(acc.Fax);
            dto.email = acc.Email__c;
            dto.mobile = String.valueOf(acc.Contracted_Mobile__c);
            //dto.zoneId = acc.Zone_ID__c;
            dto.phone = String.valueOf(acc.Phone);
            dto.RegisteringUserID = acc.CreatedById;
            dto.address = acc.ShippingStreet;
            dto.accountId = acc.Id;
            dto.name = acc.Name;
            dtoList.add(dto);
        }
        return dtoList;
    }
    
    public static ResponseWrapper SendRequest(List<AccountBaseClass.AccountDTO> dtoList) {
        ResponseWrapper responseWrapper = new ResponseWrapper();
        
        if (dtoList.isEmpty()) {
            responseWrapper.RESPONSEMESSAGE = 'Failed';
            responseWrapper.RESPONSESTATUSCODE = 'EMPTY_LIST';
            return responseWrapper;
        }
        
        try {
            String bearerToken = GlobalAccessToken.getSavedAccessToken();
            System.debug('Bearer Token : ' + bearerToken);
            
            
            
            Http http = new Http();
            HttpRequest req = new HttpRequest();
            req.setEndpoint('https://crmstaging-api.idhcorp.com/api/v1/Customer/sync'); // Replace with actual endpoint
                req.setHeader('Content-Type', 'application/json');
            //replace with saved token in metadata
            
            req.setHeader('Authorization', 'Bearer ' + '3kitbFRcvi4IvzEIqgqOT1PiA8SDq8WW0tCcNasdGfpyrNuHvjAyna17AqolEabBzjpSlGWXorgwwhS9kIA6bNv4hcbqK5-B0tk35PivT4FLaIJLeirxSSW0G-r9qI-PddJMccu6RN-nYJtZlP-YjjaZ3mN3WCffRB1awFifMCyzaP-WZ0m3n1BHWMFEo9wF5pejsowwwlSEczVqVb4IsZY2GKNzm1_edELEXhT5A-1Q694oizA2cCDUW9O8QvyuCSdcwShk6UJc4lsIa7NNiYDtPSReFKhYFx7sbxaM9c-erYYG428WMiOgPJp64S_aKvr1BjrMdboprcHUOPZZqw');
            
            req.setMethod('POST');
            String jsonPayload = JSON.serialize(dtoList);
            // String jsonPayload = '[{"name": "ibrahim awad5","address": "Fisal","phone": "","mobile": "01009185731","fax": "","companyKey": "10", "Speciality": "1","Category": "","CustomerType": "","buildingNumber": "","isActive":true,"email": "", "zoneId": "","RegisteringUserID": "123456","accountId": "1234567"}]';
            req.setBody(jsonPayload);
            req.setTimeout(20000);
            System.debug(req);
            System.debug(req.getHeader('Authorization'));
            System.debug(req.getBody());
            HttpResponse res = http.send(req);
            System.debug(res);
            
            if (res.getStatusCode() == 200 || res.getStatusCode() == 201) {
                System.debug('Response Body : ' + res.getBody());
                responseWrapper = (ResponseWrapper) JSON.deserialize(res.getBody(), ResponseWrapper.class);
            } else {
                responseWrapper.RESPONSEMESSAGE = 'Failed';
                responseWrapper.RESPONSESTATUSCODE = String.valueOf(res.getStatusCode());
            }
        } catch (Exception e) {
            responseWrapper.RESPONSEMESSAGE = 'Error';
            responseWrapper.RESPONSESTATUSCODE = 'EXCEPTION';
        }
        
        return responseWrapper;
    }
    
    class ResponseWrapper {
        public String RESPONSESTATUSCODE;
        public String RESPONSEMESSAGE;
        public String IDHID ;
    }
}