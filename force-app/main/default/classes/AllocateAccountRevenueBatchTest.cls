@isTest
private class AllocateAccountRevenueBatchTest {

    private static Id lmsRecordTypeId =
        Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
    private static Id branchRecordTypeId =
        Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();

    @TestSetup
    static void setup() {
        // AccountTrigger NPEs if Trigger_Enabler__c.getValues('Account') is null
        TestDataFactory.createCustomSettings(false);
    }

    /**
     * Builds: 1 Doctor account, 1 Branch account, 1 Company account, and an
     * unallocated LMS_Visit Opportunity with mixed-type line items.
     * Returns the Opportunity Id.
     */
    private static Id buildOpportunityWithLines(
        Decimal finalValue,
        Integer numType1,
        Decimal type1UnitPrice,
        Integer numType3,
        Decimal type3UnitPrice
    ) {
        Account doctor  = new Account(Name = 'Doc', Accounttype__c = 'Dr Lead');
        Account branch  = new Account(Name = 'Br',  RecordtypeId = branchRecordTypeId);
        Account company = new Account(Name = 'Co',  Accounttype__c = 'Corporate lead');
        insert new List<Account>{ doctor, branch, company };

        Opportunity opp = new Opportunity(
            RecordTypeId = lmsRecordTypeId,
            Name = 'Test Visit',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            visitDate__c = Date.today(),
            Visit_Id__c = 'VT001',
            finalValue__c = finalValue,
            Revenue_Allocated__c = 'Not Allocated',
            Accounts_Mapped__c = 'Yes',
            Revenue_Type__c = 'Walk-in',
            companyId__c = '10',
            AccountId = doctor.Id,
            Doctor__c = doctor.Id,
            Branch__c = branch.Id,
            Company__c = company.Id
        );
        insert opp;

        Id standardPBId = Test.getStandardPricebookId();
        update new Pricebook2(Id = standardPBId, IsActive = true);

        List<OpportunityLineItem> olis = new List<OpportunityLineItem>();
        if (numType1 > 0) {
            List<Product2> type1Products = TestDataFactory.createProductsWithType(numType1, '1');
            List<PricebookEntry> pbes1 = new List<PricebookEntry>();
            for (Product2 p : type1Products) {
                pbes1.add(new PricebookEntry(Pricebook2Id = standardPBId, Product2Id = p.Id, UnitPrice = type1UnitPrice, IsActive = true));
            }
            insert pbes1;
            for (Integer i = 0; i < numType1; i++) {
                olis.add(new OpportunityLineItem(
                    OpportunityId = opp.Id,
                    PricebookEntryId = pbes1[i].Id,
                    Quantity = 1,
                    UnitPrice = type1UnitPrice,
                    final_Value__c = type1UnitPrice,
                    Allocation_Status__c = 'Not Allocated'
                ));
            }
        }
        if (numType3 > 0) {
            List<Product2> type3Products = TestDataFactory.createProductsWithType(numType3, '3');
            List<PricebookEntry> pbes3 = new List<PricebookEntry>();
            for (Product2 p : type3Products) {
                pbes3.add(new PricebookEntry(Pricebook2Id = standardPBId, Product2Id = p.Id, UnitPrice = type3UnitPrice, IsActive = true));
            }
            insert pbes3;
            for (Integer i = 0; i < numType3; i++) {
                olis.add(new OpportunityLineItem(
                    OpportunityId = opp.Id,
                    PricebookEntryId = pbes3[i].Id,
                    Quantity = 1,
                    UnitPrice = type3UnitPrice,
                    final_Value__c = type3UnitPrice,
                    Allocation_Status__c = 'Not Allocated'
                ));
            }
        }
        insert olis;
        return opp.Id;
    }

    private static AccountTargetRevenue__c monthlyAtrFor(Id oppId, Id accountId) {
        Opportunity opp = [SELECT VisitDate__c FROM Opportunity WHERE Id = :oppId];
        return [
            SELECT Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c,
                   Walkin_Revenue__c, TotalWalkInVisits__c, TotalWalkInTests__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarNumberofvisits__c, AlMokhtabarNumberofTests__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c
            FROM AccountTargetRevenue__c
            WHERE Account__c = :accountId
              AND Type__c = 'Month'
              AND Year__c = :opp.VisitDate__c.year()
              AND Month__c = :opp.VisitDate__c.month()
            LIMIT 1
        ];
    }

    @isTest
    static void mixedLines_excludesType3FromRevenueAndTests_keepsVisit() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        // 2 Type-1 @ 100 + 1 Type-3 @ 300 = finalValue 500
        Id oppId = buildOpportunityWithLines(500, 2, 100, 1, 300);

        Test.startTest();
        Database.executeBatch(new AllocateAccountRevenueBatch(), 50);
        Test.stopTest();

        Opportunity doctorOpp = [SELECT Doctor__c FROM Opportunity WHERE Id = :oppId];
        AccountTargetRevenue__c atr = monthlyAtrFor(oppId, doctorOpp.Doctor__c);

        System.assertEquals(200, atr.Total_Revenue__c,            'revenue must be finalValue minus Type-3 sum');
        System.assertEquals(1,   atr.Number_of_Visits__c,         'visit count unchanged by exclusion');
        System.assertEquals(2,   atr.Number_of_Tests__c,          'tests = sum of Quantity for non-Type-3 OLIs');
        System.assertEquals(200, atr.Walkin_Revenue__c);
        System.assertEquals(200, atr.AlMokhtabar_Revenue__c);
        System.assertEquals(200, atr.AlMokhtabarWalkInRevenue__c);
    }

    @isTest
    static void allType3Lines_revenueZero_visitStillCounts_testsZero() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        // 0 Type-1 + 1 Type-3 @ 100, finalValue 100
        Id oppId = buildOpportunityWithLines(100, 0, 0, 1, 100);

        Test.startTest();
        Database.executeBatch(new AllocateAccountRevenueBatch(), 50);
        Test.stopTest();

        Opportunity doctorOpp = [SELECT Doctor__c FROM Opportunity WHERE Id = :oppId];
        AccountTargetRevenue__c atr = monthlyAtrFor(oppId, doctorOpp.Doctor__c);

        System.assertEquals(0, atr.Total_Revenue__c, 'all Type-3 means revenue increment = 0');
        System.assertEquals(1, atr.Number_of_Visits__c, 'visit still counts even with all-Type-3 OLIs');
        System.assertEquals(0, atr.Number_of_Tests__c, 'tests = 0 when every OLI is excluded');
    }

    @isTest
    static void noType3Lines_baselineBehaviorPreserved() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        // 3 Type-1 @ 100, finalValue 300, no Type-3
        Id oppId = buildOpportunityWithLines(300, 3, 100, 0, 0);

        Test.startTest();
        Database.executeBatch(new AllocateAccountRevenueBatch(), 50);
        Test.stopTest();

        Opportunity doctorOpp = [SELECT Doctor__c FROM Opportunity WHERE Id = :oppId];
        AccountTargetRevenue__c atr = monthlyAtrFor(oppId, doctorOpp.Doctor__c);

        System.assertEquals(300, atr.Total_Revenue__c);
        System.assertEquals(1,   atr.Number_of_Visits__c);
        System.assertEquals(3,   atr.Number_of_Tests__c, 'tests = SUM(Quantity) for non-Type-3 OLIs (3 lines × qty 1)');
    }

    @isTest
    static void emptyExclusionSet_behavesAsToday() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{}
        );

        // 2 Type-1 @ 100 + 1 Type-3 @ 100, finalValue 300
        Id oppId = buildOpportunityWithLines(300, 2, 100, 1, 100);

        Test.startTest();
        Database.executeBatch(new AllocateAccountRevenueBatch(), 50);
        Test.stopTest();

        Opportunity doctorOpp = [SELECT Doctor__c FROM Opportunity WHERE Id = :oppId];
        AccountTargetRevenue__c atr = monthlyAtrFor(oppId, doctorOpp.Doctor__c);

        System.assertEquals(300, atr.Total_Revenue__c, 'empty exclusion set = no subtraction');
        System.assertEquals(3,   atr.Number_of_Tests__c, 'tests includes the formerly-Type-3 line when no exclusions configured');
    }
}