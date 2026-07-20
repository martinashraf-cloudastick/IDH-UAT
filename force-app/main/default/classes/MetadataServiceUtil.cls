public class MetadataServiceUtil {
    public static MetadataService.MetadataPort createService() {
        MetadataService.MetadataPort service = new MetadataService.MetadataPort();
        service.SessionHeader = new MetadataService.SessionHeader_element();
        service.SessionHeader.sessionId = UserInfo.getSessionId();

        // Set the endpoint to the Metadata API URL
        String metadataServerUrl = URL.getOrgDomainUrl().toExternalForm() + '/services/Soap/m/56.0';
        service.endpoint_x = metadataServerUrl;

        return service;
    }
}