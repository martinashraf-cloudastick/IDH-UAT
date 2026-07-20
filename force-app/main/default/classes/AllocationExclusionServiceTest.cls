@isTest
private class AllocationExclusionServiceTest {

    @isTest
    static void getExcludedCodes_returnsOverriddenSet_ACCOUNT() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        Set<String> result = AllocationExclusionService.getExcludedCodes(
            AllocationExclusionService.Flow.ACCOUNT
        );

        System.assertEquals(new Set<String>{'3'}, result, 'override should populate ACCOUNT cache');
    }

    @isTest
    static void getExcludedCodes_perFlowCache_isolated() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.PRODUCT,
            new Set<String>{'3', '4'}
        );

        Set<String> acct = AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        Set<String> prod = AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.PRODUCT);

        System.assertEquals(new Set<String>{'3'}, acct);
        System.assertEquals(new Set<String>{'3','4'}, prod);
    }

    @isTest
    static void getExcludedCodes_cacheIsReused() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        Integer queriesBefore = Limits.getQueries();
        AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        Integer queriesAfter = Limits.getQueries();

        System.assertEquals(queriesBefore, queriesAfter, 'overridden cache must not issue SOQL on repeat calls');
    }

    @isTest
    static void isExcluded_returnsFalseForNullProduct() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        OpportunityLineItem oli = new OpportunityLineItem();
        System.assertEquals(false, AllocationExclusionService.isExcluded(oli, AllocationExclusionService.Flow.ACCOUNT));
    }

    @isTest
    static void isExcluded_returnsFalseForNullProductTypeCode() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        // Build an OLI with a Product2 whose Product_Type__c is null via JSON deserialization
        // (in-memory only — cannot DML a Product2 without ProductCode here)
        OpportunityLineItem oli = (OpportunityLineItem) JSON.deserialize(
            '{"attributes":{"type":"OpportunityLineItem"},' +
            '"Product2":{"attributes":{"type":"Product2"},"Product_Type__c":null}}',
            OpportunityLineItem.class
        );

        System.assertEquals(false, AllocationExclusionService.isExcluded(oli, AllocationExclusionService.Flow.ACCOUNT));
    }

    @isTest
    static void isExcluded_returnsTrueForMatchingCode() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        OpportunityLineItem oli = (OpportunityLineItem) JSON.deserialize(
            '{"attributes":{"type":"OpportunityLineItem"},' +
            '"Product2":{"attributes":{"type":"Product2"},"Product_Type__c":"3"}}',
            OpportunityLineItem.class
        );

        System.assertEquals(true, AllocationExclusionService.isExcluded(oli, AllocationExclusionService.Flow.ACCOUNT));
    }

    @isTest
    static void isExcluded_returnsFalseForNonMatchingCode() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        OpportunityLineItem oli = (OpportunityLineItem) JSON.deserialize(
            '{"attributes":{"type":"OpportunityLineItem"},' +
            '"Product2":{"attributes":{"type":"Product2"},"Product_Type__c":"1"}}',
            OpportunityLineItem.class
        );

        System.assertEquals(false, AllocationExclusionService.isExcluded(oli, AllocationExclusionService.Flow.ACCOUNT));
    }

    @isTest
    static void getExcludedCodes_executesLoadActiveRecordsForBothFlows() {
        // No overrideForTest — let getExcludedCodes fall through to the SOQL
        // path in loadActiveRecords so both Flow branches are exercised for
        // coverage. The CMT may or may not have records in the running org;
        // returning a non-null Set is the only behavioural guarantee.
        AllocationExclusionService.cache.clear();
        Set<String> acctCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        AllocationExclusionService.cache.clear();
        Set<String> prodCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.PRODUCT);

        System.assertNotEquals(null, acctCodes, 'ACCOUNT flow load must return a Set (possibly empty)');
        System.assertNotEquals(null, prodCodes, 'PRODUCT flow load must return a Set (possibly empty)');
    }
}