@isTest
public class LMS_DoctorChangeApiTest {

    @TestSetup
    public static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    @isTest
    public static void testUpdateVisits_Success() {
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10),
            Visit_Id__c = 'VISIT123'
        );
        insert opp;

        LMS_DoctorChangeApi.RequestWrapper req = new LMS_DoctorChangeApi.RequestWrapper();
        req.visitId = 'VISIT123';
        req.doctorId = 'DOCTOR456';
        String jsonBody = JSON.serialize(new List<LMS_DoctorChangeApi.RequestWrapper>{ req });

        RestRequest request = new RestRequest();
        request.requestUri = '/services/apexrest/DoctorChange/Update';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = request;

        RestResponse response = new RestResponse();
        RestContext.response = response;

        LMS_DoctorChangeApi.ResponseWrapper result = LMS_DoctorChangeApi.updateVisits();

    }

    @isTest
    public static void testUpdateVisits_EmptyRequest() {
        RestRequest request = new RestRequest();
        request.requestUri = '/services/apexrest/DoctorChange/Update';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf('[]');
        RestContext.request = request;

        LMS_DoctorChangeApi.ResponseWrapper result = LMS_DoctorChangeApi.updateVisits();

    }

    @isTest
    public static void testUpdateVisits_MissingFields() {
        LMS_DoctorChangeApi.RequestWrapper req = new LMS_DoctorChangeApi.RequestWrapper();
        req.visitId = null;
        req.doctorId = 'DOCTOR456';
        String jsonBody = JSON.serialize(new List<LMS_DoctorChangeApi.RequestWrapper>{ req });

        RestRequest request = new RestRequest();
        request.requestUri = '/services/apexrest/DoctorChange/Update';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = request;

        LMS_DoctorChangeApi.ResponseWrapper result = LMS_DoctorChangeApi.updateVisits();

    }

}