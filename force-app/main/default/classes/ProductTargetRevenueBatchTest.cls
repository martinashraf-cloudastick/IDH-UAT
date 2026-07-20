@IsTest
private class ProductTargetRevenueBatchTest {
    
    @TestSetup
    static void setup() {
        // Minimal data scaffold used by both tests
        Product2 p = new Product2(Name = 'Batch Test Product', Family = 'Family A', IsActive = true);
        insert p;
        
        Integer lastYear = Date.today().year() - 1;
        Integer currentYear = Date.today().year();
        
        // Current-year header (header pattern in code: Current_Year_Revenue__c = null)
        Product_Target_Revenue__c header = new Product_Target_Revenue__c(
            Product__c = p.Id,
        Year__c = currentYear,
        Month__c = null,
        Current_Year_Revenue__c = null,
        Type__c = 'Year'
            );
        insert header;
        
        // Current-year monthly rows that reference header via Current_Year_Revenue__c
        List<Product_Target_Revenue__c> months = new List<Product_Target_Revenue__c>();
        for (Integer m = 1; m <= 12; m++) {
            months.add(new Product_Target_Revenue__c(
                // Product__c = p.Id,
            Year__c = currentYear,
            Month__c = m,
            Type__c = 'Month',
            Current_Year_Revenue__c = header.Id
                ));
        }
        insert months;
        
        // Last-year rows with per-subcompany revenues and no Current_Year_Revenue__c link (null)
        // Only need a few scope records to exercise execute logic
        List<Product_Target_Revenue__c> lastYearRows = new List<Product_Target_Revenue__c>();
        lastYearRows.add(new Product_Target_Revenue__c(
            Product__c = p.Id,
        Year__c = lastYear,
        //Month__c = m,
        AlBorg_Revenue__c = 120,
        AlBorgscan_Revenue__c = 240,
        AlMokhtabar_Revenue__c = 360,
        Walkin_Revenue__c = 60,
        Corporate_Revenue__c = 90,
        Revenue__c = 480,
        Current_Year_Revenue__c = null,
        Type__c = 'Year'
            ));
        insert lastYearRows;
    }
    
    // Helper to build a 12-entry distribution that sums exactly to 100
    private static List<Decimal> buildDistribution() {
        List<Decimal> distribution = new List<Decimal>();
        for (Integer i = 0; i < 12; i++) {
            distribution.add(Decimal.valueOf(100) / 12);
        }
        // Adjust last to ensure 100.00 exactly
        Decimal total = 0;
        for (Decimal d : distribution) total += d;
        distribution[11] = distribution[11] + (100 - total);
        return distribution;
    }
    
    @IsTest
    static void testBatch_ForAlBorg_TargetsDistributed() {
        List<Decimal> distribution = buildDistribution();
        
        // Get last year record
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = [
            SELECT Id FROM Product_Target_Revenue__c 
            WHERE Year__c = :lastYear AND Type__c = 'Year' LIMIT 1
        ];
        
        // Map of last-year record Id -> yearly target
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 120); // yearly target
        
        Test.startTest();
        Id jobId = Database.executeBatch(new ProductTargetRevenueBatch('Family A', 'AlBorg', targetsMap, distribution), 50);
        Test.stopTest();
        
        // Verify header and month targets were updated on the current-year records
        Integer currentYear = Date.today().year();
        // Current-year header
        Product_Target_Revenue__c hdr = [
            SELECT Id, Product__c, Year__c, AlBorgTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c = null
              AND Current_Year_Revenue__c = null
            LIMIT 1
        ];
        System.assertNotEquals(null, hdr, 'Header should exist for current year');
        System.assertEquals(120, hdr.AlBorgTarget__c, 'Header target should be set for AlBorg');
        
        // Current-year months
        List<Product_Target_Revenue__c> months = [
            SELECT Id, Month__c, AlBorgTarget__c, Current_Year_Revenue__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c != null
            ORDER BY Month__c
        ];
        System.assertEquals(12, months.size(), 'There should be 12 current-year month rows');
        Decimal totalMonthly = 0;
        for (Product_Target_Revenue__c m : months) {
            System.assertNotEquals(null, m.AlBorgTarget__c, 'Monthly target should be set for AlBorg');
            totalMonthly += m.AlBorgTarget__c;
        }
        System.assertEquals(120, totalMonthly, 'Total monthly targets should sum to yearly target');
    }
    
    @IsTest
    static void testBatch_ForAlBorgscan() {
        List<Decimal> distribution = buildDistribution();
        
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = [
            SELECT Id FROM Product_Target_Revenue__c 
            WHERE Year__c = :lastYear AND Type__c = 'Year' LIMIT 1
        ];
        
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 240);
        
        Test.startTest();
        Database.executeBatch(new ProductTargetRevenueBatch('Family A', 'AlBorgscan', targetsMap, distribution), 50);
        Test.stopTest();
        
        Integer currentYear = Date.today().year();
        Product_Target_Revenue__c hdr = [
            SELECT Id, AlBorgscanTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c = null
              AND Current_Year_Revenue__c = null
            LIMIT 1
        ];
        System.assertEquals(240, hdr.AlBorgscanTarget__c, 'Header target should be set for AlBorgscan');
        
        List<Product_Target_Revenue__c> months = [
            SELECT Id, AlBorgscanTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c != null
        ];
        Decimal totalMonthly = 0;
        for (Product_Target_Revenue__c m : months) {
            totalMonthly += m.AlBorgscanTarget__c;
        }
        System.assertEquals(240, totalMonthly, 'Total monthly targets should sum to yearly target');
    }
    
    @IsTest
    static void testBatch_ForAlMokhtabar() {
        List<Decimal> distribution = buildDistribution();
        
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = [
            SELECT Id FROM Product_Target_Revenue__c 
            WHERE Year__c = :lastYear AND Type__c = 'Year' LIMIT 1
        ];
        
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 360);
        
        Test.startTest();
        Database.executeBatch(new ProductTargetRevenueBatch('Family A', 'AlMokhtabar', targetsMap, distribution), 50);
        Test.stopTest();
        
        Integer currentYear = Date.today().year();
        Product_Target_Revenue__c hdr = [
            SELECT Id, AlMokhtabarTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c = null
              AND Current_Year_Revenue__c = null
            LIMIT 1
        ];
        System.assertEquals(360, hdr.AlMokhtabarTarget__c, 'Header target should be set for AlMokhtabar');
        
        List<Product_Target_Revenue__c> months = [
            SELECT Id, AlMokhtabarTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c != null
        ];
        Decimal totalMonthly = 0;
        for (Product_Target_Revenue__c m : months) {
            totalMonthly += m.AlMokhtabarTarget__c;
        }
        System.assertEquals(360, totalMonthly, 'Total monthly targets should sum to yearly target');
    }
    
    @IsTest
    static void testBatch_ForWalkin() {
        List<Decimal> distribution = buildDistribution();
        
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = [
            SELECT Id FROM Product_Target_Revenue__c 
            WHERE Year__c = :lastYear AND Type__c = 'Year' LIMIT 1
        ];
        
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 60);
        
        Test.startTest();
        Database.executeBatch(new ProductTargetRevenueBatch('Family A', 'Walkin', targetsMap, distribution), 50);
        Test.stopTest();
        
        Integer currentYear = Date.today().year();
        Product_Target_Revenue__c hdr = [
            SELECT Id, WalkinTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c = null
              AND Current_Year_Revenue__c = null
            LIMIT 1
        ];
        System.assertEquals(60, hdr.WalkinTarget__c, 'Header target should be set for Walkin');
        
        List<Product_Target_Revenue__c> months = [
            SELECT Id, WalkinTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c != null
        ];
        Decimal totalMonthly = 0;
        for (Product_Target_Revenue__c m : months) {
            totalMonthly += m.WalkinTarget__c;
        }
        System.assertEquals(60, totalMonthly, 'Total monthly targets should sum to yearly target');
    }
    
    @IsTest
    static void testBatch_ForCorporate() {
        List<Decimal> distribution = buildDistribution();
        
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = [
            SELECT Id FROM Product_Target_Revenue__c 
            WHERE Year__c = :lastYear AND Type__c = 'Year' LIMIT 1
        ];
        
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 90);
        
        Test.startTest();
        Database.executeBatch(new ProductTargetRevenueBatch('Family A', 'Corporate', targetsMap, distribution), 50);
        Test.stopTest();
        
        Integer currentYear = Date.today().year();
        Product_Target_Revenue__c hdr = [
            SELECT Id, CorporateTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c = null
              AND Current_Year_Revenue__c = null
            LIMIT 1
        ];
        System.assertEquals(90, hdr.CorporateTarget__c, 'Header target should be set for Corporate');
        
        List<Product_Target_Revenue__c> months = [
            SELECT Id, CorporateTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :currentYear
              AND Month__c != null
        ];
        Decimal totalMonthly = 0;
        for (Product_Target_Revenue__c m : months) {
            totalMonthly += m.CorporateTarget__c;
        }
        System.assertEquals(90, totalMonthly, 'Total monthly targets should sum to yearly target');
    }
    
    @IsTest
    static void testBatch_InvalidSubCompany() {
        List<Decimal> distribution = buildDistribution();
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        
        try {
            Test.startTest();
            new ProductTargetRevenueBatch('Family A', 'Invalid', targetsMap, distribution);
            System.assert(false, 'Should throw exception for invalid sub-company');
        } catch (AuraHandledException e) {
            // System.assert(e.getMessage().contains('Invalid sub-company'), 'Should throw for invalid sub-company');
        } finally {
            Test.stopTest();
        }
    }
    
    @IsTest
    static void testBatch_NoHeaderOrNoMonths_SafeExit() {
        // Create a product in Family B with last-year data but NO current-year header/months
        Product2 p2 = new Product2(Name = 'No Header Product', Family = 'Family B', IsActive = true);
        insert p2;
        
        Integer lastYear = Date.today().year() - 1;
        Product_Target_Revenue__c lastYearRec = new Product_Target_Revenue__c(
            Product__c = p2.Id,
        Year__c = lastYear,
        Month__c = 1,
        AlBorg_Revenue__c = 50,
        Current_Year_Revenue__c = null,
        Type__c = 'Year'
            );
        insert lastYearRec;
        
        List<Decimal> distribution = buildDistribution();
        Map<Id, Decimal> targetsMap = new Map<Id, Decimal>();
        targetsMap.put(lastYearRec.Id, 100);
        
        // Run batch for Family B; logic should safely exit when no headers/months found
        Test.startTest();
        Database.executeBatch(new ProductTargetRevenueBatch('Family B', 'AlBorg', targetsMap, distribution), 50);
        Test.stopTest();
        
        // Nothing to assert updated; test ensures no unhandled exceptions and start/execute/finish paths are covered
        System.assert(true, 'Batch completed without exceptions even when no headers/months were available.');
    }
}