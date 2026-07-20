public class AccountTargetRevenueHelper {
    
    // MAX_LEVELS caps the Account hierarchy walk in handleRollupCorporateAccount.
    // cachedTargetSetting + targetSettingLoaded back the single-transaction cache
    // used by handleTargetTotalChange.
    private static final Integer MAX_LEVELS = 5;
    private static TargetSetting__c cachedTargetSetting;
    private static Boolean targetSettingLoaded = false;
    
    public static void RollUpToYear(List<AccountTargetRevenue__c> newList, Map<Id, AccountTargetRevenue__c> oldMap) {
        
        Set<Id> AtrIDs = new Set<Id>();
        
        for(AccountTargetRevenue__c atr:newList){
            if(atr.type__c=='Month'){
                AtrIDs.add(atr.Yearly_Account_Revenue__c);
            }
        }
        
        
        if(AtrIDs.size()>0){
            LREngine.Context ctx = buildYearlyRollupContext();
            
            Sobject[] masters = LREngine.rollUp(ctx,AtrIDs);
            try {
                AccountTargetRevenueBypass.skipRollup = true;
                update masters;
            } finally {
                AccountTargetRevenueBypass.skipRollup = false;
            }
        }
        
        
        
    }
    
    /**
     * Builds the LREngine.Context used for Month -> Year aggregation on
     * AccountTargetRevenue__c via the Yearly_Account_Revenue__c self-lookup. Shared
     * by RollUpToYear and the Phase-2 ancestor Year reaggregation inside
     * handleRollupCorporateAccount so both paths stay in sync when fields are added.
     */
    private static LREngine.Context buildYearlyRollupContext() {
        LREngine.Context ctx = new LREngine.Context( AccountTargetRevenue__c.SobjectType, // parent object
        AccountTargetRevenue__c.SobjectType,  // child object
        Schema.SObjectType.AccountTargetRevenue__c.fields.Yearly_Account_Revenue__c // relationship field name
            );
        
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.Walkin_Revenue__c ,
        Schema.SObjectType.AccountTargetRevenue__c.fields.Walkin_Revenue__c ,
        LREngine.RollupOperation.SUM
            ));
        
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.Corporate_Revenue__c ,
        Schema.SObjectType.AccountTargetRevenue__c.fields.Corporate_Revenue__c ,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorg_Revenue__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Revenue__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Revenue__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabar_Revenue__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Revenue__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Revenue__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgscan_Revenue__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Revenue__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Revenue__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for Number_of_Visits__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.Number_of_Visits__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.Number_of_Visits__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for Number_of_Tests__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.Number_of_Tests__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.Number_of_Tests__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabarNumberofvisits__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarNumberofvisits__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarNumberofvisits__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabarNumberofTests__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarNumberofTests__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarNumberofTests__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgNumberofVisits__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgNumberofVisits__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgNumberofVisits__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgNumberofTests__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgNumberofTests__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgNumberofTests__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgscanNumberofVisits__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanNumberofVisits__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanNumberofVisits__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlborgTarget__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlborgTarget__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlborgTarget__c,
        LREngine.RollupOperation.SUM
            ));
        // Add rollup for AlBorgscanNumberofTests__c
        
        ctx.add(
            
        new LREngine.RollupSummaryField(
            
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanNumberofTests__c,
        
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanNumberofTests__c,
        
        LREngine.RollupOperation.SUM
            
        ));
        
        // Add rollup for AlBorgscanTarget__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanTarget__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscanTarget__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabarTarget__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarTarget__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabarTarget__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorg_Number_of_Visits_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Number_of_Visits_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Number_of_Visits_Target__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgscan_Number_of_Visits_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Number_of_Visits_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Number_of_Visits_Target__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabar_Number_of_visits_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Number_of_visits_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Number_of_visits_Target__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorg_Number_of_Tests_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Number_of_Tests_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorg_Number_of_Tests_Target__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlBorgscan_Number_of_Tests_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Number_of_Tests_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlBorgscan_Number_of_Tests_Target__c,
        LREngine.RollupOperation.SUM
            ));
        
        // Add rollup for AlMokhtabar_Number_of_Tests_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Number_of_Tests_Target__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.AlMokhtabar_Number_of_Tests_Target__c,
        LREngine.RollupOperation.SUM
            ));
        // Add rollup for AlMokhtabar_Number_of_Tests_Target__c
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.WalkinTarget__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.WalkinTarget__c,
        LREngine.RollupOperation.SUM
            ));
        
        ctx.add(
            new LREngine.RollupSummaryField(
            Schema.SObjectType.AccountTargetRevenue__c.fields.CorporateTarget__c,
        Schema.SObjectType.AccountTargetRevenue__c.fields.CorporateTarget__c,
        LREngine.RollupOperation.SUM
            ));
        
        return ctx;
    }
    
    /* public static void handleRevenueAllocation(List<AccountTargetRevenue__c> newList, Map<Id, AccountTargetRevenue__c> oldMap) {
        Set<Id> accountIds = new Set<Id>();
        
        for (AccountTargetRevenue__c atr : newList) {
            AccountTargetRevenue__c old = oldMap.get(atr.Id);
            if (atr.Total_Revenue_Calculated__c != old.Total_Revenue_Calculated__c && atr.Account__c != null && atr.Type__c=='Year') {
                accountIds.add(atr.Account__c);
            }
        }
        if (accountIds.isEmpty()) return;
        
        // Get all Assigned Users linked to the same Accounts
        List<Assigned_User__c> assignedUsers = [
        SELECT Id, User__c, Type__c, Allocated_Amount__c, Is_Also_Regional_Manager__c, Account__c
        FROM Assigned_User__c
        WHERE Account__c IN :accountIds
        ];
        
        // Get ATRs with Account info for Handling %
        Map<Id, AccountTargetRevenue__c> accountIdToATR = new Map<Id, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c atr : newList) {
            if (accountIds.contains(atr.Account__c)) {
                accountIdToATR.put(atr.Account__c, atr);
            }
        }
        
        // Get Handling Percent from Account
        Map<Id, Account> accounts = new Map<Id, Account>([
        SELECT Id, Handling_User_Percent__c, AccountType__c
        FROM Account
        WHERE Id IN :accountIds
        ]);
        
        List<Assigned_User__c> usersToUpdate = new List<Assigned_User__c>();
        
        for (Id accId : accountIds) {
            AccountTargetRevenue__c atr = accountIdToATR.get(accId);
            if (atr == null) continue;
            
            List<Assigned_User__c> relatedUsers = new List<Assigned_User__c>();
            for (Assigned_User__c au : assignedUsers) {
                if (au.Account__c == accId) {
                    relatedUsers.add(au);
                }
            }
            
            Decimal totalRevenue = atr.Total_Revenue_Calculated__c;
            Decimal keyAmount = 0;
            Decimal handlingAmount = 0;
            Decimal remainingRevenue = totalRevenue;
            
            // Key Account Manager
            Account acc = accounts.get(accId);
            Boolean isCorporateLead = acc != null && acc.AccountType__c == 'Corporate Lead';
            
            Boolean kamAssigned = false;
            if (isCorporateLead) {
                for (Assigned_User__c au : relatedUsers) {
                    if (au.Type__c == 'Key Account Manager') {
                        au.Allocated_Amount__c = totalRevenue;
                        kamAssigned = true;
                        usersToUpdate.add(au);
                    }
                }
            }
            
            
            // Handling User
            Decimal handlingPercent = accounts.get(accId)?.Handling_User_Percent__c != null
                ? accounts.get(accId).Handling_User_Percent__c : 0;
            for (Assigned_User__c au : relatedUsers) {
                if (au.Type__c == 'Handling User') {
                    handlingAmount = totalRevenue * handlingPercent / 100;
                    au.Allocated_Amount__c = handlingAmount;
                    remainingRevenue -= handlingAmount;
                    usersToUpdate.add(au);
                }
            }
            
            // Sales Reps
            List<Assigned_User__c> salesReps = new List<Assigned_User__c>();
            for (Assigned_User__c au : relatedUsers) {
                if (au.Type__c == 'Sales Rep') {
                    salesReps.add(au);
                }
            }
            
            Decimal repAmount = salesReps.size()<=0 ? 0 : (remainingRevenue / salesReps.size());
            Map<Id, Decimal> userToRepAmount = new Map<Id, Decimal>();
            
            for (Assigned_User__c au : salesReps) {
                au.Allocated_Amount__c = repAmount;
                usersToUpdate.add(au);
                userToRepAmount.put(au.User__c, repAmount);
            }
            
            // Regional Managers
            for (Assigned_User__c au : relatedUsers) {
                if (au.Type__c == 'Regional Manager') {
                    Decimal rmAmount = 0;
                    
                    // If this RM is also a sales rep, assign only his share
                    if (userToRepAmount.containsKey(au.User__c)) {
                        rmAmount = userToRepAmount.get(au.User__c);
                    } else {
                        // Otherwise roll up all sales reps shares
                        for (Decimal amt : userToRepAmount.values()) {
                            rmAmount += amt;
                        }
                    }
                    
                    au.Allocated_Amount__c = rmAmount;
                    usersToUpdate.add(au);
                }
            }
            
        }
        
        if (!usersToUpdate.isEmpty()) {
            update usersToUpdate;
        }
    }
     */
    public static void handleRollupCorporateAccount(List<AccountTargetRevenue__c> newList, Map<Id, AccountTargetRevenue__c> oldMap){
        System.debug('handleRollupCorporateAccount: Start - newList size=' + (newList == null ? 0 : newList.size()));
        if (newList == null || newList.isEmpty()) return;
        
        // Phase 1: collect leaves + date filters from Month-type records in newList.
        // Year-type records are skipped for hierarchy propagation (plan §3 Finding A).
        Set<Id> leafAccountIds = new Set<Id>();
        Set<Decimal> years = new Set<Decimal>();
        Set<Decimal> months = new Set<Decimal>();
        for (AccountTargetRevenue__c atr : newList) {
            if (atr.Type__c != 'Month') continue;
            if (atr.Account__c != null) leafAccountIds.add(atr.Account__c);
            if (atr.Year__c != null)    years.add(atr.Year__c);
            if (atr.Month__c != null)   months.add(atr.Month__c);
        }
        if (leafAccountIds.isEmpty() || years.isEmpty() || months.isEmpty()) {
            System.debug('handleRollupCorporateAccount: no Month records or filters, exit.');
            return;
        }
        
        // Walk Account.ParentId up to MAX_LEVELS levels. Bounded loop (<=5 iterations)
        // independent of record count - this is the accepted pattern for walking
        // Account hierarchies in Apex. Builds childToParent map for Phase 1 propagation.
        Map<Id, Id> childToParent = new Map<Id, Id>();
        Set<Id> allAncestors = new Set<Id>();
        Set<Id> currentLevel = new Set<Id>(leafAccountIds);
        for (Integer level = 0; level < MAX_LEVELS; level++) {
            Map<Id, Account> accs = new Map<Id, Account>([
                SELECT Id, ParentId FROM Account WHERE Id IN :currentLevel
            ]);
            Set<Id> nextLevel = new Set<Id>();
            for (Account a : accs.values()) {
                if (a.ParentId != null) {
                    childToParent.put(a.Id, a.ParentId);
                    allAncestors.add(a.ParentId);
                    nextLevel.add(a.ParentId);
                }
            }
            if (nextLevel.isEmpty()) {
                currentLevel = nextLevel;
                break;
            }
            currentLevel = nextLevel;
        }
        // Log-and-allow: if the walk still has unexplored parents after MAX_LEVELS the
        // upper-level rollup is skipped but the save succeeds (plan §4 decision #1).
        if (!currentLevel.isEmpty()) {
            System.debug(LoggingLevel.ERROR,
            'handleRollupCorporateAccount: Account hierarchy exceeds MAX_LEVELS=' + MAX_LEVELS +
                '. Upper-level rollups skipped. Offending ancestors: ' + currentLevel);
        }
        
        if (allAncestors.isEmpty()) {
            System.debug('handleRollupCorporateAccount: no ancestors to propagate to, exit.');
            return;
        }
        
        // One SOQL covering leaves + ancestors, filtered to the relevant year/month.
        Set<Id> allAccountIds = new Set<Id>();
        allAccountIds.addAll(leafAccountIds);
        allAccountIds.addAll(allAncestors);
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Account__c, Type__c, Year__c, Month__c, Yearly_Account_Revenue__c,
                   Total_Revenue__c, Corporate_Revenue__c, Walkin_Revenue__c,
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c,
                   Number_of_Tests__c, Number_of_Visits__c,
                   AlBorgNumberofTests__c, AlBorgNumberofVisits__c,
                   AlMokhtabarNumberofTests__c, AlMokhtabarNumberofvisits__c,
                   AlBorgscanNumberofTests__c, AlBorgscanNumberofVisits__c
            FROM AccountTargetRevenue__c
            WHERE Account__c IN :allAccountIds
              AND Type__c = 'Month'
              AND Year__c IN :years
              AND Month__c IN :months
        ];
        
        Map<String, AccountTargetRevenue__c> atrByKey = new Map<String, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c a : atrs) {
            atrByKey.put(buildAtrKey(a.Account__c, a.Year__c, a.Month__c), a);
        }
        
        // Propagate per-leaf diffs up every ancestor Month ATR. modifiedParents is keyed
        // by Id so multiple leaves landing on the same ancestor accumulate into one row.
        Map<Id, AccountTargetRevenue__c> modifiedParents = new Map<Id, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c atr : newList) {
            if (atr.Type__c != 'Month') continue;
            if (atr.Account__c == null || atr.Year__c == null || atr.Month__c == null) continue;
            AccountTargetRevenue__c oldATR = (oldMap != null) ? oldMap.get(atr.Id) : null;
            Diffs d = computeDiffs(atr, oldATR);
            
            Id cursor = atr.Account__c;
            while (childToParent.containsKey(cursor)) {
                Id parentAcc = childToParent.get(cursor);
                AccountTargetRevenue__c parentAtr = atrByKey.get(buildAtrKey(parentAcc, atr.Year__c, atr.Month__c));
                if (parentAtr != null) {
                    applyDiffs(parentAtr, d);
                    modifiedParents.put(parentAtr.Id, parentAtr);
                }
                cursor = parentAcc;
            }
        }
        
        // Phase 1 DML: bypass flag prevents trigger re-entry. Partial-success DML so one
        // bad parent doesn't block the rest.
        if (!modifiedParents.isEmpty()) {
            try {
                AccountTargetRevenueBypass.skipRollup = true;
                Database.SaveResult[] results = Database.update(modifiedParents.values(), false);
                List<AccountTargetRevenue__c> parentList = modifiedParents.values();
                for (Integer i = 0; i < results.size(); i++) {
                    if (!results[i].isSuccess()) {
                        for (Database.Error err : results[i].getErrors()) {
                            System.debug(LoggingLevel.ERROR,
                            'handleRollupCorporateAccount: parent Month ATR update failed Id=' +
                                parentList[i].Id + ' : ' + err.getStatusCode() + ' - ' + err.getMessage());
                        }
                    }
                }
            } finally {
                AccountTargetRevenueBypass.skipRollup = false;
            }
        }
        
        // Phase 2: reaggregate Year ATRs for every ancestor Month ATR we just updated.
        // Without this Year parents go stale because the bypass flag suppressed the
        // trigger re-fire that would have done the rollup.
        Set<Id> yearAtrIdsToReaggregate = new Set<Id>();
        for (AccountTargetRevenue__c modified : modifiedParents.values()) {
            if (modified.Yearly_Account_Revenue__c != null) {
                yearAtrIdsToReaggregate.add(modified.Yearly_Account_Revenue__c);
            }
        }
        if (!yearAtrIdsToReaggregate.isEmpty()) {
            LREngine.Context ctx = buildYearlyRollupContext();
            SObject[] yearMasters = LREngine.rollUp(ctx, yearAtrIdsToReaggregate);
            if (yearMasters != null && !yearMasters.isEmpty()) {
                try {
                    AccountTargetRevenueBypass.skipRollup = true;
                    update yearMasters;
                } finally {
                    AccountTargetRevenueBypass.skipRollup = false;
                }
            }
        }
        
        System.debug('handleRollupCorporateAccount: End - ancestors updated=' + modifiedParents.size() +
            ', yearMasters reaggregated=' + yearAtrIdsToReaggregate.size());
    }
    
    // --- Helpers for handleRollupCorporateAccount ---
    
    /**
     * Builds the atrByKey lookup key. Only Month-type records are hierarchy-propagated
     * (see plan §3 Finding A), so the key always carries year + month.
     */
    private static String buildAtrKey(Id accountId, Decimal year, Decimal month) {
        return String.valueOf(accountId) + '_' +
            String.valueOf(Integer.valueOf(year)) + '_' +
            String.valueOf(Integer.valueOf(month));
    }
    
    /**
     * Per-field diff holder. Preserves the "< 0 ? 0 : diff" clamping behavior of the
     * original implementation verbatim (the implied decrement-never-propagates bug is
     * tracked as a separate ticket - do NOT fix here).
     */
    private class Diffs {
        Decimal diffCorp;
        Decimal diffWalkin;
        Decimal diffAlBorg;
        Decimal diffAlBorgscan;
        Decimal diffAlMokhtabar;
        Decimal diffNumOfTests;
        Decimal diffNumOfVisits;
        Decimal diffAlBorgNumOfTests;
        Decimal diffAlBorgNumOfVisits;
        Decimal diffAlMokhtabarNumOfTests;
        Decimal diffAlMokhtabarNumOfVisits;
        Decimal diffAlBorgscanNumOfTests;
        Decimal diffAlBorgscanNumOfVisits;
    }
    
    private static Diffs computeDiffs(AccountTargetRevenue__c atr, AccountTargetRevenue__c oldATR) {
        Diffs d = new Diffs();
        d.diffCorp = clampedDiff(atr.Corporate_Revenue__c, oldATR == null ? null : oldATR.Corporate_Revenue__c);
        d.diffWalkin = clampedDiff(atr.Walkin_Revenue__c, oldATR == null ? null : oldATR.Walkin_Revenue__c);
        d.diffAlBorg = clampedDiff(atr.AlBorg_Revenue__c, oldATR == null ? null : oldATR.AlBorg_Revenue__c);
        d.diffAlBorgscan = clampedDiff(atr.AlBorgscan_Revenue__c, oldATR == null ? null : oldATR.AlBorgscan_Revenue__c);
        d.diffAlMokhtabar = clampedDiff(atr.AlMokhtabar_Revenue__c, oldATR == null ? null : oldATR.AlMokhtabar_Revenue__c);
        d.diffNumOfTests = clampedDiff(atr.Number_of_Tests__c, oldATR == null ? null : oldATR.Number_of_Tests__c);
        d.diffNumOfVisits = clampedDiff(atr.Number_of_Visits__c, oldATR == null ? null : oldATR.Number_of_Visits__c);
        d.diffAlBorgNumOfTests = clampedDiff(atr.AlBorgNumberofTests__c, oldATR == null ? null : oldATR.AlBorgNumberofTests__c);
        d.diffAlBorgNumOfVisits = clampedDiff(atr.AlBorgNumberofVisits__c, oldATR == null ? null : oldATR.AlBorgNumberofVisits__c);
        d.diffAlMokhtabarNumOfTests = clampedDiff(atr.AlMokhtabarNumberofTests__c, oldATR == null ? null : oldATR.AlMokhtabarNumberofTests__c);
        d.diffAlMokhtabarNumOfVisits = clampedDiff(atr.AlMokhtabarNumberofvisits__c, oldATR == null ? null : oldATR.AlMokhtabarNumberofvisits__c);
        d.diffAlBorgscanNumOfTests = clampedDiff(atr.AlBorgscanNumberofTests__c, oldATR == null ? null : oldATR.AlBorgscanNumberofTests__c);
        d.diffAlBorgscanNumOfVisits = clampedDiff(atr.AlBorgscanNumberofVisits__c, oldATR == null ? null : oldATR.AlBorgscanNumberofVisits__c);
        return d;
    }
    
    private static Decimal clampedDiff(Decimal newVal, Decimal oldVal) {
        Decimal n = (newVal != null) ? newVal : 0;
        Decimal o = (oldVal != null) ? oldVal : 0;
        Decimal diff = n - o;
        return (diff < 0) ? 0 : diff;
    }
    
    /**
     * Mirror of the original parent-field += diff block (lines 489-501 of the prior
     * implementation). Total_Revenue__c is intentionally NOT applied here - handled by
     * a separate automatic rollup.
     */
    private static void applyDiffs(AccountTargetRevenue__c parentATR, Diffs d) {
        parentATR.Corporate_Revenue__c = nvl(parentATR.Corporate_Revenue__c) + d.diffCorp;
        parentATR.Walkin_Revenue__c = nvl(parentATR.Walkin_Revenue__c) + d.diffWalkin;
        parentATR.AlBorg_Revenue__c = nvl(parentATR.AlBorg_Revenue__c) + d.diffAlBorg;
        parentATR.AlBorgscan_Revenue__c = nvl(parentATR.AlBorgscan_Revenue__c) + d.diffAlBorgscan;
        parentATR.AlMokhtabar_Revenue__c = nvl(parentATR.AlMokhtabar_Revenue__c) + d.diffAlMokhtabar;
        parentATR.AlBorgNumberofTests__c = nvl(parentATR.AlBorgNumberofTests__c) + d.diffAlBorgNumOfTests;
        parentATR.AlBorgNumberofVisits__c = nvl(parentATR.AlBorgNumberofVisits__c) + d.diffAlBorgNumOfVisits;
        parentATR.AlMokhtabarNumberofTests__c = nvl(parentATR.AlMokhtabarNumberofTests__c) + d.diffAlMokhtabarNumOfTests;
        parentATR.AlMokhtabarNumberofvisits__c = nvl(parentATR.AlMokhtabarNumberofvisits__c) + d.diffAlMokhtabarNumOfVisits;
        parentATR.AlBorgscanNumberofTests__c = nvl(parentATR.AlBorgscanNumberofTests__c) + d.diffAlBorgscanNumOfTests;
        parentATR.AlBorgscanNumberofVisits__c = nvl(parentATR.AlBorgscanNumberofVisits__c) + d.diffAlBorgscanNumOfVisits;
        parentATR.Number_of_Tests__c = nvl(parentATR.Number_of_Tests__c) + d.diffNumOfTests;
        parentATR.Number_of_Visits__c = nvl(parentATR.Number_of_Visits__c) + d.diffNumOfVisits;
    }
    
    private static Decimal nvl(Decimal v) { return (v != null) ? v : 0; }
    
    public static void handleTargetTotalChange(List<AccountTargetRevenue__c> newList, List<AccountTargetRevenue__c> oldList){
        if(newList == null || newList.isEmpty()) return;
        TargetSetting__c ts = loadActiveTargetSetting();
        
        if(ts == null || ts.EndDate__c == null) return;
        Integer targetYear = ts.EndDate__c.year();
        
        Map<Id, AccountTargetRevenue__c> oldById = new Map<Id, AccountTargetRevenue__c>();
        if(oldList != null) {
            for(AccountTargetRevenue__c o : oldList) {
                if(o != null && o.Id != null) oldById.put(o.Id, o);
            }
        }
        
        Decimal diffBorgRevenue = 0;
        Decimal diffBorgscanRevenue = 0;
        Decimal diffMokhtabarRevenue = 0;
        
        Decimal diffBorgVisits = 0;
        Decimal diffBorgscanVisits = 0;
        Decimal diffMokhtabarVisits = 0;
        
        Decimal diffBorgTests = 0;
        Decimal diffBorgscanTests = 0;
        Decimal diffMokhtabarTests = 0;
        
        for(AccountTargetRevenue__c n : newList) {
            if(n == null) continue;
            if(n.Accountrecordtype__c!='Account') continue;
            if(n.Is_Branch_Revenue__c == true) continue;  // Bypass Branch records
            if(n.Target__c == null || n.Target__c == 0) continue;  // Bypass zero-value targets
            if(n.Type__c != 'Year') continue;
            if(n.Year__c == null) continue;
            
            Integer atrYear;
            try {
                atrYear = Integer.valueOf(n.Year__c);
            } catch (Exception ex) {
                System.debug('Error parsing Year__c to Integer for ATR Id: ' + n.Id + '. Exception: ' + ex.getMessage());
                continue;
            }
            System.debug('Comparing ATR Year: ' + atrYear + ' with Target Year: ' + targetYear);
            if(atrYear != targetYear) continue;
            
            AccountTargetRevenue__c o = (n.Id != null) ? oldById.get(n.Id) : null;
            
            // Revenue targets
            Decimal newBorgT = n.AlborgTarget__c != null ? n.AlborgTarget__c : 0;
            Decimal oldBorgT = o != null && o.AlborgTarget__c != null ? o.AlborgTarget__c : 0;
            diffBorgRevenue += (newBorgT - oldBorgT);
            
            Decimal newBorgscanT = n.AlBorgscanTarget__c != null ? n.AlBorgscanTarget__c : 0;
            Decimal oldBorgscanT = o != null && o.AlBorgscanTarget__c != null ? o.AlBorgscanTarget__c : 0;
            diffBorgscanRevenue += (newBorgscanT - oldBorgscanT);
            
            Decimal newMokhtabarT = n.AlMokhtabarTarget__c != null ? n.AlMokhtabarTarget__c : 0;
            Decimal oldMokhtabarT = o != null && o.AlMokhtabarTarget__c != null ? o.AlMokhtabarTarget__c : 0;
            diffMokhtabarRevenue += (newMokhtabarT - oldMokhtabarT);
            
            // Visits targets
            Decimal newBorgV = n.AlBorg_Number_of_Visits_Target__c != null ? n.AlBorg_Number_of_Visits_Target__c : 0;
            Decimal oldBorgV = o != null && o.AlBorg_Number_of_Visits_Target__c != null ? o.AlBorg_Number_of_Visits_Target__c : 0;
            diffBorgVisits += (newBorgV - oldBorgV);
            
            Decimal newBorgscanV = n.AlBorgscan_Number_of_Visits_Target__c != null ? n.AlBorgscan_Number_of_Visits_Target__c : 0;
            Decimal oldBorgscanV = o != null && o.AlBorgscan_Number_of_Visits_Target__c != null ? o.AlBorgscan_Number_of_Visits_Target__c : 0;
            diffBorgscanVisits += (newBorgscanV - oldBorgscanV);
            
            Decimal newMokhtabarV = n.AlMokhtabar_Number_of_visits_Target__c != null ? n.AlMokhtabar_Number_of_visits_Target__c : 0;
            Decimal oldMokhtabarV = o != null && o.AlMokhtabar_Number_of_visits_Target__c != null ? o.AlMokhtabar_Number_of_visits_Target__c : 0;
            diffMokhtabarVisits += (newMokhtabarV - oldMokhtabarV);
            
            // Tests targets
            Decimal newBorgTestsT = n.AlBorg_Number_of_Tests_Target__c != null ? n.AlBorg_Number_of_Tests_Target__c : 0;
            Decimal oldBorgTestsT = o != null && o.AlBorg_Number_of_Tests_Target__c != null ? o.AlBorg_Number_of_Tests_Target__c : 0;
            diffBorgTests += (newBorgTestsT - oldBorgTestsT);
            
            Decimal newBorgscanTestsT = n.AlBorgscan_Number_of_Tests_Target__c != null ? n.AlBorgscan_Number_of_Tests_Target__c : 0;
            Decimal oldBorgscanTestsT = o != null && o.AlBorgscan_Number_of_Tests_Target__c != null ? o.AlBorgscan_Number_of_Tests_Target__c : 0;
            diffBorgscanTests += (newBorgscanTestsT - oldBorgscanTestsT);
            
            Decimal newMokhtabarTestsT = n.AlMokhtabar_Number_of_Tests_Target__c != null ? n.AlMokhtabar_Number_of_Tests_Target__c : 0;
            Decimal oldMokhtabarTestsT = o != null && o.AlMokhtabar_Number_of_Tests_Target__c != null ? o.AlMokhtabar_Number_of_Tests_Target__c : 0;
            diffMokhtabarTests += (newMokhtabarTestsT - oldMokhtabarTestsT);
        }
        
        Boolean hasAnyDiff = (diffBorgRevenue != 0 || diffBorgscanRevenue != 0 || diffMokhtabarRevenue != 0 ||
            diffBorgVisits != 0 || diffBorgscanVisits != 0 || diffMokhtabarVisits != 0 ||
            diffBorgTests != 0 || diffBorgscanTests != 0 || diffMokhtabarTests != 0);
        if(!hasAnyDiff) return;
        
        ts.TotalBorgTarget__c = (ts.TotalBorgTarget__c != null ? ts.TotalBorgTarget__c : 0) + diffBorgRevenue;
        ts.TotalBorgscanTarget__c = (ts.TotalBorgscanTarget__c != null ? ts.TotalBorgscanTarget__c : 0) + diffBorgscanRevenue;
        ts.TotalMokhtabarTarget__c = (ts.TotalMokhtabarTarget__c != null ? ts.TotalMokhtabarTarget__c : 0) + diffMokhtabarRevenue;
        
        ts.Total_Borg_Visits_Target__c = (ts.Total_Borg_Visits_Target__c != null ? ts.Total_Borg_Visits_Target__c : 0) + diffBorgVisits;
        ts.Total_Borgscan_Visits_Target__c = (ts.Total_Borgscan_Visits_Target__c != null ? ts.Total_Borgscan_Visits_Target__c : 0) + diffBorgscanVisits;
        ts.Total_Mokhtabar_Visits_Target__c = (ts.Total_Mokhtabar_Visits_Target__c != null ? ts.Total_Mokhtabar_Visits_Target__c : 0) + diffMokhtabarVisits;
        
        ts.Total_Borg_Tests_Target__c = (ts.Total_Borg_Tests_Target__c != null ? ts.Total_Borg_Tests_Target__c : 0) + diffBorgTests;
        ts.Total_Borgscan_Tests_Target__c = (ts.Total_Borgscan_Tests_Target__c != null ? ts.Total_Borgscan_Tests_Target__c : 0) + diffBorgscanTests;
        ts.Total_Mokhtabar_Tests_Target__c = (ts.Total_Mokhtabar_Tests_Target__c != null ? ts.Total_Mokhtabar_Tests_Target__c : 0) + diffMokhtabarTests;
        
        ts.TotalIDHTarget__c = (ts.TotalIDHTarget__c != null ? ts.TotalIDHTarget__c : 0) + (diffBorgRevenue + diffBorgscanRevenue + diffMokhtabarRevenue);
        
        update ts;
    }
    
    /**
     * Single-transaction cache for the active TargetSetting__c. Replaces the inline SOQL
     * at the top of handleTargetTotalChange (original line 524). Returns null if no
     * active TargetSetting__c exists - matches the catch-then-return behavior of the
     * original verbatim.
     */
    @TestVisible
    private static TargetSetting__c loadActiveTargetSetting() {
        if (targetSettingLoaded) return cachedTargetSetting;
        try {
            cachedTargetSetting = [
                SELECT Id,
                       EndDate__c,
                       TotalBorgTarget__c,
                       TotalBorgscanTarget__c,
                       TotalMokhtabarTarget__c,
                       Total_Borg_Visits_Target__c,
                       Total_Mokhtabar_Visits_Target__c,
                       Total_Borgscan_Visits_Target__c,
                       Total_Borg_Tests_Target__c,
                       Total_Mokhtabar_Tests_Target__c,
                       Total_Borgscan_Tests_Target__c,
                       TotalIDHTarget__c
                FROM TargetSetting__c
                WHERE Active__c = true
                LIMIT 1
            ];
        } catch (Exception e) {
            System.debug('Can\'t retrieve TargetSetting__c record. Ensure at least one active TargetSetting__c exists.');
            cachedTargetSetting = null;
        }
        targetSettingLoaded = true;
        return cachedTargetSetting;
    }
    
    /**
     * Test hook to reset the static cache between test methods - production code must
     * not call this.
     */
    @TestVisible
    private static void resetTargetSettingCacheForTest() {
        cachedTargetSetting = null;
        targetSettingLoaded = false;
    }
    
}