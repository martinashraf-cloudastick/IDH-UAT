@IsTest
private class ProductTargetPlanningControllerTest {
    
    @TestSetup
    static void setup() {
        // Create Product2 with Family picklist populated to exercise getBusinessUnits()
        Product2 p = new Product2(Name = 'Test Product', Family = 'Family A', IsActive = true);
        insert p;
        
        Integer lastYear = Date.today().year() - 1;
        Integer currentYear = Date.today().year();
        
        // Create last year records with revenue for each sub-company
        Product_Target_Revenue__c lastYearRecord = new Product_Target_Revenue__c(
            Product__c = p.Id,
        Year__c = lastYear,
        Type__c = 'Year',
        AlBorg_Revenue__c = 100,
        AlBorgscan_Revenue__c = 150,
        AlMokhtabar_Revenue__c = 200,
        Walkin_Revenue__c = 50,
        Corporate_Revenue__c = 75,
        Current_Year_Revenue__c = null
            );
        insert lastYearRecord;
        
        // Create current year records with targets
        Product_Target_Revenue__c currentYearRecord = new Product_Target_Revenue__c(
            Product__c = p.Id,
        Year__c = currentYear,
        Type__c = 'Year',
        AlBorgTarget__c = 120,
        AlBorgscanTarget__c = 180,
        AlMokhtabarTarget__c = 240,
        WalkinTarget__c = 60,
        CorporateTarget__c = 90,
        Current_Year_Revenue__c = null
            );
        insert currentYearRecord;
        
        // Create monthly records for current year if needed, but for now, not necessary for these tests
    }
    
    @IsTest
    static void testGetBusinessUnits() {
        Test.startTest();
        List<String> units = ProductTargetPlanningController.getBusinessUnits();
        Test.stopTest();
        
        System.assertNotEquals(null, units, 'Picklist values should not be null');
        System.assert(units.size() > 0, 'There should be at least one family value returned');
    }
    
    @IsTest
    static void testGetFamilyTarget() {
        Test.startTest();
        Decimal target = ProductTargetPlanningController.getFamilyTarget('Family A', 'AlBorg');
        Test.stopTest();
        
        System.assertEquals(120, target, 'Family target should match');
    }
    
    @IsTest
    static void testGetFamilyLastYearRevenue() {
        Test.startTest();
        Decimal revenue = ProductTargetPlanningController.getFamilyLastYearRevenue('Family A', 'AlBorg');
        Test.stopTest();
        
        System.assertEquals(100, revenue, 'Last year revenue should match');
    }
    
    @IsTest
    static void testGetLastYearData() {
        Test.startTest();
        List<ProductTargetPlanningController.WrapperRow> rows = ProductTargetPlanningController.getLastYearData('Family A', 'AlBorg');
        Test.stopTest();
        
        System.assertNotEquals(null, rows, 'Rows should not be null');
        System.assertEquals(1, rows.size(), 'Should return one row');
        
        ProductTargetPlanningController.WrapperRow row = rows[0];
        System.assertEquals(100, row.revenue, 'Revenue should match');
        System.assertEquals(1.000, row.revenueShare, 'Revenue share should be 1 since only one product');
        System.assertEquals(120, row.targetValue, 'Target value should match family target');
    }
    
    @IsTest
    static void testGetLastYearData_Validation() {
        // subCompany blank should throw
        try {
            Test.startTest();
            ProductTargetPlanningController.getLastYearData('Family A', '');
            System.assert(false, 'Expected AuraHandledException for invalid sub-company');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Please choose a sub-company'), 'Unexpected message: ' + e.getMessage());
        } finally {
            Test.stopTest();
        }
        
        // subCompany 'None' should throw
        try {
            ProductTargetPlanningController.getLastYearData('Family A', 'None');
            System.assert(false, 'Expected AuraHandledException for None sub-company');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Please choose a sub-company'), 'Unexpected message: ' + e.getMessage());
        }
    }
    
    @IsTest
    static void testStartBatch_HappyPath() {
        // Prepare targets
        List<ProductTargetPlanningController.ProductTargetInput> targets = new List<ProductTargetPlanningController.ProductTargetInput>();
        Product_Target_Revenue__c rec = [SELECT Id FROM Product_Target_Revenue__c WHERE Year__c = :Date.today().year() LIMIT 1];
        ProductTargetPlanningController.ProductTargetInput input = new ProductTargetPlanningController.ProductTargetInput();
        input.recordId = rec.Id;
        input.targetValue = 100;
        targets.add(input);
        
        // Prepare distribution 12 values summing to 100
        List<Decimal> distribution = new List<Decimal>();
        for (Integer i = 0; i < 12; i++) {
            distribution.add(100.0 / 12);
        }
        // Fix rounding to ensure sum is 100
        Decimal total = 0;
        for (Decimal d : distribution) total += d;
        distribution[11] = distribution[11] + (100 - total);
        
        Test.startTest();
        String msg = ProductTargetPlanningController.startBatch('Family A', 'AlBorg', targets, distribution);
        Test.stopTest();
        
        System.assertEquals('Batch started', msg, 'Expected batch start message');
    }
    
    @IsTest
    static void testStartBatch_Validations() {
        // invalid subCompany
        try {
            Test.startTest();
            ProductTargetPlanningController.startBatch('Family A', 'None', new List<ProductTargetPlanningController.ProductTargetInput>(), new List<Decimal>{10,10,10,10,10,10,10,10,10,10,10,10});
            System.assert(false, 'Expected AuraHandledException for sub-company');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Please choose a sub-company'), 'Unexpected message: ' + e.getMessage());
        } finally {
            Test.stopTest();
        }
        
        // null targets
        try {
            ProductTargetPlanningController.startBatch('Family A', 'AlBorg', null, new List<Decimal>{10,10,10,10,10,10,10,10,10,10,10,10});
            System.assert(false, 'Expected AuraHandledException for targets');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Please enter at least one target'), 'Unexpected message: ' + e.getMessage());
        } finally {
            // Test.stopTest();
        }
        
        // empty targets
        try {
            ProductTargetPlanningController.startBatch('Family A', 'AlBorg', new List<ProductTargetPlanningController.ProductTargetInput>(), new List<Decimal>{10,10,10,10,10,10,10,10,10,10,10,10});
            System.assert(false, 'Expected AuraHandledException for empty targets');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Please enter at least one target'), 'Unexpected message: ' + e.getMessage());
        } finally {
            // Test.stopTest();
        }
        
        // distribution not 12
        try {
            List<ProductTargetPlanningController.ProductTargetInput> targets = new List<ProductTargetPlanningController.ProductTargetInput>();
            ProductTargetPlanningController.startBatch('Family A', 'AlBorg', targets, new List<Decimal>{10,10});
            System.assert(false, 'Expected AuraHandledException for distribution size');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Distribution list must contain 12 values'), 'Unexpected message: ' + e.getMessage());
        } finally {
            // Test.stopTest();
        }
        
        // distribution sum != 100
        try {
            List<ProductTargetPlanningController.ProductTargetInput> targets = new List<ProductTargetPlanningController.ProductTargetInput>();
            ProductTargetPlanningController.startBatch('Family A', 'AlBorg', targets, new List<Decimal>{5,5,5,5,5,5,5,5,5,5,5,5}); // 60
            System.assert(false, 'Expected AuraHandledException for distribution total');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Distribution percentages must total 100%'), 'Unexpected message: ' + e.getMessage());
        } finally {
            // Test.stopTest();
        }
    }
    
    @IsTest
    static void testWrapperRowConstructor() {
        Test.startTest();
        ProductTargetPlanningController.WrapperRow row = new ProductTargetPlanningController.WrapperRow(
            '001FV00000BDwHZYA1', 'Test Product', 2023, 1000, 0.5, 500
            );
        Test.stopTest();
        
        System.assertEquals('001FV00000BDwHZYA1', row.recordId, 'Record ID should match');
        System.assertEquals('Test Product', row.productName, 'Product name should match');
        System.assertEquals(2023, row.year, 'Year should match');
        System.assertEquals(1000, row.revenue, 'Revenue should match');
        System.assertEquals(0.5, row.revenueShare, 'Revenue share should match');
        System.assertEquals(500, row.targetValue, 'Target value should match');
    }
}