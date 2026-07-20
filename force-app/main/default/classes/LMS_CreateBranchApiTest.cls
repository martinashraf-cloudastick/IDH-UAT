@isTest
private class LMS_CreateBranchApiTest {

    /**
     * Creates a valid request DTO for testing
     * @return List of branch records to create
     */
    private static List<Map<String, Object>> createValidRequestDTO() {
        List<Map<String, Object>> branches = new List<Map<String, Object>>();
        
        Map<String, Object> branch = new Map<String, Object>{
            'branchId' => 1000000002,
            'name' => 'testsub1',
            'address' => 'TestBranch',
            'phone' => 'ت/ 0643566386 ت/ 0643566387 م/ 011177730',
            'mobile' => null,
            'fax' => null,
            'buildingNumber' => null,
            'isActive' => 'true',
            'email' => null,
            'companyKey' => 20,
            'shipoxid' => '1304663922',
            'zoneid' => 200,
            'RegisteringUserID' => 0,
            'area' => null,
            'region' => 'Canal'
        };
        
        branches.add(branch);
        return branches;
    }

    @IsTest
    static void testCreateBranches_Success() {
        TestDataFactory.createCustomSettings(true);
        // Create a mock request
        RestRequest request = new RestRequest();
        request.requestURI = '/services/apexrest/createBranches';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(JSON.serialize(createValidRequestDTO()));
        RestContext.request = request;

        // Call the API method
        LMS_CreateBranchApi.ResponseWrapper response = LMS_CreateBranchApi.createRecords();

        // Assertions
        System.assertEquals(true, response.success, 'Expected success response');
        System.assertEquals('Branches processed successfully', response.message, 'Unexpected response message');
        System.assertEquals(0, response.failedRecords.size(), 'Unexpected failed records');
    }
}