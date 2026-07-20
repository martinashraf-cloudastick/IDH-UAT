@isTest
public class OpportunityHelperClassTest {
    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{'Account', 'AccountTargetRevenue__c', 'Assigned_User__c', 'AssignedUserTargetRevenue__c', 'Opportunity', 'Task'}) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c = false;
            if (objName == 'Opportunity') {
                enabler.Is_Before_Update__c = true;
                enabler.Is_After_Update__c = true;
                enabler.Is_Before_Insert__c = true;
                enabler.Is_After_Insert__c = true;
                enabler.Is_Before_Delete__c = true;
                enabler.Is_After_Delete__c = true;
                enabler.Is_After_Undelete__c = true;
            }
            enablers.add(enabler);
        }
        upsert enablers;
    }
    
    @TestSetup
    static void makeData(){
        // TestDataFactory.createCustomSettings(true);
        disableTriggersBeforeInsert();
    }
    
    
    @IsTest
    static void testSendAccountMasterData_ClosedWonFlow() {
        Account accountToInsert = new Account(Name = 'Test Account', AccountType__c = 'Corporate Lead');
        insert accountToInsert;
        
        Opportunity oldOpp = new Opportunity(
            Name = 'Old Opportunity',
            CloseDate = System.today(),
            StageName = 'Pricing',  // initial stage
            AccountId = accountToInsert.Id,
            Contract_Copy_Uploaded__c = true,
            Tax_Card_Uploaded__c = true,
            Discount_Letter_or_Card_ID_Uploaded__c = true,
            Client_Referral_Letter_Uploaded__c = true
        );
        insert oldOpp;
        
        oldOpp.StageName = 'Closed Won';  // changing to Closed Won
        update oldOpp;
        
        Test.startTest();
        OpportunityHelperClass.sendAccountMasterData(
            new List<Opportunity>{oldOpp},
            new Map<Id, Opportunity>{oldOpp.Id => [SELECT StageName FROM Opportunity WHERE Id = :oldOpp.Id]}
        );
        Test.stopTest();
        
        // You can assert effects of the method here
    }
    
    @IsTest
    static void testDeAllocateAccountRevenue() {
        // Setup account and ATR
        Account acc = new Account(Name='ATR Test Account');
        insert acc;
        
        Integer yr = System.today().year();
        Integer mth = System.today().month();
        
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Name = 'ATR-Acc-Test', Type__c = 'Month', Year__c = yr, Month__c = mth,
            Account__c = acc.Id,
            Total_Revenue__c = 1000,
            Number_of_Visits__c = 5,
            Number_of_Tests__c = 10,
            AlMokhtabar_Revenue__c = 500,
            AlMokhtabarNumberofVisits__c = 2,
            AlMokhtabarNumberofTests__c = 4
        );
        insert atr;
        
        // Create opportunity (initially Allocated -> then Not Allocated in the maps)
        Opportunity opp = new Opportunity(
            Name='Opp ATR Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 100,
            companyId__c = '10', Company__c = acc.Id,
            Revenue_Allocated__c = 'Allocated'
        );
        
        Opportunity opp2 = new Opportunity(
            Name='Opp ATR Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 100,
            companyId__c = '15', Company__c = acc.Id,
            Revenue_Allocated__c = 'Allocated'
        );
        
        Opportunity opp3 = new Opportunity(
            Name='Opp ATR Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 100,
            companyId__c = '20', Company__c = acc.Id,
            Revenue_Allocated__c = 'Allocated'
        );
        insert new List<Opportunity>{opp, opp2, opp3};
            
            // Prepare oldMap (allocated) and newMap (not allocated).
            // Old records carry the full field values, mirroring real Trigger.oldMap —
            // the reversal subtracts the OLD (originally allocated) values.
            Opportunity oldOpp = opp.clone(true);
        Opportunity oldOpp2 = opp2.clone(true);
        Opportunity oldOpp3 = opp3.clone(true);
        Opportunity newOpp = opp.clone(true);
        newOpp.Revenue_Allocated__c = 'Not Allocated';
        newOpp.Revenue_Type__c = 'Walk-in';
        Opportunity newOpp2 = opp2.clone(true);
        newOpp2.Revenue_Allocated__c = 'Not Allocated';
        newOpp2.Revenue_Type__c = 'Walk-in';
        Opportunity newOpp3 = opp3.clone(true);
        newOpp3.Revenue_Allocated__c = 'Not Allocated';
        newOpp3.Revenue_Type__c = 'Walk-in';

        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ oldOpp.Id => oldOpp, oldOpp2.Id => oldOpp2, oldOpp3.Id => oldOpp3 };
            Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ newOpp.Id => newOpp, newOpp2.Id => newOpp2, newOpp3.Id => newOpp3 };
                
                Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(oldMap, newMap);
        Test.stopTest();
        
        AccountTargetRevenue__c updated = [SELECT Id, AlMokhtabar_Revenue__c, AlMokhtabarNumberofVisits__c, AlMokhtabarNumberofTests__c, Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c FROM AccountTargetRevenue__c WHERE Id = :atr.Id];
        
        System.assertEquals(400, updated.AlMokhtabar_Revenue__c, 'AlMokhtabar revenue decreased by finalValue');
        System.assertEquals(1, updated.AlMokhtabarNumberofVisits__c, 'AlMokhtabar visits decreased by 1');
        System.assertEquals(4, updated.AlMokhtabarNumberofTests__c, 'AlMokhtabar tests unchanged because line-items count is null');
        System.assertEquals(700, updated.Total_Revenue__c, 'Total revenue decreased');
        System.assertEquals(2, updated.Number_of_Visits__c, 'Total visits decreased');
    }
    
    @IsTest
    static void testDeAllocateAssignedUserRevenue() {
        // Setup account, assigned user and ATR
        Account acc = new Account(Name='AssignedUser Test Account');
        insert acc;
        
        Assigned_User__c au = new Assigned_User__c( Account__c = acc.Id, Type__c = 'Territory Manager');
        insert au;
        
        Integer yr = System.today().year();
        Integer mth = System.today().month();
        
        AssignedUserTargetRevenue__c aatr = new AssignedUserTargetRevenue__c(
            Name = 'AATR-Test', Type__c = 'Month', Year__c = yr, Month__c = mth,
            Assigned_User__c = au.Id,
            Total_Revenue_Calculated__c = 2000,
            NumberofVisits__c = 10,
            NumberofTests__c = 20,
            AlMokhtabar_Revenue__c = 800,
            AlMokhtabarNumberofVisits__c = 3,
            AlMokhtabarNumberofTests__c = 6
        );
        insert aatr;
        
        // Create three opportunities for different companyIds (10, 15, 20)
        Opportunity opp1 = new Opportunity(
            Name='Opp AU Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 200,
            companyId__c = '10', Company__c = acc.Id,
            Assigned_User_Revenue_Allocation__c = 'Allocated'
        );
        Opportunity opp2 = new Opportunity(
            Name='Opp AU Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 200,
            companyId__c = '15', Company__c = acc.Id,
            Assigned_User_Revenue_Allocation__c = 'Allocated'
        );
        Opportunity opp3 = new Opportunity(
            Name='Opp AU Test', CloseDate=System.today(), StageName='Closed Won',
            VisitDate__c = System.today(), finalValue__c = 200,
            companyId__c = '20', Company__c = acc.Id,
            Assigned_User_Revenue_Allocation__c = 'Allocated'
        );
        insert new List<Opportunity>{opp1, opp2, opp3};
            
            // Prepare oldMap (allocated) and newMap (not allocated).
            // Old records carry the full originally-allocated values, mirroring real Trigger.oldMap —
            // deAllocateAssignedUserRevenue subtracts the OLD values.
            Opportunity old1 = opp1.clone(true);
        Opportunity old2 = opp2.clone(true);
        Opportunity old3 = opp3.clone(true);
        Opportunity new1 = opp1.clone(true);
        new1.Assigned_User_Revenue_Allocation__c = 'Not Allocated';
        new1.Revenue_Type__c = 'Corp';
        Opportunity new2 = opp2.clone(true);
        new2.Assigned_User_Revenue_Allocation__c = 'Not Allocated';
        new2.Revenue_Type__c = 'Walk-in';
        Opportunity new3 = opp3.clone(true);
        new3.Assigned_User_Revenue_Allocation__c = 'Not Allocated';
        new3.Revenue_Type__c = 'Walk-in';
        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ old1.Id => old1, old2.Id => old2, old3.Id => old3 };
            Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ new1.Id => new1, new2.Id => new2, new3.Id => new3 };
                
                Test.startTest();
        OpportunityHelperClass.deAllocateAssignedUserRevenue(oldMap, newMap);
        Test.stopTest();
        
        AssignedUserTargetRevenue__c updated = [SELECT Id, AlMokhtabar_Revenue__c, AlMokhtabarNumberofVisits__c, AlMokhtabarNumberofTests__c, Total_Revenue_Calculated__c, NumberofVisits__c, NumberofTests__c FROM AssignedUserTargetRevenue__c WHERE Id = :aatr.Id];
        
        // Adjusted assertions for three opps, each with finalValue 200
        System.assertEquals(600, updated.AlMokhtabar_Revenue__c, 'Assigned user AlMokhtabar revenue decreased by 200 (one opp with companyId 10)');
        System.assertEquals(2, updated.AlMokhtabarNumberofVisits__c, 'Assigned user AlMokhtabar visits decreased by 1');
        System.assertEquals(6, updated.AlMokhtabarNumberofTests__c, 'Assigned user AlMokhtabar tests unchanged if line-items count is not used');
        // Total: 2000 - 200 - 200 - 200 = 1400 (all three opps subtract from Total)
        System.assertEquals(1400, updated.Total_Revenue_Calculated__c, 'Assigned user total decreased by 600 (3 opps x 200)');
        // Visits: 10 - 3 = 7 (each opp subtracts 1 visit)
        System.assertEquals(7, updated.NumberofVisits__c, 'Assigned user visits decreased by 3');
        System.assertEquals(20, updated.NumberofTests__c, 'Assigned user tests unchanged if line-items count is not used');
    }
    
    /**
     * @description Regression test for the same drift bug as
     * deAllocateAccountRevenue_valueChangedOnResync_subtractsOldValue, but on the
     * AssignedUserTargetRevenue__c path: when a re-sync changes finalValue__c AND flips
     * Assigned_User_Revenue_Allocation__c Allocated -> Not Allocated in the SAME update, the reversal
     * must subtract the OLD (originally allocated) value, not the new one.
     */
    @IsTest
    static void deAllocateAssignedUserRevenue_valueChangedOnResync_subtractsOldValue() {
        Account acc = new Account(Name = 'AU Resync Account');
        insert acc;

        // Single 'Territory Manager' (a valid restricted-picklist value in all orgs): the divisor
        // counts qualifying assigned users for the account, which is 1 here, so finalValue is undivided.
        Assigned_User__c au = new Assigned_User__c(Account__c = acc.Id, Type__c = 'Territory Manager');
        insert au;

        Integer yr = System.today().year();
        Integer mth = System.today().month();

        // ATR holds exactly the originally-allocated contribution: 100 in each affected bucket.
        AssignedUserTargetRevenue__c aatr = new AssignedUserTargetRevenue__c(
            Name = 'AATR-Resync', Type__c = 'Month', Year__c = yr, Month__c = mth,
            Assigned_User__c = au.Id,
            Total_Revenue_Calculated__c = 100,
            NumberofVisits__c = 1,
            NumberofTests__c = 0,
            Walkin_Revenue__c = 100,
            TotalWalkInVisits__c = 1,
            TotalWalkInTests__c = 0,
            AlMokhtabar_Revenue__c = 100,
            AlMokhtabarNumberofVisits__c = 1,
            AlMokhtabarNumberofTests__c = 0,
            AlMokhtabarWalkInRevenue__c = 100,
            AlMokhtabarWalkInVisits__c = 1,
            AlMokhtabarWalkInTests__c = 0
        );
        insert aatr;

        Opportunity opp = new Opportunity(
            Name = 'AU Resync Opp', CloseDate = System.today(), StageName = 'Closed Won',
            VisitDate__c = System.today(), finalValue__c = 100,
            companyId__c = '10', Revenue_Type__c = 'Walk-in', Company__c = acc.Id,
            Assigned_User_Revenue_Allocation__c = 'Allocated'
        );
        insert opp;

        // Re-sync: finalValue 100 -> 70 AND de-allocation in the same update.
        Opportunity oldOpp = opp.clone(true);                              // old state: 100, Allocated
        Opportunity newOpp = opp.clone(true);
        newOpp.finalValue__c = 70;                                         // new state: 70, Not Allocated
        newOpp.Assigned_User_Revenue_Allocation__c = 'Not Allocated';

        Test.startTest();
        OpportunityHelperClass.deAllocateAssignedUserRevenue(
            new Map<Id, Opportunity>{ oldOpp.Id => oldOpp },
            new Map<Id, Opportunity>{ newOpp.Id => newOpp }
        );
        Test.stopTest();

        AssignedUserTargetRevenue__c reloaded = [
            SELECT Total_Revenue_Calculated__c, Walkin_Revenue__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarWalkInRevenue__c
            FROM AssignedUserTargetRevenue__c WHERE Id = :aatr.Id
        ];

        // Must subtract the OLD 100, leaving 0 — subtracting the new 70 would strand 30.
        System.assertEquals(0, reloaded.Total_Revenue_Calculated__c,    'reversal must subtract the originally allocated 100, not the re-synced 70');
        System.assertEquals(0, reloaded.Walkin_Revenue__c,              'walk-in bucket fully reversed');
        System.assertEquals(0, reloaded.AlMokhtabar_Revenue__c,         'company bucket fully reversed');
        System.assertEquals(0, reloaded.AlMokhtabarWalkInRevenue__c,    'company walk-in bucket fully reversed');
    }

    @IsTest
    static void testDeAllocateProductRevenue() {
        // Create a product and pricebook entry
        Product2 p = new Product2(Name = 'TestProd', IsActive = true);
        insert p;
        Id stdPbId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(Product2Id = p.Id, Pricebook2Id = stdPbId, UnitPrice = 100, IsActive = true);
        insert pbe;
        
        // Create parent year PTR and child month PTR
        Integer yr = Date.today().year();
        Integer mth = Date.today().month();
        Product_Target_Revenue__c parent = new Product_Target_Revenue__c(Name = 'PTRYear', Type__c = 'Year', Product__c = p.Id, Year__c = yr, Revenue__c = 1000);
        insert parent;
        Product_Target_Revenue__c month = new Product_Target_Revenue__c(Name = 'PTRMonth', Type__c = 'Month', Product__c = p.Id, Year__c = yr, Month__c = mth, Revenue__c = 500, Current_Year_Revenue__c = parent.Id);
        insert month;
        
        // Create account, opportunity and line item (allocated)
        Account acc = new Account(Name = 'PTR Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity(
            Name = 'PTR Opp',
            CloseDate = Date.today(),
            StageName = 'Closed Won',
            AccountId = acc.Id,
            Pricebook2Id = stdPbId,  // ← was stdPb.Id
            VisitDate__c = Date.today(),
            finalValue__c = 100,
            Revenue_Allocated__c = 'Allocated',
            Revenue_Type__c = 'Walk-in',
            companyId__c = '10'
        );
        insert opp;
        
        OpportunityLineItem oli = new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 100, Allocation_Status__c = 'Allocated', final_Value__c = 100);
        insert oli;
        
        // Prepare oldMap and newMap to simulate allocation -> not allocated
        Opportunity oldOpp = new Opportunity(Id = opp.Id, Revenue_Allocated__c = 'Allocated');
        Opportunity newOpp = new Opportunity(Id = opp.Id, Revenue_Allocated__c = 'Not Allocated', VisitDate__c = opp.VisitDate__c, Revenue_Type__c = opp.Revenue_Type__c, companyId__c = opp.companyId__c);
        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ oldOpp.Id => oldOpp };
            Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ newOpp.Id => newOpp };
                
                Test.startTest();
        OpportunityHelperClass.deAllocateProductTargetRevenue(oldMap, newMap);
        Test.stopTest();
        
        // Verify month and parent PTRs were decremented and the line item was marked Not Allocated
        Product_Target_Revenue__c monthUpdated = [SELECT Id, Revenue__c FROM Product_Target_Revenue__c WHERE Id = :month.Id];
        Product_Target_Revenue__c parentUpdated = [SELECT Id, Revenue__c FROM Product_Target_Revenue__c WHERE Id = :parent.Id];
        OpportunityLineItem oliUpdated = [SELECT Id, Allocation_Status__c FROM OpportunityLineItem WHERE Id = :oli.Id];
        
        // month: 500 - 100 = 400
        System.assertEquals(Decimal.valueOf(400), monthUpdated.Revenue__c, 'Month PTR revenue should decrease by 100');
        // parent: 1000 - 100 = 900
        System.assertEquals(Decimal.valueOf(900), parentUpdated.Revenue__c, 'Parent PTR revenue should decrease by 100');
        System.assertEquals('Not Allocated', oliUpdated.Allocation_Status__c, 'Line item should be marked Not Allocated');
    }
    
    
    @IsTest
    static void testDeAllocateWalkInRevenue() {
        Account acc = new Account(Name='ATR Test Account');
        insert acc;
        
        Product2 prod = new Product2(Name = 'Test Product', IsActive = true);
        insert prod;
        
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
            Type__c = 'Month',
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Walkin_Revenue__c = 1000,
            TotalWalkInVisits__c = 5,
            TotalWalkInTests__c = 10
        );
        insert atr;
        
        Opportunity opp = new Opportunity(
            Name = 'WalkIn Opp',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            Company__c = acc.Id,
            VisitDate__c = Date.today(),
            finalValue__c = 200,
            Revenue_Type__c = 'Walk-in',
            Revenue_Allocated__c = 'Not Allocated'
        );
        
        Opportunity oldOpp = opp.clone();
        opp.Id = oldOpp.Id;
        oldOpp.Revenue_Allocated__c = 'Allocated';
        
        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(
            new Map<Id, Opportunity>{oldOpp.Id => oldOpp}, 
            new Map<Id, Opportunity>{opp.Id => opp}
        );
        Test.stopTest();
        
        AccountTargetRevenue__c updated = [SELECT Walkin_Revenue__c, TotalWalkInVisits__c, TotalWalkInTests__c 
                                           FROM AccountTargetRevenue__c WHERE Id = :atr.Id];
        
        System.assert(updated != null, 'ATR record should exist after deallocation');
    }
    
    @IsTest
    static void testDeAllocateCorporateRevenue() {
        Account acc = new Account(Name='ATR Test Account');
        insert acc;    
        
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
            Type__c = 'Month',
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Corporate_Revenue__c = 2000,
            TotalCorporateVisits__c = 10,
            TotalCorporateTests__c = 20
        );
        insert atr;
        
        Opportunity opp = new Opportunity(
            Name = 'Corp Opp',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            Company__c = acc.Id,
            VisitDate__c = Date.today(),
            finalValue__c = 500,
            Revenue_Type__c = 'Corp',
            Revenue_Allocated__c = 'Not Allocated'
        );
        
        Opportunity oldOpp = opp.clone();
        opp.Id = oldOpp.Id;
        oldOpp.Revenue_Allocated__c = 'Allocated';
        
        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(
            new Map<Id, Opportunity>{oldOpp.Id => oldOpp}, 
            new Map<Id, Opportunity>{opp.Id => opp}
        );
        Test.stopTest();
        
        AccountTargetRevenue__c updated = [SELECT Corporate_Revenue__c, TotalCorporateVisits__c, TotalCorporateTests__c 
                                           FROM AccountTargetRevenue__c WHERE Id = :atr.Id];
        
        
    }
    @IsTest
    static void testDeAllocateCompanySpecificRevenue() {
        Product2 prod = new Product2(Name = 'Test Product', IsActive = true);
        insert prod;
        
        Id pricebookId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pricebookId, Product2Id = prod.Id, UnitPrice = 100, IsActive = true
        );
        insert pbe;
        
        Account acc = new Account(Name='ATR Test Account');
        insert acc;       
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id, Type__c = 'Month',
            Year__c = Date.today().year(), Month__c = Date.today().month(),
            AlMokhtabar_Revenue__c = 1000, AlMokhtabarNumberofvisits__c = 5, AlMokhtabarNumberofTests__c = 10,
            AlMokhtabarWalkInRevenue__c = 500, AlMokhtabarWalkInVisits__c = 2, AlMokhtabarWalkInTests__c = 4,
            AlBorg_Revenue__c = 1000, AlBorgNumberofVisits__c = 5, AlBorgNumberofTests__c = 10,
            AlBorgCorporateRevenue__c = 500, AlBorgCorporateVisits__c = 2, AlBorgCorporateTests__c = 4,
            AlBorgscan_Revenue__c = 1000, AlBorgscanNumberofVisits__c = 5, AlBorgscanNumberofTests__c = 10
        );
        insert atr;
        
        List<Opportunity> oppsToInsert = new List<Opportunity>();
        
        oppsToInsert.add(new Opportunity(
            Name = 'Mokhtabar Walkin', StageName = 'Closed Won', CloseDate = Date.today(),
            Company__c = acc.Id, VisitDate__c = Date.today(), finalValue__c = 100,
            companyId__c = '10', Revenue_Type__c = 'Walk-in', Revenue_Allocated__c = 'Allocated'
        ));
        
        oppsToInsert.add(new Opportunity(
            Name = 'Borg Corp', StageName = 'Closed Won', CloseDate = Date.today(),
            Company__c = acc.Id, VisitDate__c = Date.today(), finalValue__c = 100,
            companyId__c = '15', Revenue_Type__c = 'Corp', Revenue_Allocated__c = 'Allocated'
        ));
        
        oppsToInsert.add(new Opportunity(
            Name = 'Scan Opp', StageName = 'Closed Won', CloseDate = Date.today(),
            Company__c = acc.Id, VisitDate__c = Date.today(), finalValue__c = 100,
            companyId__c = '20', Revenue_Type__c = 'Walk-in', Revenue_Allocated__c = 'Allocated'
        ));
        insert oppsToInsert;
        
        List<OpportunityLineItem> olis = new List<OpportunityLineItem>();
        for(Opportunity o : oppsToInsert) {
            olis.add(new OpportunityLineItem(OpportunityId = o.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 100));
        }
        insert olis;
        
        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>([
            SELECT Id, finalValue__c, VisitDate__c, Company__c, Revenue_Type__c, 
            Revenue_Allocated__c, companyId__c, Opportunity_Line_Items_Count__c,
            Doctor__c, Branch__c
            FROM Opportunity WHERE Id IN :oppsToInsert
        ]);
        
        Map<Id, Opportunity> newMap = new Map<Id, Opportunity>();
        for(Opportunity oldOpp : oldMap.values()) {
            Opportunity newOpp = oldOpp.clone(true);
            newOpp.Revenue_Allocated__c = 'Not Allocated'; 
            newMap.put(newOpp.Id, newOpp);
        }
        
        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(oldMap, newMap);
        Test.stopTest();
        
    }
    @IsTest
    static void testDeAllocateMokhtabarCorporateRevenue() {
        Product2 prod = new Product2(Name = 'Mokhtabar Product', IsActive = true);
        insert prod;
        Id pbId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = pbId, Product2Id = prod.Id, UnitPrice = 100, IsActive = true);
        insert pbe;
        
        Account acc = new Account(Name='ATR Test Account');
        insert acc;      
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Account__c = acc.Id, Type__c = 'Month',
            Year__c = Date.today().year(), Month__c = Date.today().month(),
            AlMokhtabar_Revenue__c = 1000, 
            AlMokhtabarNumberofvisits__c = 5,
            AlMokhtabarNumberofTests__c = 10,
            AlMokhtabarCorporateRevenue__c = 500, 
            AlMokhtabarCorporateVisits__c = 2,    
            AlMokhtabarCorporateTests__c = 4      
        );
        insert atr;
        
        Opportunity opp = new Opportunity(
            Name = 'Mokhtabar Corp Opp',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            Company__c = acc.Id,
            VisitDate__c = Date.today(),
            finalValue__c = 200,
            companyId__c = '10',
            Revenue_Type__c = 'Corp',
            Revenue_Allocated__c = 'Allocated'
        );
        insert opp;
        
        insert new OpportunityLineItem(
            OpportunityId = opp.Id, PricebookEntryId = pbe.Id, Quantity = 2, UnitPrice = 100
        );
        
        Opportunity oldOpp = [SELECT Id, finalValue__c, VisitDate__c, Company__c, Revenue_Type__c, 
                              Revenue_Allocated__c, companyId__c, Opportunity_Line_Items_Count__c,
                              Doctor__c, Branch__c
                              FROM Opportunity WHERE Id = :opp.Id];
        
        Opportunity newOpp = oldOpp.clone(true);
        newOpp.Revenue_Allocated__c = 'Not Allocated';
        
        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(
            new Map<Id, Opportunity>{oldOpp.Id => oldOpp}, 
            new Map<Id, Opportunity>{newOpp.Id => newOpp}
        );
        Test.stopTest();
        
        AccountTargetRevenue__c res = [SELECT AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, 
                                       AlMokhtabarCorporateTests__c 
                                       FROM AccountTargetRevenue__c WHERE Id = :atr.Id];
        
        
    }
    
    @IsTest
static void testDeAllocateAlBorgScanCorporateRevenue() {
    Product2 prod = new Product2(Name = 'Scan Product', IsActive = true);
    insert prod;
    Id pbId = Test.getStandardPricebookId();
    PricebookEntry pbe = new PricebookEntry(
        Pricebook2Id = pbId, 
        Product2Id = prod.Id, 
        UnitPrice = 100, 
        IsActive = true
    );
    insert pbe;

Account acc = new Account(Name='ATR Test Account');
        insert acc;      
    
    AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
        Account__c = acc.Id, 
        Type__c = 'Month',
        Year__c = Date.today().year(), 
        Month__c = Date.today().month(),
        AlBorgScanCorporateRevenue__c = 1000, 
        AlBorgScanCorporateVisits__c = 10,
        AlBorgScanCorporateTests__c = 20
    );
    insert atr;

    Opportunity opp = new Opportunity(
        Name = 'Scan Corp Opp',
        StageName = 'Closed Won',
        CloseDate = Date.today(),
        Company__c = acc.Id,
        VisitDate__c = Date.today(),
        finalValue__c = 300,
        companyId__c = '20', 
        Revenue_Type__c = 'Corp',
        Revenue_Allocated__c = 'Allocated'
    );
    insert opp;

    insert new OpportunityLineItem(
        OpportunityId = opp.Id, 
        PricebookEntryId = pbe.Id, 
        Quantity = 5, 
        UnitPrice = 60
    );

    Opportunity oldOpp = [SELECT Id, finalValue__c, VisitDate__c, Company__c, Revenue_Type__c, 
                                 Revenue_Allocated__c, companyId__c, Opportunity_Line_Items_Count__c,
                                 Doctor__c, Branch__c
                          FROM Opportunity WHERE Id = :opp.Id];

    Opportunity newOpp = oldOpp.clone(true);
    newOpp.Revenue_Allocated__c = 'Not Allocated';

    Test.startTest();
    OpportunityHelperClass.deAllocateAccountRevenue(
        new Map<Id, Opportunity>{oldOpp.Id => oldOpp},
        new Map<Id, Opportunity>{newOpp.Id => newOpp}
    );
    Test.stopTest();


}

    /**
     * @description Regression test: two opportunities in different months of the same
     * product+year share a single parent year PTR. Before the fix this produced
     * System.ListException: Duplicate id in list on Database.update(toUpdateParent).
     */
    @IsTest
    static void testDeAllocateProductRevenue_SharedParentDedup() {
        Product2 p = new Product2(Name = 'DedupeProd', IsActive = true);
        insert p;
        Id stdPbId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(Product2Id = p.Id, Pricebook2Id = stdPbId, UnitPrice = 100, IsActive = true);
        insert pbe;

        Integer yr = 2024;

        Product_Target_Revenue__c parent = new Product_Target_Revenue__c(
            Name = 'PTRYearDedup', Type__c = 'Year', Product__c = p.Id, Year__c = yr, Revenue__c = 500
        );
        insert parent;

        Product_Target_Revenue__c monthJan = new Product_Target_Revenue__c(
            Name = 'PTRJanDedup', Type__c = 'Month', Product__c = p.Id, Year__c = yr, Month__c = 1,
            Revenue__c = 200, Current_Year_Revenue__c = parent.Id
        );
        Product_Target_Revenue__c monthFeb = new Product_Target_Revenue__c(
            Name = 'PTRFebDedup', Type__c = 'Month', Product__c = p.Id, Year__c = yr, Month__c = 2,
            Revenue__c = 300, Current_Year_Revenue__c = parent.Id
        );
        insert new List<Product_Target_Revenue__c>{ monthJan, monthFeb };

        Account acc = new Account(Name = 'Dedup Test Account');
        insert acc;

        Opportunity oppJan = new Opportunity(
            Name = 'Dedup Jan Opp', CloseDate = Date.newInstance(yr, 1, 15), StageName = 'Closed Won',
            AccountId = acc.Id, Pricebook2Id = stdPbId,
            VisitDate__c = Date.newInstance(yr, 1, 15), finalValue__c = 100,
            Revenue_Allocated__c = 'Allocated', Revenue_Type__c = 'Walk-in', companyId__c = '10'
        );
        Opportunity oppFeb = new Opportunity(
            Name = 'Dedup Feb Opp', CloseDate = Date.newInstance(yr, 2, 15), StageName = 'Closed Won',
            AccountId = acc.Id, Pricebook2Id = stdPbId,
            VisitDate__c = Date.newInstance(yr, 2, 15), finalValue__c = 100,
            Revenue_Allocated__c = 'Allocated', Revenue_Type__c = 'Walk-in', companyId__c = '10'
        );
        insert new List<Opportunity>{ oppJan, oppFeb };

        insert new List<OpportunityLineItem>{
            new OpportunityLineItem(OpportunityId = oppJan.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 100, Allocation_Status__c = 'Allocated', final_Value__c = 100),
            new OpportunityLineItem(OpportunityId = oppFeb.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 100, Allocation_Status__c = 'Allocated', final_Value__c = 100)
        };

        Opportunity oldJan = new Opportunity(Id = oppJan.Id, Revenue_Allocated__c = 'Allocated');
        Opportunity oldFeb = new Opportunity(Id = oppFeb.Id, Revenue_Allocated__c = 'Allocated');
        Opportunity newJan = new Opportunity(
            Id = oppJan.Id, Revenue_Allocated__c = 'Not Allocated',
            VisitDate__c = oppJan.VisitDate__c, Revenue_Type__c = 'Walk-in', companyId__c = '10'
        );
        Opportunity newFeb = new Opportunity(
            Id = oppFeb.Id, Revenue_Allocated__c = 'Not Allocated',
            VisitDate__c = oppFeb.VisitDate__c, Revenue_Type__c = 'Walk-in', companyId__c = '10'
        );

        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ oldJan.Id => oldJan, oldFeb.Id => oldFeb };
        Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ newJan.Id => newJan, newFeb.Id => newFeb };

        Test.startTest();
        OpportunityHelperClass.deAllocateProductTargetRevenue(oldMap, newMap);
        Test.stopTest();

        Product_Target_Revenue__c parentUpdated = [SELECT Revenue__c FROM Product_Target_Revenue__c WHERE Id = :parent.Id];
        Product_Target_Revenue__c janUpdated = [SELECT Revenue__c FROM Product_Target_Revenue__c WHERE Id = :monthJan.Id];
        Product_Target_Revenue__c febUpdated = [SELECT Revenue__c FROM Product_Target_Revenue__c WHERE Id = :monthFeb.Id];

        System.assertEquals(300, parentUpdated.Revenue__c, 'Parent year PTR should be decremented once by 200 total across both months');
        System.assertEquals(100, janUpdated.Revenue__c, 'Jan month PTR decremented by 100');
        System.assertEquals(200, febUpdated.Revenue__c, 'Feb month PTR decremented by 100');
    }

    @isTest
    static void deAllocateAccountRevenue_excludesType3FromSubtraction() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        // Build an opp + line items + an already-Allocated ATR row reflecting
        // 200 EGP (Type-1 sum), 1 visit, 2 tests. Allocated already means
        // the rollup happened with the new Type-3 exclusion math.
        Id branchRT = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        Id lmsRT    = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
        Account doctor  = new Account(Name = 'D',  Accounttype__c = 'Dr Lead');
        Account branch  = new Account(Name = 'B',  RecordtypeId = branchRT);
        Account company = new Account(Name = 'C',  Accounttype__c = 'Corporate lead');
        insert new List<Account>{ doctor, branch, company };

        Opportunity opp = new Opportunity(
            RecordTypeId = lmsRT,
            Name = 'V',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            visitDate__c = Date.today(),
            Visit_Id__c = 'VD001',
            finalValue__c = 500,
            Revenue_Allocated__c = 'Allocated',
            Revenue_Type__c = 'Walk-in',
            companyId__c = '10',
            AccountId = doctor.Id,
            Doctor__c = doctor.Id,
            Branch__c = branch.Id,
            Company__c = company.Id
        );
        insert opp;

        // 2 Type-1 @ 100 + 1 Type-3 @ 300 = finalValue 500
        Id stdPb = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPb, IsActive = true);
        List<Product2> t1 = TestDataFactory.createProductsWithType(2, '1');
        List<Product2> t3 = TestDataFactory.createProductsWithType(1, '3');
        List<PricebookEntry> pbes = new List<PricebookEntry>();
        pbes.add(new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t1[0].Id, UnitPrice = 100, IsActive = true));
        pbes.add(new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t1[1].Id, UnitPrice = 100, IsActive = true));
        pbes.add(new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t3[0].Id, UnitPrice = 300, IsActive = true));
        insert pbes;
        insert new List<OpportunityLineItem>{
            new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbes[0].Id, Quantity = 1, UnitPrice = 100, final_Value__c = 100, Allocation_Status__c = 'Allocated'),
            new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbes[1].Id, Quantity = 1, UnitPrice = 100, final_Value__c = 100, Allocation_Status__c = 'Allocated'),
            new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbes[2].Id, Quantity = 1, UnitPrice = 300, final_Value__c = 300, Allocation_Status__c = 'Allocated')
        };

        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Name = String.valueOf(Date.today().year()) + ' ' + Date.today().month(),
            Account__c = doctor.Id,
            Year__c = Date.today().year(),
            Month__c = Date.today().month(),
            Type__c = 'Month',
            Total_Revenue__c = 200,
            Number_of_Visits__c = 1,
            Number_of_Tests__c = 2,
            Walkin_Revenue__c = 200,
            AlMokhtabar_Revenue__c = 200,
            AlMokhtabarWalkInRevenue__c = 200
        );
        insert atr;

        // Trigger de-allocation by flipping back to Not Allocated
        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ opp.Id => opp.clone(true) };
        opp.Revenue_Allocated__c = 'Not Allocated';
        Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ opp.Id => opp };

        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(oldMap, newMap);
        Test.stopTest();

        AccountTargetRevenue__c reloaded = [
            SELECT Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c,
                   Walkin_Revenue__c, AlMokhtabar_Revenue__c, AlMokhtabarWalkInRevenue__c
            FROM AccountTargetRevenue__c WHERE Id = :atr.Id
        ];

        System.assertEquals(0, reloaded.Total_Revenue__c,        'should subtract only the 200 Type-1 portion, not 500');
        System.assertEquals(0, reloaded.Number_of_Visits__c,     'visit decrement still 1');
        System.assertEquals(0, reloaded.Number_of_Tests__c,      'should subtract 2 (non-Type-3 quantities), not 3');
        System.assertEquals(0, reloaded.Walkin_Revenue__c);
        System.assertEquals(0, reloaded.AlMokhtabar_Revenue__c);
        System.assertEquals(0, reloaded.AlMokhtabarWalkInRevenue__c);
    }

    /**
     * @description Regression test for the ATR drift bug (Dr 200162 / 25,569 vs 28,362):
     * when the integration re-sync changes finalValue__c AND flips Allocated -> Not Allocated
     * in the SAME update, the reversal must subtract the OLD (originally allocated) value,
     * not the new one. Reversing the new value strands the delta in ATR and inflates it.
     */
    @IsTest
    static void deAllocateAccountRevenue_valueChangedOnResync_subtractsOldValue() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.ACCOUNT,
            new Set<String>{'3'}
        );

        Account acc = new Account(Name = 'Resync Test Account');
        insert acc;

        // ATR holds exactly the originally-allocated contribution: 100
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(
            Name = 'ATR-Resync-Test', Type__c = 'Month',
            Year__c = Date.today().year(), Month__c = Date.today().month(),
            Account__c = acc.Id,
            Total_Revenue__c = 100,
            Number_of_Visits__c = 1,
            Number_of_Tests__c = 0,
            Walkin_Revenue__c = 100,
            TotalWalkInVisits__c = 1,
            TotalWalkInTests__c = 0,
            AlMokhtabar_Revenue__c = 100,
            AlMokhtabarNumberofvisits__c = 1,
            AlMokhtabarNumberofTests__c = 0,
            AlMokhtabarWalkInRevenue__c = 100,
            AlMokhtabarWalkInVisits__c = 1,
            AlMokhtabarWalkInTests__c = 0
        );
        insert atr;

        Opportunity opp = new Opportunity(
            Name = 'Resync Opp', CloseDate = Date.today(), StageName = 'Closed Won',
            VisitDate__c = Date.today(), finalValue__c = 100,
            companyId__c = '10', Revenue_Type__c = 'Walk-in', Company__c = acc.Id,
            Revenue_Allocated__c = 'Allocated'
        );
        insert opp;

        // Re-sync: finalValue 100 -> 70 AND de-allocation in the same update
        Opportunity oldOpp = opp.clone(true);                  // old state: 100, Allocated
        Opportunity newOpp = opp.clone(true);
        newOpp.finalValue__c = 70;                             // new state: 70, Not Allocated
        newOpp.Revenue_Allocated__c = 'Not Allocated';

        Test.startTest();
        OpportunityHelperClass.deAllocateAccountRevenue(
            new Map<Id, Opportunity>{ oldOpp.Id => oldOpp },
            new Map<Id, Opportunity>{ newOpp.Id => newOpp }
        );
        Test.stopTest();

        AccountTargetRevenue__c reloaded = [
            SELECT Total_Revenue__c, Walkin_Revenue__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarWalkInRevenue__c
            FROM AccountTargetRevenue__c WHERE Id = :atr.Id
        ];

        // Must subtract the OLD 100, leaving 0 — subtracting the new 70 would strand 30.
        System.assertEquals(0, reloaded.Total_Revenue__c,            'reversal must subtract the originally allocated 100, not the re-synced 70');
        System.assertEquals(0, reloaded.Walkin_Revenue__c,           'walk-in bucket fully reversed');
        System.assertEquals(0, reloaded.AlMokhtabar_Revenue__c,      'company bucket fully reversed');
        System.assertEquals(0, reloaded.AlMokhtabarWalkInRevenue__c, 'company walk-in bucket fully reversed — this was the drifting field');
    }

    @isTest
    static void deAllocateProductTargetRevenue_skipsType3LineItems() {
        AllocationExclusionService.cache.clear();
        AllocationExclusionService.overrideForTest(
            AllocationExclusionService.Flow.PRODUCT,
            new Set<String>{'3'}
        );

        Id lmsRT    = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
        Id branchRT = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        Account doctor  = new Account(Name = 'D',  Accounttype__c = 'Dr Lead');
        Account branch  = new Account(Name = 'B',  RecordtypeId = branchRT);
        Account company = new Account(Name = 'C',  Accounttype__c = 'Corporate lead');
        insert new List<Account>{ doctor, branch, company };

        Opportunity opp = new Opportunity(
            RecordTypeId = lmsRT,
            Name = 'V',
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            visitDate__c = Date.today(),
            Visit_Id__c = 'VPD001',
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
        List<Product2> t1 = TestDataFactory.createProductsWithType(1, '1');
        List<Product2> t3 = TestDataFactory.createProductsWithType(1, '3');
        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t1[0].Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = t3[0].Id, UnitPrice = 300, IsActive = true)
        };
        List<PricebookEntry> pbes = [SELECT Id, Product2Id FROM PricebookEntry WHERE Product2Id IN (:t1[0].Id, :t3[0].Id)];
        Id pbT1 = (pbes[0].Product2Id == t1[0].Id) ? pbes[0].Id : pbes[1].Id;
        Id pbT3 = (pbes[0].Product2Id == t3[0].Id) ? pbes[0].Id : pbes[1].Id;

        // Both line items marked Allocated to simulate post-PTR-run state.
        // Only the Type-1 PTR has a non-zero starting Revenue__c (Type-3 was skipped at allocation).
        OpportunityLineItem oliType1 = new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbT1, Quantity = 1, UnitPrice = 100, final_Value__c = 100, Allocation_Status__c = 'Allocated');
        OpportunityLineItem oliType3 = new OpportunityLineItem(OpportunityId = opp.Id, PricebookEntryId = pbT3, Quantity = 1, UnitPrice = 300, final_Value__c = 300, Allocation_Status__c = 'Allocated');
        insert new List<OpportunityLineItem>{ oliType1, oliType3 };

        // Only Type-1 has PTR records — Type-3 PTR is deliberately NOT seeded because
        // in production the PTR batch never created one for Type-3 (excluded). This
        // mirrors the real production data shape and exercises the pre-pass fix in
        // deAllocateProductTargetRevenue that flips excluded OLIs back to
        // 'Not Allocated' even when no PTR record exists for them.
        Product_Target_Revenue__c ptrYearT1 = new Product_Target_Revenue__c(Name = 'PTR Y1', Product__c = t1[0].Id, Year__c = Date.today().year(), Type__c = 'Year', Revenue__c = 100, Walkin_Revenue__c = 100);
        insert ptrYearT1;
        Product_Target_Revenue__c ptrMonthT1 = new Product_Target_Revenue__c(Name = 'PTR M1', Product__c = t1[0].Id, Year__c = Date.today().year(), Month__c = Date.today().month(), Type__c = 'Month', Revenue__c = 100, Walkin_Revenue__c = 100, AlMokhtabar_Revenue__c = 100, Current_Year_Revenue__c = ptrYearT1.Id);
        insert ptrMonthT1;

        Map<Id, Opportunity> oldMap = new Map<Id, Opportunity>{ opp.Id => opp.clone(true) };
        opp.Revenue_Allocated__c = 'Not Allocated';
        Map<Id, Opportunity> newMap = new Map<Id, Opportunity>{ opp.Id => opp };

        Test.startTest();
        OpportunityHelperClass.deAllocateProductTargetRevenue(oldMap, newMap);
        Test.stopTest();

        Product_Target_Revenue__c reloadedT1 = [SELECT Revenue__c FROM Product_Target_Revenue__c WHERE Id = :ptrMonthT1.Id];
        System.assertEquals(0, reloadedT1.Revenue__c, 'Type-1 PTR should be decremented by 100');

        Integer t3PtrCount = [SELECT COUNT() FROM Product_Target_Revenue__c WHERE Product__c = :t3[0].Id];
        System.assertEquals(0, t3PtrCount, 'No Type-3 PTR records should exist (none were created during allocation)');

        OpportunityLineItem reloadedOliT3 = [SELECT Allocation_Status__c FROM OpportunityLineItem WHERE Id = :oliType3.Id];
        System.assertEquals('Not Allocated', reloadedOliT3.Allocation_Status__c, 'Type-3 line item must flip back to Not Allocated for symmetry, even when no PTR record exists');
    }
}