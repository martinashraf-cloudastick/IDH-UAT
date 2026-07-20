public class TestDataFactory {
    
    
    public static void createCustomSettings(Boolean enabled) {
        List<String> objectNames = new List<String>{'Account' , 'AccountTargetRevenue__c' , 'Opportunity', 'Visit__c','AssignedUserTargetRevenue__c','Assigned_User__c','Task'};
        
        List<Trigger_Enabler__c> teList = new List<Trigger_Enabler__c>();
        for(String name : objectNames) {
            Trigger_Enabler__c te = new Trigger_Enabler__c(Name = name,
            Is_After_Insert__c = enabled, Is_After_Update__c = enabled,
            Is_After_Delete__c = enabled, Is_After_Undelete__c = enabled,
            Is_Before_Insert__c = enabled, Is_Before_Update__c = enabled,
            Is_Before_Delete__c = enabled);
            teList.add(te);
        }
        insert teList;
    }
    
    public static List<Account> createAccounts(Integer count){
        List<Account> accounts = new List<Account>();
        for(Integer i = 0; i < count; i++){
            accounts.add(new Account(Name = 'Test Account ' + i));
        }
        insert accounts;
        return accounts;
    }
    public static List<Product2> createProducts(Integer count) {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < count; i++) {
            String serviceId = String.valueOf(i);
            Decimal serviceTypeId = 1;
            products.add(new Product2(
                Name = 'Test Product ' + i,
            ProductCode = serviceId,
            Product_Type__c = String.valueOf(serviceTypeId),
            External_Id__c = serviceId + '_' + serviceTypeId,
            IsActive = true,
            Transaction_Status__c = 'Create'
                ));
        }
        insert products;
        return products;
    }
    public static List<Product2> createProductsWithType(Integer count, String productTypeCode) {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < count; i++) {
            String serviceId = String.valueOf(i);
            products.add(new Product2(
                Name = 'Test Product ' + productTypeCode + '_' + i,
                ProductCode = serviceId,
                Product_Type__c = productTypeCode,
                External_Id__c = serviceId + '_' + productTypeCode,
                IsActive = true,
                Transaction_Status__c = 'Create'
            ));
        }
        insert products;
        return products;
    }
    public static List<PricebookEntry> createPricebookEntries(Integer count) {
        // Step 1: Create Products
        List<Product2> products = createProducts(count);
        
        // Step 2: Activate Standard Pricebook
        Id standardPBId = Test.getStandardPricebookId();
        update new Pricebook2(Id = standardPBId, IsActive = true);
        
        // Step 3: Create PricebookEntries
        List<PricebookEntry> pricebookEntries = new List<PricebookEntry>();
        for (Product2 product : products) {
            pricebookEntries.add(new PricebookEntry(
                Pricebook2Id = standardPBId,
            Product2Id = product.Id,
            UnitPrice = 100,
            IsActive = true
                ));
        }
        insert pricebookEntries;
        return pricebookEntries;
    }
    public static void createVisitOpportunityWithServices() {
        Id lmsVisitRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
        Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();

        List<Account> accounts =  createAccounts(3);
        accounts[0].Accounttype__c = 'Dr Lead';
        accounts[1].Accounttype__c = 'Corporate lead';
        accounts[2].RecordtypeId = branchRecordTypeId;

        update accounts;
        // Step 1: Create a test opportunity
        Opportunity opp = new Opportunity(
        RecordTypeId = lmsVisitRecordTypeId,
        Name = 'Test Visit Opportunity',
        StageName = 'Closed Won',
        CloseDate = Date.today().addDays(7),
        visitDate__c = Date.today(),
        Visit_Id__c = 'V001',
        finalValue__c = 45,
        Revenue_Allocated__c = 'Not Allocated',
        Assigned_User_Revenue_Allocation__c = 'Not Allocated',
        AccountId = accounts[0].Id,
        Doctor__c = accounts[0].Id,
        Branch__c = accounts[2].Id,
        Company__c = accounts[1].Id
            );
        insert opp;
        
        // Step 2: Create 2 products and pricebook entries (1 main, 1 profile)
        List<PricebookEntry> entries = createPricebookEntries(2);
        
        // Step 3: Insert main service line item
        OpportunityLineItem mainService = new OpportunityLineItem(
            OpportunityId = opp.Id,
        
        Quantity = 1,
        UnitPrice = 100,
        PricebookEntryId = entries[0].Id,
        Service_Id__c = '1',
        Is_ProfileService__c = false,
        External_Id__c = 'V001_1_1',
        Allocation_Status__c = 'Not Allocated',
        final_Value__c = 100
            );
        insert mainService;
        
        // Step 4: Insert profile service line item linked to the main one
        OpportunityLineItem profileService = new OpportunityLineItem(
            OpportunityId = opp.Id,
        Quantity = 1,
        UnitPrice = 50,
        PricebookEntryId = entries[1].Id,
        Service_Id__c = '1',
        Is_ProfileService__c = true,
        ProfileService_Product__c = mainService.Id,
        External_Id__c = 'V001_1_2'
            );
        insert profileService;
    }

    private static Integer visitSeq = 0;

    /** Dr Lead account with a given External_Id__c (satisfies Doctor__c side of Enforce_Lms_Visit_Fields). */
    public static Account createDoctorAccount(String externalId) {
        Account a = new Account(Name = 'Doc ' + externalId, External_Id__c = externalId, AccountType__c = 'Dr Lead');
        insert a;
        return a;
    }

    /** Non-Dr-Lead account with a given External_Id__c (valid Company__c). */
    public static Account createCompanyAccount(String externalId) {
        Account a = new Account(Name = 'Co ' + externalId, External_Id__c = externalId, AccountType__c = 'Corporate lead');
        insert a;
        return a;
    }

    /** Branch-record-type account with a given External_Id__c (valid Branch__c per Enforce_Lms_Visit_Fields). */
    public static Account createBranchAccount(String externalId) {
        Id branchRt = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        Account a = new Account(Name = 'Br ' + externalId, External_Id__c = externalId, RecordTypeId = branchRt);
        insert a;
        return a;
    }

    /**
     * @description Builds + inserts a valid LMS Visit opportunity. Pass overrides keyed by field
     * API name to set codes/lookups, e.g.
     *   buildLmsVisit(new Map<String,Object>{'doctorId__c'=>'296970','Doctor__c'=>docAcc.Id});
     * Any Doctor__c override MUST be a Dr Lead account; any Company__c override MUST NOT be.
     */
    public static Opportunity buildLmsVisit(Map<String, Object> overrides) {
        Id rt = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
        Account base = new Account(Name = 'Base ' + visitSeq, AccountType__c = 'Dr Lead');
        insert base;
        Opportunity o = new Opportunity(
            Name = 'Visit ' + visitSeq,
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            RecordTypeId = rt,
            VisitDate__c = Date.today(),
            Visit_Id__c = 'VT' + visitSeq,
            AccountId = base.Id,
            finalValue__c = 100,
            Revenue_Allocated__c = 'Not Allocated',
            Assigned_User_Revenue_Allocation__c = 'Not Allocated',
            Accounts_Mapped__c = 'Yes'
        );
        visitSeq++;
        if (overrides != null) {
            for (String fld : overrides.keySet()) {
                o.put(fld, overrides.get(fld));
            }
        }
        insert o;
        return o;
    }

    /** Requeries an opp with the relationship fields LinkDriftEvaluator / the batches need. */
    public static Opportunity requeryVisitForDrift(Id oppId) {
        return [
            SELECT Id, doctorId__c, branchId__c, customerId__c, Customer_Account_Type__c,
                   Doctor__c, Branch__c, Company__c,
                   Doctor__r.External_Id__c, Branch__r.External_Id__c, Company__r.External_Id__c,
                   Revenue_Allocated__c, Accounts_Mapped__c, TF_Needs_Relink__c
            FROM Opportunity WHERE Id = :oppId
        ];
    }
}