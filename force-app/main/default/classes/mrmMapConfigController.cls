public with sharing class mrmMapConfigController {
    @AuraEnabled(cacheable=true)
    public static String getMapboxToken() {
        List<Map_Config__mdt> configs = [
            SELECT Mapbox_Token__c
            FROM Map_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];
        if (configs.isEmpty() || String.isBlank(configs[0].Mapbox_Token__c)) {
            throw new AuraHandledException('Mapbox token not configured. Set it in Map Config custom metadata.');
        }
        return configs[0].Mapbox_Token__c;
    }
}