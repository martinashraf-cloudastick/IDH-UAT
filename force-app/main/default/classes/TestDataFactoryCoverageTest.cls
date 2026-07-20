@isTest
private class TestDataFactoryCoverageTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(false);
    }

    @isTest
    static void coversAccountsAndPricebookEntries() {
        // createPricebookEntries internally calls createProducts, so this covers both.
        TestDataFactory.createAccounts(2);
        TestDataFactory.createPricebookEntries(2);
    }

    @isTest
    static void coversProductsWithType() {
        TestDataFactory.createProductsWithType(2, '2');
    }

    @isTest
    static void coversVisitOpportunityWithServices() {
        TestDataFactory.createVisitOpportunityWithServices();
    }
}