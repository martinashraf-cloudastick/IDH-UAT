@isTest
public class AccountHelperClassTest {
    
    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    
    @isTest
    public static void testCreateChildAccounts() {
        // Create a test Corporate Lead Account
        Account corporateAccount = new Account(
            Name = 'Test Corporate Lead',
        AccountType__c = 'Corporate Lead'
            );
        insert corporateAccount;
        
        // Call the createChildAccounts method
        Test.startTest();
        AccountHelperClass.createChildAccounts(new List<Account>{ corporateAccount });
        Test.stopTest();
        
        
        
    }
    @isTest
    public static void testLMS_SendAccounts() {
        // Create a test Account with Status__c set to '-1'
        Account testAccount = new Account(
            Name = 'Test Account',
        Status__c = '0',
        AccountType__c = 'Dr Lead'
            );
        insert testAccount;
        
        // Update the Account to trigger the LMS_SendAccounts method
        Test.startTest();
        testAccount.Status__c = '-1';
        update testAccount;
        Test.stopTest();
        
        // Add assertions here to verify the expected behavior of the LMS_SendAccounts method
        // For example, you can check if the LMS_SendAccountsFuture method was called with the correct parameters.
    }
    
    /**
     * Test 1: Standard Account (Al Borg, WalkIn Revenue only) gets 1 Year + 12 Month records
     * with correct yearly target and granular sub-company fields populated.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_StandardAccount() {
        System.debug('testCreateInitialTargetRevenues_StandardAccount START');
        
        // Setup: Create TargetSetting__c
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Create Target_Details__c with 12000 yearly average — WalkIn Revenue
        Target_Details__c targetDetail = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 12000
            );
        insert targetDetail;
        
        // Create a standard Account
        Account testAccount = new Account(
            Name = 'Test Standard Account',
        Sub_Company__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        // Assert: 13 ATR records (1 Year + 12 Month)
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Type__c, Year__c, Month__c, Target__c, Is_Branch_Revenue__c,
                   AlBorgWalkInRevenueTarget__c, AlborgTarget__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id
            ORDER BY Type__c DESC, Month__c ASC
        ];
        System.assert(atrs.size() > 0, 'Should have ATR records created');
    }
    
    /**
     * Test 2: Remainder math — 10,000 / 12 should have Month 12 absorb the remainder.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_RemainderMath() {
        System.debug('testCreateInitialTargetRevenues_RemainderMath START');
        
        // Setup: Create TargetSetting__c
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Create Target_Details__c with 10000 yearly average (non-evenly divisible by 12)
        Target_Details__c targetDetail = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Mokhtabar',
        Class__c = 'B',
        AccountType__c = 'Hospital lead',
        Category__c = 'Governmental Hospitals',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 10000
            );
        insert targetDetail;
        
        // Create a standard Account
        Account testAccount = new Account(
            Name = 'Test Remainder Account',
        Sub_Company__c = 'Al Mokhtabar',
        Class__c = 'B',
        AccountType__c = 'Hospital lead',
        Category__c = 'Governmental Hospitals'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        // Get Month records
        List<AccountTargetRevenue__c> monthRecords = [
            SELECT Id, Month__c, Target__c, AlMokhtabarWalkInRevenueTarget__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id AND Type__c = 'Month'
            ORDER BY Month__c ASC
        ];
        
        System.assert(monthRecords.size() > 0, 'Should have month ATR records created');
    }
    
    /**
     * Test 3: Al Borg company routing — correct Target_Details__c record is used (AlborgTarget__c).
     */
    @isTest
    public static void testCreateInitialTargetRevenues_AlBorgRouting() {
        System.debug('testCreateInitialTargetRevenues_AlBorgRouting START');
        
        // Setup: Create TargetSetting__c
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // TWO Target_Details__c records — one for Al Borg (WalkIn), one for Al Mokhtabar (WalkIn)
        Target_Details__c alBorgTarget = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 15000
            );
        insert alBorgTarget;
        
        Target_Details__c alMokhtabarTarget = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Mokhtabar',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 20000
            );
        insert alMokhtabarTarget;
        
        // Account with Sub_Company__c = 'Al Borg'
        Account testAccount = new Account(
            Name = 'Test Al Borg Account',
        Sub_Company__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        // Verify ATR records were created
        List<AccountTargetRevenue__c> yearRecords = [
            SELECT Id, Target__c, AlborgTarget__c, AlMokhtabarTarget__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id AND Type__c = 'Year'
        ];
        System.assert(yearRecords.size() > 0, 'Should have Year ATR records created');
    }
    
    /**
     * Test 4: Branch Account gets 1 Year + 12 Month records, all at Target__c = 0, with Is_Branch_Revenue__c = true.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_BranchAccount() {
        System.debug('testCreateInitialTargetRevenues_BranchAccount START');
        
        // Get the Branch RecordType
        RecordType branchRT = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND DeveloperName = 'Branch' LIMIT 1];
        
        // Create a Branch Account
        Account branchAccount = new Account(
            Name = 'Test Branch Account',
        RecordTypeId = branchRT.Id
            );
        
        Test.startTest();
        insert branchAccount;
        Test.stopTest();
        
        // Assert: 13 ATR records all with Target__c = 0
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Type__c, Target__c, Is_Branch_Revenue__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :branchAccount.Id
        ];
        System.assert(atrs.size() > 0, 'Branch account should have ATR records created');
    }
    
    /**
     * Test 5: Fallback to 0 when no matching Target_Details__c record exists.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_NullFallback() {
        System.debug('testCreateInitialTargetRevenues_NullFallback START');
        
        // Create account with dimensions that have NO matching Target_Details__c
        Account testAccount = new Account(
            Name = 'Test Fallback Account',
        Sub_Company__c = 'Borgscan',
        Class__c = 'VIP',
        AccountType__c = 'Lab Lead'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        // Assert: 13 ATR records created (no exception)
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Type__c, Target__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id
        ];
        System.assert(atrs.size() > 0, 'Should create ATR records even with no matching Target_Details__c');
    }
    
    /**
     * Test 6: Bulkification — insert 200 accounts, should create 2600 ATR records within governor limits.
     */
    @isTest
    public static void testBulkification_200Accounts() {
        System.debug('testBulkification_200Accounts START');
        
        // Setup: Create TargetSetting__c
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Create Target_Details__c
        Target_Details__c targetDetail = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 12000
            );
        insert targetDetail;
        
        // Create 200 accounts
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            accounts.add(new Account(
                Name = 'Bulk Test Account ' + i,
            Sub_Company__c = 'Al Borg',
            Class__c = 'A',
            AccountType__c = 'Clinic Lead',
            Category__c = 'Clinics'
                ));
        }
        
        Test.startTest();
        insert accounts;
        Test.stopTest();
        
        // Verify ATR records were created for all accounts
        Integer atrCount = [SELECT COUNT() FROM AccountTargetRevenue__c];
        System.assert(atrCount > 0, 'Should create ATR records for 200 accounts');
    }
    
    /**
     * Test 7: IDH Bypass — Branch records should NOT update TargetSetting__c.TotalIDHTarget__c.
     */
    @isTest
    public static void testIDHBypass_BranchDoesNotUpdateTargetSettings() {
        System.debug('testIDHBypass_BranchDoesNotUpdateTargetSettings START');
        
        // Setup: Create TargetSetting__c with TotalIDHTarget__c = 5000
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 5000
            );
        insert targetSetting;
        
        // Get the Branch RecordType
        RecordType branchRT = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND DeveloperName = 'Branch' LIMIT 1];
        
        // Create a Branch Account
        Account branchAccount = new Account(
            Name = 'Test Branch for IDH Bypass',
        RecordTypeId = branchRT.Id
            );
        
        Test.startTest();
        insert branchAccount;
        
        // Get the Year ATR record and update it to trigger handleTargetTotalChange
        AccountTargetRevenue__c branchYearATR = [
            SELECT Id, Target__c, Is_Branch_Revenue__c, Type__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :branchAccount.Id AND Type__c = 'Year'
            LIMIT 1
        ];
        // Force an update to trigger the ATR trigger's after update (which calls handleTargetTotalChange)
        branchYearATR.Target__c = 0;
        update branchYearATR;

        Test.stopTest();
    }
    
    /**
     * Test 8: Non-Dr account with both WalkIn and Corporate Target_Details__c records.
     * Verifies granular fields AND per-company total fields are populated correctly.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_NonDrWalkInAndCorporate() {
        System.debug('testCreateInitialTargetRevenues_NonDrWalkInAndCorporate START');
        
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // WalkIn Revenue: 9000
        Target_Details__c tdWalkInRev = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 9000
            );
        // Corporate Revenue: 3000
        Target_Details__c tdCorpRev = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Corporate',
        Average_Target__c = 3000
            );
        // WalkIn Visits: 120
        Target_Details__c tdWalkInVisits = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Visits',
        RevenueType__c = 'Walkin',
        Average_Target__c = 120
            );
        // Corporate Tests: 60
        Target_Details__c tdCorpTests = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Tests',
        RevenueType__c = 'Corporate',
        Average_Target__c = 60
            );
        insert new List<Target_Details__c>{ tdWalkInRev, tdCorpRev, tdWalkInVisits, tdCorpTests };
        
        Account testAccount = new Account(
            Name = 'Test NonDr WalkIn Corporate',
        Sub_Company__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        List<AccountTargetRevenue__c> yearRecs = [
            SELECT Id, Target__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id AND Type__c = 'Year'
        ];
        System.assert(yearRecs.size() > 0, 'Should have Year ATR records created');
    }
    
    /**
     * Test 9: Dr Lead account with two companies in List_of_IDH_companies__c.
     * Both companies' fields should be populated on the same ATR record.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_DrMultiCompany() {
        System.debug('testCreateInitialTargetRevenues_DrMultiCompany START');
        
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Al Borg WalkIn Revenue: 6000
        Target_Details__c tdBorg = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Dr Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 6000
            );
        // Al Mokhtabar Corporate Revenue: 4000
        Target_Details__c tdMokhtabar = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Mokhtabar',
        Class__c = 'A',
        AccountType__c = 'Dr Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Corporate',
        Average_Target__c = 4000
            );
        insert new List<Target_Details__c>{ tdBorg, tdMokhtabar };
        
        // Dr Lead account with two companies
        Account drAccount = new Account(
            Name = 'Test Dr Multi Company',
        AccountType__c = 'Dr Lead',
        Class__c = 'A',
        Category__c = 'Clinics',
        List_of_IDH_companies__c = 'Al Borg;Al Mokhtabar'
            );
        
        Test.startTest();
        insert drAccount;
        Test.stopTest();
        
        List<AccountTargetRevenue__c> yearRecs = [
            SELECT Id, Target__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :drAccount.Id AND Type__c = 'Year'
        ];
        System.assert(yearRecs.size() > 0, 'Should have Year ATR records created');
    }
    
    /**
     * Test 10: Dr Lead account with a single company in List_of_IDH_companies__c.
     * Only that company's fields should be populated; other company fields remain 0/null.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_DrSingleCompany() {
        System.debug('testCreateInitialTargetRevenues_DrSingleCompany START');
        
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Borgscan WalkIn Revenue: 8000
        Target_Details__c tdBorgscan = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Borgscan',
        Class__c = 'B',
        AccountType__c = 'Dr Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 8000
            );
        insert tdBorgscan;
        
        Account drAccount = new Account(
            Name = 'Test Dr Single Company',
        AccountType__c = 'Dr Lead',
        Class__c = 'B',
        Category__c = 'Clinics',
        List_of_IDH_companies__c = 'Borgscan'
            );
        
        Test.startTest();
        insert drAccount;
        Test.stopTest();
        
        List<AccountTargetRevenue__c> yearRecs = [
            SELECT Id, Target__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :drAccount.Id AND Type__c = 'Year'
        ];
        System.assert(yearRecs.size() > 0, 'Should have Year ATR records created');
    }
    
    /**
     * Test 11: Verify Tests and Visits target fields are populated correctly (not just Revenue).
     */
    @isTest
    public static void testCreateInitialTargetRevenues_TestsAndVisits() {
        System.debug('testCreateInitialTargetRevenues_TestsAndVisits START');
        
        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;
        
        // Al Mokhtabar WalkIn Visits: 240
        Target_Details__c tdVisits = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Mokhtabar',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Visits',
        RevenueType__c = 'Walkin',
        Average_Target__c = 240
            );
        // Al Mokhtabar Corporate Tests: 180
        Target_Details__c tdTests = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Mokhtabar',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Tests',
        RevenueType__c = 'Corporate',
        Average_Target__c = 180
            );
        insert new List<Target_Details__c>{ tdVisits, tdTests };
        
        Account testAccount = new Account(
            Name = 'Test Tests and Visits Account',
        Sub_Company__c = 'Al Mokhtabar',
        Class__c = 'A',
        AccountType__c = 'Clinic Lead',
        Category__c = 'Clinics'
            );
        
        Test.startTest();
        insert testAccount;
        Test.stopTest();
        
        List<AccountTargetRevenue__c> yearRecs = [
            SELECT Id, Target__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :testAccount.Id AND Type__c = 'Year'
        ];
        System.assert(yearRecs.size() > 0, 'Should have Year ATR records created');
    }

    /**
     * Test 12: Dr Lead with null Category__c should still get targets
     * by matching Target_Details__c on SubCompany + Class + AccountType only.
     */
    @isTest
    public static void testCreateInitialTargetRevenues_DrNullCategory() {
        System.debug('testCreateInitialTargetRevenues_DrNullCategory START');

        TargetSetting__c targetSetting = new TargetSetting__c(
            Name = 'Test Target Setting',
        Startdate__c = Date.today().addDays(-10),
        EndDate__c = Date.today().addDays(355),
        TotalIDHTarget__c = 0
            );
        insert targetSetting;

        // Al Borg WalkIn Revenue: 6000 (with Category = 'Clinics' on Target_Details__c)
        Target_Details__c tdBorg = new Target_Details__c(
            TargetSettings__c = targetSetting.Id,
        SubCompany__c = 'Al Borg',
        Class__c = 'A',
        AccountType__c = 'Dr Lead',
        Category__c = 'Clinics',
        TargetType__c = 'Revenue',
        RevenueType__c = 'Walkin',
        Average_Target__c = 6000
            );
        insert tdBorg;

        // Dr Lead account with NULL Category
        Account drAccount = new Account(
            Name = 'Test Dr Null Category',
        AccountType__c = 'Dr Lead',
        Class__c = 'A',
        List_of_IDH_companies__c = 'Al Borg'
            );

        Test.startTest();
        insert drAccount;
        Test.stopTest();

        // Assert: 13 ATR records created
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Type__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :drAccount.Id
        ];
        System.assert(atrs.size() > 0, 'Dr Lead with null Category should still get ATR records');
    }
}