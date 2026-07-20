public class OpportunityHelperClass {
    
    public static void sendAccountMasterData(List<Opportunity> newOpportunities, Map<Id, Opportunity> oldMap){
        list<Id> accountIds = new list<Id>();
        for(Opportunity opp : newOpportunities){
            if(opp.Record_Type_Name__c!='LMS Visit'){
                if(oldMap.get(opp.id)!= null && (opp.StageName == 'Closed Won' && opp.StageName!=oldMap.get(opp.id).stageName && opp.AccountId != null && opp.Account.AccountType__c != 'Dr Lead')){
                    accountIds.add(opp.AccountId);
                }
            }
        }
        if(accountIds.size()>0){
            AccountHelperClass.LMS_SendAccountsFuture(accountIds);
        }
    }

    /**
     * @description Before-update: flags an LMS Visit opp when any linkage code
     * (doctorId__c/branchId__c/customerId__c/Customer_Account_Type__c) changes, so DriftResetBatch can refresh the
     * now-stale account lookup, and (defense-in-depth) forces Revenue_Allocated__c='Not Allocated'
     * so the de-allocate invariant holds for every write path. Pure in-memory field sets —
     * no SOQL/DML, bulk-safe.
     * @param newRecords Trigger.new
     * @param oldMap     Trigger.oldMap
     */
    public static void flagRelinkOnCodeChange(List<Opportunity> newRecords, Map<Id, Opportunity> oldMap) {
        System.debug('flagRelinkOnCodeChange START - count: ' + (newRecords == null ? 0 : newRecords.size()));
        if (newRecords == null || oldMap == null) return;
        Id lmsVisitRtId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();
        for (Opportunity opp : newRecords) {
            if (opp.RecordTypeId != lmsVisitRtId) continue;
            Opportunity oldOpp = oldMap.get(opp.Id);
            if (oldOpp == null) continue;
            Boolean codeChanged =
                opp.doctorId__c   != oldOpp.doctorId__c  ||
                opp.branchId__c   != oldOpp.branchId__c  ||
                opp.customerId__c != oldOpp.customerId__c ||
                opp.Customer_Account_Type__c != oldOpp.Customer_Account_Type__c; // company key suffix depends on it
            if (codeChanged) {
                opp.TF_Needs_Relink__c = true;
                // Defense-in-depth: enforce the de-allocate invariant for ANY write path. The live
                // path (CreateUpdateVisitApiHelper) already flips to 'Not Allocated'; this makes it
                // hold by construction so a future reactivation of a non-flipping endpoint
                // (LMS_UpdateVisitApi / LMS_DoctorChangeApi) can't silently strand revenue.
                if (opp.Revenue_Allocated__c == 'Allocated') opp.Revenue_Allocated__c = 'Not Allocated';
                System.debug('flagRelinkOnCodeChange - flagged opp ' + opp.Id);
            }
        }
    }

    public static void deAllocateAccountRevenue(Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap){
        System.debug('deAllocateAccountRevenue START');
        // 1. Identify opportunities whose Revenue_Allocated__c flipped Allocated -> Not Allocated
        List<Opportunity> deAllocatedOpps = new List<Opportunity>();
        Set<Id> deAllocatedOppIds = new Set<Id>();
        for (Opportunity opp : oldMap.values()){
            Opportunity newOpp = newMap.get(opp.Id);
            if (opp.Revenue_Allocated__c == 'Allocated' && newOpp.Revenue_Allocated__c == 'Not Allocated'){
                // Reverse using the OLD (pre-update) record. The allocation added the opp's
                // value/company/revenue-type/period AS THEY WERE WHEN ALLOCATED. The same update
                // that flips Allocated -> Not Allocated often also overwrites finalValue__c /
                // companyId__c / Revenue_Type__c / VisitDate__c (integration re-sync). Reversing
                // the NEW values strands the original contribution in ATR and inflates it.
                deAllocatedOpps.add(opp);
                deAllocatedOppIds.add(opp.Id);
            }
        }
        if (deAllocatedOpps.isEmpty()) return;

        // 2. Re-query each de-allocated opp with line items so we can apply the
        //    Type-X exclusion math symmetrically with AllocateAccountRevenueBatch.
        //    Bounded by the de-allocation event size, which is rare in production.
        Map<Id, Opportunity> oppsWithLines = new Map<Id, Opportunity>([
            SELECT Id, finalValue__c, VisitDate__c, Revenue_Type__c, companyId__c,
                   Doctor__c, Branch__c, Company__c, Opportunity_Line_Items_Count__c,
                   (SELECT Id, final_Value__c, Quantity, Product2Id, Product2.Product_Type__c
                    FROM OpportunityLineItems)
            FROM Opportunity WHERE Id IN :deAllocatedOppIds
        ]);

        Set<String> excludedCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        System.debug('deAllocateAccountRevenue excludedCodes: ' + excludedCodes);

        // 3. Collect the accounts/years/months we need to load ATR records for
        Set<Id> accountIds = new Set<Id>();
        Set<Integer> years = new Set<Integer>();
        Set<Integer> months = new Set<Integer>();
        for (Opportunity opp : deAllocatedOpps){
            if (opp.finalValue__c == null || opp.VisitDate__c == null) continue;
            years.add(opp.VisitDate__c.year());
            months.add(opp.VisitDate__c.month());
            if (opp.Doctor__c  != null) accountIds.add(opp.Doctor__c);
            if (opp.Branch__c  != null) accountIds.add(opp.Branch__c);
            if (opp.Company__c != null) accountIds.add(opp.Company__c);
        }

        // 4. Load monthly ATR rows for those keys
        List<AccountTargetRevenue__c> allAtrs = [
            SELECT Id, Name, Account__c, Year__c, Month__c,
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   AlBorgNumberofVisits__c, AlMokhtabarNumberofVisits__c, AlBorgscanNumberofVisits__c,
                   AlBorgNumberofTests__c, AlMokhtabarNumberofTests__c, AlBorgscanNumberofTests__c,
                   Walkin_Revenue__c, Corporate_Revenue__c,
                   TotalWalkInVisits__c, TotalWalkInTests__c, TotalCorporateVisits__c, TotalCorporateTests__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c,
                   AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c,
                   AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c,
                   AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c,
                   AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c,
                   AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c,
                   Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c
            FROM AccountTargetRevenue__c
            WHERE Type__c = 'Month'
              AND Year__c  IN :years
              AND Month__c IN :months
              AND Account__c IN :accountIds
        ];
        Map<String, AccountTargetRevenue__c> atrMap = new Map<String, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c atr : allAtrs){
            String key = String.valueOf(atr.Year__c) + '_' + String.valueOf(atr.Month__c) + '_' + atr.Account__c;
            atrMap.put(key, atr);
        }

        // 5. Subtract allowedRevenue and allowedTests (Type-3-aware) from each matching ATR
        Map<Id, AccountTargetRevenue__c> modifiedAtrs = new Map<Id, AccountTargetRevenue__c>();
        for (Opportunity opp : deAllocatedOpps){
            if (opp.finalValue__c == null || opp.VisitDate__c == null) continue;

            // Compute allowedRevenue and allowedTests using the re-queried line items
            Opportunity withLines = oppsWithLines.get(opp.Id);
            Decimal excludedSum = 0;
            Decimal allowedTests = 0;
            if (withLines != null && withLines.OpportunityLineItems != null) {
                for (OpportunityLineItem oli : withLines.OpportunityLineItems) {
                    String code = (oli.Product2 == null) ? null : oli.Product2.Product_Type__c;
                    if (code != null && excludedCodes.contains(code)) {
                        excludedSum += (oli.final_Value__c == null) ? 0 : oli.final_Value__c;
                    } else {
                        allowedTests += (oli.Quantity == null) ? 0 : oli.Quantity;
                    }
                }
            }
            Decimal allowedRevenue = opp.finalValue__c - excludedSum;
            if (allowedRevenue < 0) allowedRevenue = 0;  // never subtract negative revenue
            if (allowedTests   < 0) allowedTests   = 0;  // never subtract negative test counts

            Integer visitYear  = opp.VisitDate__c.year();
            Integer visitMonth = opp.VisitDate__c.month();

            List<String> keysToCheck = new List<String>();
            if (opp.Doctor__c  != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Doctor__c);
            if (opp.Branch__c  != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Branch__c);
            if (opp.Company__c != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Company__c);

            for (String key : keysToCheck){
                if (!atrMap.containsKey(key)) continue;
                AccountTargetRevenue__c atr = atrMap.get(key);

                // Revenue-type subtotals
                if (opp.Revenue_Type__c != null) {
                    if (opp.Revenue_Type__c == 'Walk-in' && atr.Walkin_Revenue__c != null) {
                        atr.Walkin_Revenue__c -= allowedRevenue;
                        if (atr.TotalWalkInVisits__c != null) atr.TotalWalkInVisits__c -= 1;
                        if (atr.TotalWalkInTests__c  != null) atr.TotalWalkInTests__c  -= allowedTests;
                    }
                    if (opp.Revenue_Type__c == 'Corp' && atr.Corporate_Revenue__c != null) {
                        atr.Corporate_Revenue__c -= allowedRevenue;
                        if (atr.TotalCorporateVisits__c != null) atr.TotalCorporateVisits__c -= 1;
                        if (atr.TotalCorporateTests__c  != null) atr.TotalCorporateTests__c  -= allowedTests;
                    }
                }

                // Company-specific subtotals
                if (opp.companyId__c != null){
                    if (opp.companyId__c == '10'){
                        if (atr.AlMokhtabar_Revenue__c       != null) atr.AlMokhtabar_Revenue__c       -= allowedRevenue;
                        if (atr.AlMokhtabarNumberofvisits__c != null) atr.AlMokhtabarNumberofvisits__c -= 1;
                        if (atr.AlMokhtabarNumberofTests__c  != null) atr.AlMokhtabarNumberofTests__c  -= allowedTests;
                        if (opp.Revenue_Type__c == 'Walk-in'){
                            if (atr.AlMokhtabarWalkInRevenue__c != null) atr.AlMokhtabarWalkInRevenue__c -= allowedRevenue;
                            if (atr.AlMokhtabarWalkInVisits__c  != null) atr.AlMokhtabarWalkInVisits__c  -= 1;
                            if (atr.AlMokhtabarWalkInTests__c   != null) atr.AlMokhtabarWalkInTests__c   -= allowedTests;
                        }
                        if (opp.Revenue_Type__c == 'Corp'){
                            if (atr.AlMokhtabarCorporateRevenue__c != null) atr.AlMokhtabarCorporateRevenue__c -= allowedRevenue;
                            if (atr.AlMokhtabarCorporateVisits__c  != null) atr.AlMokhtabarCorporateVisits__c  -= 1;
                            if (atr.AlMokhtabarCorporateTests__c   != null) atr.AlMokhtabarCorporateTests__c   -= allowedTests;
                        }
                    } else if (opp.companyId__c == '15'){
                        if (atr.AlBorg_Revenue__c       != null) atr.AlBorg_Revenue__c       -= allowedRevenue;
                        if (atr.AlBorgNumberofVisits__c != null) atr.AlBorgNumberofVisits__c -= 1;
                        if (atr.AlBorgNumberofTests__c  != null) atr.AlBorgNumberofTests__c  -= allowedTests;
                        if (opp.Revenue_Type__c == 'Walk-in'){
                            if (atr.AlBorgWalkInRevenue__c != null) atr.AlBorgWalkInRevenue__c -= allowedRevenue;
                            if (atr.AlBorgWalkInVisits__c  != null) atr.AlBorgWalkInVisits__c  -= 1;
                            if (atr.AlBorgWalkInTests__c   != null) atr.AlBorgWalkInTests__c   -= allowedTests;
                        }
                        if (opp.Revenue_Type__c == 'Corp'){
                            if (atr.AlBorgCorporateRevenue__c != null) atr.AlBorgCorporateRevenue__c -= allowedRevenue;
                            if (atr.AlBorgCorporateVisits__c  != null) atr.AlBorgCorporateVisits__c  -= 1;
                            if (atr.AlBorgCorporateTests__c   != null) atr.AlBorgCorporateTests__c   -= allowedTests;
                        }
                    } else if (opp.companyId__c == '20'){
                        if (atr.AlBorgscan_Revenue__c       != null) atr.AlBorgscan_Revenue__c       -= allowedRevenue;
                        if (atr.AlBorgscanNumberofVisits__c != null) atr.AlBorgscanNumberofVisits__c -= 1;
                        if (atr.AlBorgscanNumberofTests__c  != null) atr.AlBorgscanNumberofTests__c  -= allowedTests;
                        if (opp.Revenue_Type__c == 'Walk-in'){
                            if (atr.AlBorgScanWalkInRevenue__c != null) atr.AlBorgScanWalkInRevenue__c -= allowedRevenue;
                            if (atr.AlBorgScanWalkInVisits__c  != null) atr.AlBorgScanWalkInVisits__c  -= 1;
                            if (atr.AlBorgScanWalkInTests__c   != null) atr.AlBorgScanWalkInTests__c   -= allowedTests;
                        }
                        if (opp.Revenue_Type__c == 'Corp'){
                            if (atr.AlBorgScanCorporateRevenue__c != null) atr.AlBorgScanCorporateRevenue__c -= allowedRevenue;
                            if (atr.AlBorgScanCorporateVisits__c  != null) atr.AlBorgScanCorporateVisits__c  -= 1;
                            if (atr.AlBorgScanCorporateTests__c   != null) atr.AlBorgScanCorporateTests__c   -= allowedTests;
                        }
                    }
                }

                // Totals
                if (atr.Total_Revenue__c    != null) atr.Total_Revenue__c    -= allowedRevenue;
                if (atr.Number_of_Visits__c != null) atr.Number_of_Visits__c -= 1;
                if (atr.Number_of_Tests__c  != null) atr.Number_of_Tests__c  -= allowedTests;

                modifiedAtrs.put(atr.Id, atr);
            }
        }

        // 6. Persist with partial-fail handling (unchanged behaviour)
        if (!modifiedAtrs.isEmpty()) {
            List<AccountTargetRevenue__c> toUpdate = modifiedAtrs.values();
            System.debug('Updating ' + toUpdate.size() + ' AccountTargetRevenue__c records.');
            Database.SaveResult[] results = Database.update(toUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug(LoggingLevel.ERROR, 'Failed to update AccountTargetRevenue__c Id: ' + toUpdate[i].Id + ', Error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public static void deAllocateAssignedUserRevenue(Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap){
        // Get opps that Assigned_User_Revenue_Allocation__c turned from 'Allocated' to 'Not Allocated'
        List<Opportunity> deAllocatedOpps = new List<Opportunity>();
        for (Opportunity opp : oldMap.values()){
            Opportunity newOpp = newMap.get(opp.Id);
            if (opp.Assigned_User_Revenue_Allocation__c == 'Allocated' && newOpp.Assigned_User_Revenue_Allocation__c == 'Not Allocated'){
                // Reverse using the OLD (pre-update) record — same invariant as deAllocateAccountRevenue.
                // This method subtracts the opp's IN-MEMORY finalValue__c / Revenue_Type__c / companyId__c /
                // account lookups; if the same update that flips Allocated -> Not Allocated also re-syncs
                // those (integration), reversing the NEW values strands the original contribution in the
                // AssignedUserTargetRevenue__c totals.
                deAllocatedOpps.add(opp);
            }
        }
        if (deAllocatedOpps.isEmpty()) return;
        
        Set<Id> accountIds = new Set<Id>();
        Set<Integer> years = new Set<Integer>();
        Set<Integer> months = new Set<Integer>();
        
        for (Opportunity opp : deAllocatedOpps){
            if (opp.finalValue__c == null || opp.VisitDate__c == null) continue;
            
            Integer visitYear = opp.VisitDate__c.year();
            Integer visitMonth = opp.VisitDate__c.month();
            years.add(visitYear);
            months.add(visitMonth);
            
            if (opp.Doctor__c != null) accountIds.add(opp.Doctor__c);
            if (opp.Branch__c != null) accountIds.add(opp.Branch__c);
            if (opp.Company__c != null) accountIds.add(opp.Company__c);
        }
        // Get Assigned Users for these accounts
        List<Assigned_User__c> assignedUserList = [SELECT Id , Account__c , Type__c FROM Assigned_User__c WHERE Account__c IN :accountIds];
        
        Set<Id> assignedUserIds = new Set<Id>();
        Map<Id,List<Assigned_User__c>> assignedUserToAccount = new Map<Id,List<Assigned_User__c>>();
        
        for(Assigned_User__c au : assignedUserList){
            assignedUserIds.add(au.Id);
            if(!assignedUserToAccount.containsKey(au.Account__c)){
                assignedUserToAccount.put(au.Account__c, new List<Assigned_User__c>());
            }
            assignedUserToAccount.get(au.Account__c).add(au);
        }
        Map<Id, Integer> assignedUserSalesRepCount = new Map<Id, Integer>();
        for(Id account : assignedUserToAccount.keySet()){
            assignedUserSalesRepCount.put(account, 0);
            for(Assigned_User__c au : assignedUserToAccount.get(account)){
                if(au.Type__c == 'Sales Rep' || au.Type__c == 'Territory Manager'){
                    assignedUserSalesRepCount.put(account, assignedUserSalesRepCount.get(account)+1);
                }
            }
        }
        
        List<AssignedUserTargetRevenue__c> allAtrs = [SELECT Id, Name, Assigned_User__r.Account__c, Assigned_User__r.Type__c, Year__c, Month__c,
            AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
            AlBorgNumberofVisits__c, AlMokhtabarNumberofVisits__c, AlBorgscanNumberofVisits__c,
            AlBorgNumberofTests__c, AlMokhtabarNumberofTests__c, AlBorgscanNumberofTests__c,
            Walkin_Revenue__c, Corporate_Revenue__c,
            TotalWalkInVisits__c, TotalWalkInTests__c, TotalCorporateVisits__c, TotalCorporateTests__c,
            AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c,
            AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c,
            AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c,
            AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c,
            AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c,
            AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c,
            Total_Revenue_Calculated__c, NumberofVisits__c, NumberofTests__c
            FROM AssignedUserTargetRevenue__c
            WHERE Type__c='Month'
            AND Year__c IN :years
            AND Month__c IN :months
            AND Assigned_User__r.Account__c IN :accountIds
        ];
        
        // Year_Month_Account -> AssignedUserTargetRevenue__c
        Map<String, AssignedUserTargetRevenue__c> atrMap = new Map<String, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c atr : allAtrs){
            String accId = (atr.Assigned_User__r != null) ? String.valueOf(atr.Assigned_User__r.Account__c) : null;
            if (accId == null) continue;
            String key = String.valueOf(atr.Year__c) + '_' + String.valueOf(atr.Month__c) + '_' + accId;
            atrMap.put(key, atr);
        }
        
        // Map of modified ATRs (Id -> ATR) to ensure unique update and cumulative changes
        Map<Id, AssignedUserTargetRevenue__c> modifiedAtrs = new Map<Id, AssignedUserTargetRevenue__c>();
        
        for (Opportunity opp : deAllocatedOpps){
            if (opp.finalValue__c == null || opp.VisitDate__c == null) continue;
            
            Integer visitYear = opp.VisitDate__c.year();
            Integer visitMonth = opp.VisitDate__c.month();
            
            List<String> keysToCheck = new List<String>();
            if (opp.Doctor__c != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Doctor__c);
            if (opp.Branch__c != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Branch__c);
            if (opp.Company__c != null) keysToCheck.add(String.valueOf(visitYear) + '_' + String.valueOf(visitMonth) + '_' + opp.Company__c);
            
            for (String key : keysToCheck){
                if (!atrMap.containsKey(key)) continue;
                AssignedUserTargetRevenue__c atr = atrMap.get(key);
                
                Decimal count = 1 ;
                if(atr.Assigned_User__r != null && atr.Assigned_User__r.Type__c == 'Territory Manager'){
                    if (atr.Assigned_User__r.Account__c != null)
                        count = assignedUserSalesRepCount.get(atr.Assigned_User__r.Account__c);
                    if(count == 0 || count == null){
                        count = 1 ;
                    }
                }
                
                Decimal oppFinalValue = opp.finalValue__c / count;
                Decimal  opportunityLineItemsCount = null;
                if (opp.Opportunity_Line_Items_Count__c != null)
                    opportunityLineItemsCount =  opp.Opportunity_Line_Items_Count__c / count;
                
                // revenue type totals
                if (opp.Revenue_Type__c != null) {
                    if (opp.Revenue_Type__c == 'Walk-in' && atr.Walkin_Revenue__c != null) {
                        atr.Walkin_Revenue__c -= oppFinalValue;
                        if (atr.TotalWalkInVisits__c != null) atr.TotalWalkInVisits__c -= 1;
                        if (atr.TotalWalkInTests__c != null && opportunityLineItemsCount != null)
                            atr.TotalWalkInTests__c -= opportunityLineItemsCount;
                    }
                    if (opp.Revenue_Type__c == 'Corp' && atr.Corporate_Revenue__c != null) {
                        atr.Corporate_Revenue__c -= oppFinalValue;
                        if (atr.TotalCorporateVisits__c != null) atr.TotalCorporateVisits__c -= 1;
                        if (atr.TotalCorporateTests__c != null && opportunityLineItemsCount != null)
                            atr.TotalCorporateTests__c -= opportunityLineItemsCount;
                    }
                }
                
                // company-specific
                if (opp.companyId__c != null) {
                    if (opp.companyId__c == '10') {
                        if (atr.AlMokhtabar_Revenue__c != null) atr.AlMokhtabar_Revenue__c -= oppFinalValue;
                        if (atr.AlMokhtabarNumberofVisits__c != null) atr.AlMokhtabarNumberofVisits__c -= 1;
                        if (atr.AlMokhtabarNumberofTests__c != null && opportunityLineItemsCount != null)
                            atr.AlMokhtabarNumberofTests__c -= opportunityLineItemsCount;
                        if (opp.Revenue_Type__c == 'Walk-in') {
                            if (atr.AlMokhtabarWalkInRevenue__c != null) atr.AlMokhtabarWalkInRevenue__c -= oppFinalValue;
                            if (atr.AlMokhtabarWalkInVisits__c != null) atr.AlMokhtabarWalkInVisits__c -= 1;
                            if (atr.AlMokhtabarWalkInTests__c != null && opportunityLineItemsCount != null)
                                atr.AlMokhtabarWalkInTests__c -= opportunityLineItemsCount;
                        }
                        if (opp.Revenue_Type__c == 'Corp') {
                            if (atr.AlMokhtabarCorporateRevenue__c != null) atr.AlMokhtabarCorporateRevenue__c -= oppFinalValue;
                            if (atr.AlMokhtabarCorporateVisits__c != null) atr.AlMokhtabarCorporateVisits__c -= 1;
                            if (atr.AlMokhtabarCorporateTests__c != null && opportunityLineItemsCount != null)
                                atr.AlMokhtabarCorporateTests__c -= opportunityLineItemsCount;
                        }
                    } else if (opp.companyId__c == '15') {
                        if (atr.AlBorg_Revenue__c != null) atr.AlBorg_Revenue__c -= oppFinalValue;
                        if (atr.AlBorgNumberofVisits__c != null) atr.AlBorgNumberofVisits__c -= 1;
                        if (atr.AlBorgNumberofTests__c != null && opportunityLineItemsCount != null)
                            atr.AlBorgNumberofTests__c -= opportunityLineItemsCount;
                        if (opp.Revenue_Type__c == 'Walk-in') {
                            if (atr.AlBorgWalkInRevenue__c != null) atr.AlBorgWalkInRevenue__c -= oppFinalValue;
                            if (atr.AlBorgWalkInVisits__c != null) atr.AlBorgWalkInVisits__c -= 1;
                            if (atr.AlBorgWalkInTests__c != null && opportunityLineItemsCount != null)
                                atr.AlBorgWalkInTests__c -= opportunityLineItemsCount;
                        }
                        if (opp.Revenue_Type__c == 'Corp') {
                            if (atr.AlBorgCorporateRevenue__c != null) atr.AlBorgCorporateRevenue__c -= oppFinalValue;
                            if (atr.AlBorgCorporateVisits__c != null) atr.AlBorgCorporateVisits__c -= 1;
                            if (atr.AlBorgCorporateTests__c != null && opportunityLineItemsCount != null)
                                atr.AlBorgCorporateTests__c -= opportunityLineItemsCount;
                        }
                    } else if (opp.companyId__c == '20') {
                        if (atr.AlBorgscan_Revenue__c != null) atr.AlBorgscan_Revenue__c -= oppFinalValue;
                        if (atr.AlBorgscanNumberofVisits__c != null) atr.AlBorgscanNumberofVisits__c -= 1;
                        if (atr.AlBorgscanNumberofTests__c != null && opportunityLineItemsCount != null)
                            atr.AlBorgscanNumberofTests__c -= opportunityLineItemsCount;
                        if (opp.Revenue_Type__c == 'Walk-in') {
                            if (atr.AlBorgScanWalkInRevenue__c != null) atr.AlBorgScanWalkInRevenue__c -= oppFinalValue;
                            if (atr.AlBorgScanWalkInVisits__c != null) atr.AlBorgScanWalkInVisits__c -= 1;
                            if (atr.AlBorgScanWalkInTests__c != null && opportunityLineItemsCount != null)
                                atr.AlBorgScanWalkInTests__c -= opportunityLineItemsCount;
                        }
                        if (opp.Revenue_Type__c == 'Corp') {
                            if (atr.AlBorgScanCorporateRevenue__c != null) atr.AlBorgScanCorporateRevenue__c -= oppFinalValue;
                            if (atr.AlBorgScanCorporateVisits__c != null) atr.AlBorgScanCorporateVisits__c -= 1;
                            if (atr.AlBorgScanCorporateTests__c != null && opportunityLineItemsCount != null)
                                atr.AlBorgScanCorporateTests__c -= opportunityLineItemsCount;
                        }
                    }
                }
                
                // totals
                if (atr.Total_Revenue_Calculated__c != null) atr.Total_Revenue_Calculated__c -= oppFinalValue;
                if (atr.NumberofVisits__c != null) atr.NumberofVisits__c -= 1;
                if (atr.NumberofTests__c != null && opportunityLineItemsCount != null)
                    atr.NumberofTests__c -= opportunityLineItemsCount;
                
                modifiedAtrs.put(atr.Id, atr);
            }
        }
        
        if (!modifiedAtrs.isEmpty()){
            List<AssignedUserTargetRevenue__c> toUpdate = modifiedAtrs.values();
            System.debug('Updating ' + toUpdate.size() + ' AssignedUserTargetRevenue__c records.');
            Database.SaveResult[] results = Database.update(toUpdate, false);
            for (Integer i = 0; i < results.size(); i++){
                if (!results[i].isSuccess()){
                    for (Database.Error err : results[i].getErrors()){
                        System.debug('Failed to update AssignedUserTargetRevenue__c Id: ' + toUpdate[i].Id + ', Error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public static void deAllocateProductTargetRevenue(Map<Id, Opportunity> oldMap, Map<Id, Opportunity> newMap){
        // Get opps that Revenue_Allocated__c turned from 'Allocated' to 'Not Allocated'
        List<Opportunity> deAllocatedOpps = new List<Opportunity>();
        for (Opportunity opp : oldMap.values()){
            Opportunity newOpp = newMap.get(opp.Id);
            if (opp.Revenue_Allocated__c == 'Allocated' && newOpp.Revenue_Allocated__c == 'Not Allocated'){
                // Unlike deAllocateAccountRevenue / deAllocateAssignedUserRevenue, this method uses only
                // the opp Id below and re-queries the OpportunityLineItems for the reversal amounts, so
                // the old-vs-new record choice here is immaterial (both carry the same Id).
                deAllocatedOpps.add(newOpp);
            }
        }
        if (deAllocatedOpps.isEmpty()) return;
        System.debug('deAllocateProductTargetRevenue of: ' + deAllocatedOpps);
        
        // Collect opportunity ids
        Set<Id> oppIds = new Set<Id>();
        for (Opportunity o : deAllocatedOpps) oppIds.add(o.Id);
        
        // Find previously allocated line items for these opportunities
        List<OpportunityLineItem> lineItems = [
            SELECT Id, Product2Id, final_Value__c, Allocation_Status__c,
                   Product2.Product_Type__c,
                   Opportunity.VisitDate__c, Opportunity.Revenue_Type__c, Opportunity.companyId__c
            FROM OpportunityLineItem
            WHERE OpportunityId IN :oppIds AND Allocation_Status__c IN ('Allocated', 'Excluded')
        ];
        
        if (lineItems.isEmpty()) return;
        System.debug('Found ' + lineItems.size() + ' allocated line items for de-allocation.');
        // Group line items by product/year/month
        Set<Id> productIds = new Set<Id>();
        Set<Decimal> years = new Set<Decimal>();
        Set<Decimal> months = new Set<Decimal>();
        Map<String, List<OpportunityLineItem>> itemsByKey = new Map<String, List<OpportunityLineItem>>();
        
        for (OpportunityLineItem li : lineItems) {
            if (li == null || li.Product2Id == null || li.Opportunity == null || li.Opportunity.VisitDate__c == null) continue;
            Id pid = li.Product2Id;
            Decimal y = li.Opportunity.VisitDate__c.year();
            Decimal m = li.Opportunity.VisitDate__c.month();
            String key = String.valueOf(pid) + '_' + String.valueOf(y) + '_' + String.valueOf(m);
            if (!itemsByKey.containsKey(key)) itemsByKey.put(key, new List<OpportunityLineItem>());
            itemsByKey.get(key).add(li);
            productIds.add(pid);
            years.add(y);
            months.add(m);
        }
        
        if (productIds.isEmpty()) return;
        
        // Load parent year records and their month children (faster than querying months directly)
        List<Product_Target_Revenue__c> parentYears = [
            SELECT Id, Product__c, Year__c, Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c,
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   (SELECT Id, Product__c, Year__c, Month__c, Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c,
                           AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c, Current_Year_Revenue__c
                    FROM Product_Target_Revenues__r)
            FROM Product_Target_Revenue__c
            WHERE Product__c IN :productIds AND Year__c IN :years AND Type__c = 'Year'
        ];
        
        Map<String, Product_Target_Revenue__c> ptrMap = new Map<String, Product_Target_Revenue__c>();
        Map<Id, Product_Target_Revenue__c> parentYearMap = new Map<Id, Product_Target_Revenue__c>();
        for (Product_Target_Revenue__c py : parentYears) {
            parentYearMap.put(py.Id, py);
            if (py.Product_Target_Revenues__r != null) {
                for (Product_Target_Revenue__c child : py.Product_Target_Revenues__r) {
                    String key = String.valueOf(child.Product__c) + '_' + String.valueOf(child.Year__c) + '_' + String.valueOf(child.Month__c);
                    ptrMap.put(key, child);
                }
            }
        }
        System.debug('Loaded ' + parentYearMap.size() + ' parent year PTRs and ' + ptrMap.size() + ' month PTRs for de-allocation.');
        
        List<Product_Target_Revenue__c> toUpdateMonth = new List<Product_Target_Revenue__c>();

        Map<Id, Product_Target_Revenue__c> toUpdateParent = new Map<Id, Product_Target_Revenue__c>();

        // Exclusion pre-pass: flip excluded OLIs back to 'Not Allocated' for symmetry
        // with the allocation flip. The keyed loop below short-circuits when ptr is
        // null, which would otherwise leave excluded OLIs stuck at 'Allocated'
        // (their products never had a PTR record created during allocation).
        Set<String> excludedCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.PRODUCT);
        for (OpportunityLineItem li : lineItems) {
            String code = (li.Product2 == null) ? null : li.Product2.Product_Type__c;
            if (code != null && excludedCodes.contains(code)) {
                li.Allocation_Status__c = 'Not Allocated';
            }
        }

        // Reverse allocations: subtract line item values from month ptr and parent year ptr
        for (String key : itemsByKey.keySet()) {
            Product_Target_Revenue__c ptr = ptrMap.get(key);
            if (ptr == null) continue;
            Id parentId = ptr.Current_Year_Revenue__c;
            Product_Target_Revenue__c parent = parentYearMap.get(parentId);

            for (OpportunityLineItem li : itemsByKey.get(key)) {
                String code = (li.Product2 == null) ? null : li.Product2.Product_Type__c;
                if (code != null && excludedCodes.contains(code)) {
                    // Already flipped in the pre-pass; skip PTR math for excluded items.
                    continue;
                }

                Decimal itemPrice = li.final_Value__c == null ? 0 : li.final_Value__c;
                // ensure non-null before subtracting
                if (ptr.Revenue__c == null) ptr.Revenue__c = 0;
                if (ptr.Walkin_Revenue__c == null) ptr.Walkin_Revenue__c = 0;
                if (ptr.Corporate_Revenue__c == null) ptr.Corporate_Revenue__c = 0;
                if (ptr.AlBorg_Revenue__c == null) ptr.AlBorg_Revenue__c = 0;
                if (ptr.AlMokhtabar_Revenue__c == null) ptr.AlMokhtabar_Revenue__c = 0;
                if (ptr.AlBorgscan_Revenue__c == null) ptr.AlBorgscan_Revenue__c = 0;
                
                if (parent != null) {
                    if (parent.Revenue__c == null) parent.Revenue__c = 0;
                    if (parent.Walkin_Revenue__c == null) parent.Walkin_Revenue__c = 0;
                    if (parent.Corporate_Revenue__c == null) parent.Corporate_Revenue__c = 0;
                    if (parent.AlBorg_Revenue__c == null) parent.AlBorg_Revenue__c = 0;
                    if (parent.AlMokhtabar_Revenue__c == null) parent.AlMokhtabar_Revenue__c = 0;
                    if (parent.AlBorgscan_Revenue__c == null) parent.AlBorgscan_Revenue__c = 0;
                }
                
                // Walk-in / Corporate
                if (li.Opportunity != null && li.Opportunity.Revenue_Type__c != null) {
                    if (li.Opportunity.Revenue_Type__c == 'Walk-in') {
                        ptr.Walkin_Revenue__c -= itemPrice;
                        if (parent != null) parent.Walkin_Revenue__c -= itemPrice;
                    } else {
                        ptr.Corporate_Revenue__c -= itemPrice;
                        if (parent != null) parent.Corporate_Revenue__c -= itemPrice;
                    }
                }
                
                // company-specific
                String companyId = (li.Opportunity != null) ? li.Opportunity.companyId__c : null;
                if (companyId == '15') {
                    ptr.AlBorg_Revenue__c -= itemPrice;
                    if (parent != null) parent.AlBorg_Revenue__c -= itemPrice;
                } else if (companyId == '10') {
                    ptr.AlMokhtabar_Revenue__c -= itemPrice;
                    if (parent != null) parent.AlMokhtabar_Revenue__c -= itemPrice;
                } else if (companyId == '20') {
                    ptr.AlBorgscan_Revenue__c -= itemPrice;
                    if (parent != null) parent.AlBorgscan_Revenue__c -= itemPrice;
                }
                
                // decrease total revenue
                ptr.Revenue__c -= itemPrice;
                if (parent != null) parent.Revenue__c -= itemPrice;
                
                // mark line item as not allocated
                li.Allocation_Status__c = 'Not Allocated';
            }
            
            toUpdateMonth.add(ptr);
            if (parent != null) toUpdateParent.put(parent.Id, parent);
        }
        System.debug('deAllocateProductTargetRevenue - toUpdateMonth: ' + toUpdateMonth.size() + ', unique parents: ' + toUpdateParent.size());
        
        // Persist changes with partial-fail handling
        if (!toUpdateMonth.isEmpty()) {
            Database.SaveResult[] res = Database.update(toUpdateMonth, false);
            for (Integer i = 0; i < res.size(); i++) {
                if (!res[i].isSuccess()) {
                    for (Database.Error err : res[i].getErrors()) System.debug('Error updating month PTR: ' + err.getMessage());
                }
            }
        }
        
        if (!toUpdateParent.isEmpty()) {
            List<Product_Target_Revenue__c> parentList = toUpdateParent.values();
            Database.SaveResult[] pres = Database.update(parentList, false);
            for (Integer i = 0; i < pres.size(); i++) {
                if (!pres[i].isSuccess()) {
                    for (Database.Error err : pres[i].getErrors()) System.debug(LoggingLevel.ERROR, 'Error updating parent PTR Id ' + parentList[i].Id + ': ' + err.getMessage());
                }
            }
        }
        
        // update line items statuses
        if (!lineItems.isEmpty()) {
            Database.SaveResult[] liRes = Database.update(lineItems, false);
            for (Integer i = 0; i < liRes.size(); i++) {
                if (!liRes[i].isSuccess()) {
                    for (Database.Error err : liRes[i].getErrors()) System.debug('Error updating line item: ' + err.getMessage());
                }
            }
        }
    }
}