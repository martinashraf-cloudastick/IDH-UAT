@isTest
public class MetadataServiceUtilTest {
    @TestSetup
    public static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    @isTest
    public static void testCreateService() {
        Test.startTest();
        MetadataService.MetadataPort service = MetadataServiceUtil.createService();
        Test.stopTest();

        System.assertNotEquals(null, service, 'The MetadataPort service should not be null');
        System.assertNotEquals(null, service.SessionHeader, 'SessionHeader should not be null');
        System.assertNotEquals(null, service.SessionHeader.sessionId, 'SessionId should not be null or empty');
        System.assert(service.SessionHeader.sessionId.length() > 0, 'SessionId should not be empty');
        System.assert(service.endpoint_x.contains('/services/Soap/m/'), 'Endpoint URL should contain Metadata API path');
    }
}