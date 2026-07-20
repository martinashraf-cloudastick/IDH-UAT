@IsTest
private class mrmDistanceCalculateInvocableTest {

    @IsTest
    static void testSingleDistanceCalculation() {
        // Arrange: Set up coordinates (San Francisco to Los Angeles)
        mrmDistanceCalculateInvocable.DistanceRequest req = new mrmDistanceCalculateInvocable.DistanceRequest();
        req.lat1 = 37.7749;
        req.lon1 = -122.4194;
        req.lat2 = 34.0522;
        req.lon2 = -118.2437;
        
        List<mrmDistanceCalculateInvocable.DistanceRequest> requests = new List<mrmDistanceCalculateInvocable.DistanceRequest>{ req };
        
        // Act
        Test.startTest();
        List<Double> results = mrmDistanceCalculateInvocable.getDistance(requests);
        Test.stopTest();
        
        // Assert
        System.assertEquals(1, results.size(), 'Should return exactly one result list item.');
        System.assertNotEquals(null, results[0], 'Result should not be null.');
        System.assert(results[0] > 0, 'Distance should be greater than zero.');
        
        // SF to LA is roughly 347 miles. Asserting within a reasonable margin of error.
        System.assert(results[0] > 340 && results[0] < 360, 'Distance should be approximately 347 miles.');
    }

    @IsTest
    static void testBulkDistanceCalculation() {
        // Arrange: Create 200 requests to test Flow bulkification limits
        List<mrmDistanceCalculateInvocable.DistanceRequest> bulkRequests = new List<mrmDistanceCalculateInvocable.DistanceRequest>();
        
        for(Integer i = 0; i < 200; i++) {
            mrmDistanceCalculateInvocable.DistanceRequest req = new mrmDistanceCalculateInvocable.DistanceRequest();
            // Slightly varying the latitude to simulate different records
            req.lat1 = 37.7749 + (i * 0.01);
            req.lon1 = -122.4194;
            req.lat2 = 34.0522;
            req.lon2 = -118.2437;
            bulkRequests.add(req);
        }

        // Act
        Test.startTest();
        List<Double> results = mrmDistanceCalculateInvocable.getDistance(bulkRequests);
        Test.stopTest();

        // Assert
        System.assertEquals(200, results.size(), 'Should return exactly 200 results to match the bulk input size.');
        for(Double distance : results) {
            System.assertNotEquals(null, distance, 'No bulk result should be null.');
        }
    }
    
    @IsTest
    static void testZeroDistance() {
        // Arrange: Set up identical coordinates (Cairo, Egypt)
        mrmDistanceCalculateInvocable.DistanceRequest req = new mrmDistanceCalculateInvocable.DistanceRequest();
        req.lat1 = 30.0444; 
        req.lon1 = 31.2357;
        req.lat2 = 30.0444;
        req.lon2 = 31.2357;
        
        List<mrmDistanceCalculateInvocable.DistanceRequest> requests = new List<mrmDistanceCalculateInvocable.DistanceRequest>{ req };
        
        // Act
        Test.startTest();
        List<Double> results = mrmDistanceCalculateInvocable.getDistance(requests);
        Test.stopTest();
        
        // Assert
        System.assertEquals(0, results[0], 'Distance between the exact same coordinates should be 0.');
    }
}