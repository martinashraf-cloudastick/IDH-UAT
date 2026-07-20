public class mrmDistanceCalculateInvocable {
    
    @InvocableMethod(label='Calculate Distance (Miles)' description='Returns the distance in miles between two coordinates')
    public static List<Double> getDistance(List<DistanceRequest> requests) {
        List<Double> results = new List<Double>();
        
        for (DistanceRequest req : requests) {
            Location loc1 = Location.newInstance(req.lat1, req.lon1);
            Location loc2 = Location.newInstance(req.lat2, req.lon2);
            results.add(Location.getDistance(loc1, loc2, 'mi'));
        }
        return results;
    }

    public class DistanceRequest {
        @InvocableVariable(required=true label='Latitude 1') public Decimal lat1;
        @InvocableVariable(required=true label='Longitude 1') public Decimal lon1;
        @InvocableVariable(required=true label='Latitude 2') public Decimal lat2;
        @InvocableVariable(required=true label='Longitude 2') public Decimal lon2;
    }
}