public with sharing class AllocationExclusionService {

    public enum Flow { ACCOUNT, PRODUCT }

    @TestVisible
    private static Map<Flow, Set<String>> cache = new Map<Flow, Set<String>>();

    public static Set<String> getExcludedCodes(Flow flow) {
        System.debug('AllocationExclusionService.getExcludedCodes START - flow: ' + flow);
        if (cache.containsKey(flow)) {
            return cache.get(flow);
        }

        Set<String> codes = new Set<String>();
        List<Allocation_Excluded_Product_Type__mdt> records =
            loadActiveRecords(flow);
        for (Allocation_Excluded_Product_Type__mdt rec : records) {
            if (rec.Product_Type_Code__c != null) {
                codes.add(rec.Product_Type_Code__c);
            }
        }
        cache.put(flow, codes);
        System.debug('AllocationExclusionService.getExcludedCodes loaded ' + codes.size() + ' codes for ' + flow + ': ' + codes);
        return codes;
    }

    public static Boolean isExcluded(OpportunityLineItem oli, Flow flow) {
        if (oli == null || oli.Product2 == null || oli.Product2.Product_Type__c == null) {
            return false;
        }
        return getExcludedCodes(flow).contains(oli.Product2.Product_Type__c);
    }

    @TestVisible
    private static void overrideForTest(Flow flow, Set<String> codes) {
        cache.put(flow, codes);
    }

    private static List<Allocation_Excluded_Product_Type__mdt> loadActiveRecords(Flow flow) {
        if (flow == AllocationExclusionService.Flow.ACCOUNT) {
            return [
                SELECT Product_Type_Code__c
                FROM Allocation_Excluded_Product_Type__mdt
                WHERE Is_Active__c = TRUE
                  AND Applies_To_Account_Allocation__c = TRUE
            ];
        }
        return [
            SELECT Product_Type_Code__c
            FROM Allocation_Excluded_Product_Type__mdt
            WHERE Is_Active__c = TRUE
              AND Applies_To_Product_Allocation__c = TRUE
        ];
    }
}