public with sharing class GlobalAccessToken {

    @InvocableMethod(label = 'Fetch and Save Access Token' description = 'Fetches an OAuth access token and saves it to the Authorization custom metadata.')
    public static void fetchAndSaveAccessToken() {
        try {
            Authorization__mdt authRecord = [
                SELECT Id, Endpoint__c, Username__c, Password__c, Token__c, DeveloperName
                FROM Authorization__mdt
                LIMIT 1
            ];

            if (authRecord != null) {
                // Always fetch new token (no expiry logic)
                fetchAccessToken(authRecord.Endpoint__c, authRecord.Username__c, authRecord.Password__c,authRecord.DeveloperName);

            } else {
                System.debug('No Authorization metadata record found.');
            }
        } catch (Exception ex) {
            System.debug('Error: ' + ex.getMessage());
        }
    }
    @future(callout=true)
    public static void fetchAccessToken(String endpoint, String clientId, String clientSecret ,String devName) {
        try {
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('POST');
            request.setHeader('Content-Type', 'application/json');

            Map<String, Object> requestMap = new Map<String, Object>();
            requestMap.put('Username', clientId);
            requestMap.put('Password', clientSecret);
            String jsonBody = JSON.serialize(requestMap);
            System.debug('jsonBody >> ' + jsonBody);
            request.setBody(jsonBody);

            Http http = new Http();
            HttpResponse response = http.send(request);

            if (response.getStatusCode() == 200) {
                Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
                String newToken =  (String) responseBody.get('access_token');
                if (!String.isBlank(newToken)) {
                    updateCustomMetadata(devName, newToken);
                    System.debug('Token: ' + newToken);
                    System.debug('Token updated successfully.');
                } else {
                    System.debug('Failed to fetch a valid token.');
                }
            } else {
                System.debug('Token fetch failed: ' + response.getStatus());
                return ;
            }
        } catch (Exception ex) {
            System.debug('Error fetching access token: ' + ex.getMessage());
            return ;
        }
    }

    private static void updateCustomMetadata(String developerName, String accessToken) {
        try {
            MetadataService.MetadataPort service = MetadataServiceUtil.createService();

            MetadataService.CustomMetadata customMetadata = new MetadataService.CustomMetadata();
            customMetadata.fullName = 'Authorization__mdt.' + developerName;
            customMetadata.label = developerName;

            MetadataService.CustomMetadataValue tokenField = new MetadataService.CustomMetadataValue();
            tokenField.field = 'Token__c';
            tokenField.value = accessToken;

            customMetadata.values = new List<MetadataService.CustomMetadataValue> {
                tokenField
            };

            List<MetadataService.UpsertResult> upsertResults = service.upsertMetadata(
                new List<MetadataService.Metadata> { customMetadata }
            );

            for (MetadataService.UpsertResult result : upsertResults) {
                if (result.success) {
                    System.debug('Custom metadata updated successfully: ' + result.fullName);
                } else {
                    for (MetadataService.Error error : result.errors) {
                        System.debug('Error: ' + error.message);
                    }
                }
            }
        } catch (Exception ex) {
            System.debug('Error in updateCustomMetadata: ' + ex.getMessage());
        }
    }

    public static String getSavedAccessToken() {
        try {
            Authorization__mdt authRecord = [
                SELECT Token__c
                FROM Authorization__mdt
                LIMIT 1
            ];

            if (authRecord != null && !String.isBlank(authRecord.Token__c)) {
                System.debug('Using saved token.');
                return authRecord.Token__c;
            } else {
                System.debug('No valid token found in metadata.');
                return null;
            }
        } catch (Exception ex) {
            System.debug('Error fetching saved token: ' + ex.getMessage());
            return null;
        }
    }
}