@isTest
private class BatchUpdateProductTargetRevenueTest {

    @TestSetup
    static void setup() {
        // AccountTrigger NPEs if Trigger_Enabler__c.getValues('Account') is null
        TestDataFactory.createCustomSettings(false);
    }

    private static Id lmsRT() {
        return Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
    }
    private static Id branchRT() {
        return Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
    }

    private static Map<String, Decimal> buildAndRun(String type1Code, String type3Code, Decimal type3UnitPrice) {
        Account doctor  = new Account(Name = 'D',  Accounttype__c = 'Dr Lead');
        Account branch  = new Account(Name = 'B',  RecordtypeId = branchRT());
        Account company = new Account(Name = 'C',  Accounttype__c = 'Corporate lead');
        insert new List<Account>{ doctor, branch, company };

        Opportunity opp = new Opportunity(
            RecordTypeId = lmsRT(),
            Name = 'V',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            visitDate__c = Date.today(),
            Visit_Id__c = 'VP001',
            finalValue__c = 400,
            Revenue_Allocated__c = 'Allocated',
            Revenue_Type__c = 'Walk-in',
            companyId__c = '10',
            AccountId = doctor.Id,
            Doctor__c = doctor.Id,
            Branch__c = branch.Id,
            Company__c = company.Id
        );
        insert opp;

        Id stdPb = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPb, IsActive = true);

        List<Product2> t1 = TestDataFactory.createProductsWithType(1, type1Code);
        List<Product2> t3 = TestDataFactory.createProductsWithType(1, type3Code);

        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t1[0].Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t3[0].Id, UnitPrice = type3UnitPrice, IsActive = true)
        };
        List<PricebookEntry> pbes = [SELECT Id, Product2Id, UnitPrice FROM PricebookEntry WHERE Product2Id IN (:t1[0].Id, :t3[0].Id)];
        Id pbT1 = (pbes[0].Product2Id == t1[0].Id) ? pbes[0].Id : pbes[1].Id;
        Id pbT3 = (pbes[0].Product2Id == t3[0].Id) ? pbes[0].Id : pbes[1].Id;

        insert new List<OpportunityLineItem>{
            new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbT1, Quantity = 1, UnitPrice = 100, final_Value__c = 100, Allocation_Status__c = 'Not Allocated'),
            new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbT3, Quantity = 1, UnitPrice = type3UnitPrice, final_Value__c = type3UnitPrice, Allocation_Status__c = 'Not Allocated')
        };

        Test.startTest();
        Database.executeBatch(new BatchUpdateProductTargetRevenue(), 50);
        Test.stopTest();

        Map<String, Decimal> revenueByType = new Map<String, Decimal>();
        for (Product_Target_Revenue__c ptr : [
            SELECT Product__r.Product_Type__c, Revenue__c, Type__c
            FROM Product_Target_Revenue__c
            WHERE Type__c = 'Month'
              AND Product__c IN (:t1[0].Id, :t3[0].Id)
              AND Year__c = :Date.today().year()
              AND Month__c = :Date.today().month()
        ]) {
            revenueByType.put(ptr.Product__r.Product_Type__c, ptr.Revenue__c);
        }
        return revenueByType;
    }

    @isTest
    static void type3LineItem_doesNotRollIntoPTR() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.PRODUCT,
            new Set<String>{'3'}
        );

        Map<String, Decimal> rev = buildAndRun('1', '3', 300);

        System.assertEquals(100, rev.get('1'), 'Type-1 product PTR should receive its 100 EGP');
        System.assert(rev.get('3') == null || rev.get('3') == 0,
            'Type-3 product PTR must not be created or must remain 0 — actual: ' + rev.get('3'));
    }

    @isTest
    static void type3LineItem_isMarkedExcludedSoItIsNotRepicked() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.PRODUCT,
            new Set<String>{'3'}
        );

        buildAndRun('1', '3', 300);

        Integer excludedCount = [
            SELECT COUNT() FROM OpportunityLineItem
            WHERE Allocation_Status__c = 'Excluded'
              AND Product2.Product_Type__c = '3'
        ];
        System.assertEquals(1, excludedCount,
            'every Type-3 line item must end with Allocation_Status__c = Excluded so the next batch run does not re-pick it');
    }

    @isTest
    static void emptyExclusionSet_allLineItemsAllocateNormally() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.PRODUCT,
            new Set<String>{}
        );

        Map<String, Decimal> rev = buildAndRun('1', '3', 300);

        System.assertEquals(100, rev.get('1'));
        System.assertEquals(300, rev.get('3'), 'with empty exclusion set, Type-3 PTR receives its 300 EGP');
    }
}