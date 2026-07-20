@isTest
private class mrmMapConfigControllerTest {
    @isTest
    static void getMapboxTokenReturnsValueFromDefaultConfig() {
        Map_Config__mdt config = [
            SELECT Mapbox_Token__c
            FROM Map_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];

        System.assertNotEquals(
            null,
            config,
            'Expected the Default Map Config custom metadata record to exist.'
        );
        System.assert(
            !String.isBlank(config.Mapbox_Token__c),
            'Expected Mapbox_Token__c on the Default Map Config record to be populated.'
        );

        Test.startTest();
        String token = mrmMapConfigController.getMapboxToken();
        Test.stopTest();

        System.assertEquals(
            config.Mapbox_Token__c,
            token,
            'Controller should return the token from the Default Map Config custom metadata record.'
        );
    }
}