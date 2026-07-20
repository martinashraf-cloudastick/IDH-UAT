/**
 * AllocateUserRevenueFromAccountBatch
 * Batch to allocate user revenue from AccountTargetRevenue__c filtered by provided year and month.
 *
 * Usage:
 *   // Single month
 *   Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2), 200);
 *
 *   // Multiple months processed sequentially (chained via finish())
 *   Database.executeBatch(new AllocateUserRevenueFromAccountBatch(2026, 2, new List<Integer>{3, 4}), 200);
 *
 * Notes:
 * - Filters only Type__c = 'Month' records where Year__c and Month__c match inputs.
 * - Uses Database methods and bulkified processing.
 * - Executes in user mode for DML per org standards.
 * - When a queue of remaining months is supplied, finish() chains the next batch.
 *   Sequential execution avoids parent-row lock contention on Assigned_User__c that
 *   would occur if the same months were run in parallel.
 */
public with sharing class AllocateUserRevenueFromAccountBatch implements Database.Batchable<sObject> {
    
    private final Integer targetYear;
    private final Integer targetMonth;
    private final List<Integer> remainingMonths;
    
    /**
     * Single-month constructor (overload).
     * @param year Integer year (e.g., 2026)
     * @param month Integer month 1-12
     */
    public AllocateUserRevenueFromAccountBatch(Integer year, Integer month) {
        this(year, month, new List<Integer>());
    }
    
    /**
     * Multi-month constructor. Processes targetMonth now, then chains remainingMonths
     * one at a time in finish().
     * @param year Integer year (e.g., 2026)
     * @param month Integer current month 1-12 to process in this run
     * @param remainingMonths List of months 1-12 to process sequentially after this one
     */
    public AllocateUserRevenueFromAccountBatch(Integer year, Integer month, List<Integer> remainingMonths) {
        System.debug('AllocateUserRevenueFromAccountBatch CTOR - year=' + year + ', month=' + month + ', remainingMonths=' + remainingMonths);
        // Return early validation
        if (year == null) {
            throw new AuraHandledException('Year is required.');
        }
        if (month == null || month < 1 || month > 12) {
            throw new AuraHandledException('Month must be between 1 and 12.');
        }
        this.targetYear = year;
        this.targetMonth = month;
        this.remainingMonths = (remainingMonths == null) ? new List<Integer>() : remainingMonths;
        for (Integer m : this.remainingMonths) {
            if (m == null || m < 1 || m > 12) {
                throw new AuraHandledException('All months must be between 1 and 12.');
            }
        }
    }
    
    /**
     * Start method returns ATRs matching provided month/year in user mode.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        String soql = 'SELECT Id, Account__c, Year__c, Month__c, Type__c, ' +
            'Walkin_Revenue__c, Corporate_Revenue__c, ' +
            'AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c, ' +
            'Total_Revenue_Calculated__c, Total_Revenue__c, ' +
            'Number_of_Visits__c, Number_of_Tests__c, ' +
            'AlMokhtabarNumberofvisits__c, AlMokhtabarNumberofTests__c, ' +
            'AlBorgNumberofVisits__c, AlBorgNumberofTests__c, ' +
            'AlBorgscanNumberofVisits__c, AlBorgscanNumberofTests__c, ' +
            'AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c, ' +
            'AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c, ' +
            'AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c, ' +
            'AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c, ' +
            'AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c, ' +
            'AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c, ' +
            'AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c, ' +
            'AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c, ' +
            'AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c, ' +
            'AlMokhtabarWalkInVisitsTarget__c, AlMokhtabarCorporateVisitsTarget__c, ' +
            'AlBorgWalkInVisitsTarget__c, AlBorgCorporateVisitsTarget__c, ' +
            'AlBorgScanWalkInVisitsTarget__c, AlBorgScanCorporateVisitsTarget__c, ' +
            'AlMokhtabarWalkInTestsTarget__c, AlMokhtabarCorporateTestsTarget__c, ' +
            'AlBorgWalkInTestsTarget__c, AlBorgCorporateTestsTarget__c, ' +
            'AlBorgScanWalkInTestsTarget__c, AlBorgScanCorporateTestsTarget__c, ' +
            'TotalWalkInVisits__c, TotalWalkInTests__c, TotalCorporateVisits__c, TotalCorporateTests__c ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Type__c =\'Month\' ' +
            'AND Year__c = :targetYear ' +
            'AND Account__c != null ' +
            'AND Month__c = :targetMonth';
        // Note: previously filtered Total_Revenue_Calculated__c > 0. Removed so that
        // accounts with a non-zero target but zero revenue in the month still get
        // their AUTR target snapshots stamped (otherwise per-row target columns
        // under-count vs the user-level rate calc).
        return Database.getQueryLocator(soql);
    }
    
    /**
     * Execute method - bulkify any allocation logic per scope.
     * Currently a placeholder to illustrate where user revenue allocation from Account should occur.
     */
    public void execute(Database.BatchableContext bc, List<AccountTargetRevenue__c> scope) {
        if (scope == null || scope.isEmpty()) {
            return; // Return early
        }
        
        // Collect Account Ids for fetched AccountTargetRevenue__c scope
        Set<Id> accountIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : scope) {
            if (atr.Account__c != null) {
                accountIds.add(atr.Account__c);
            }
        }
        if (accountIds.isEmpty()) {
            return;
        }
        
        // Single parent-child query: Assigned_User__c and related AssignedUserTargetRevenue__c
        // constrained to the same month/year as the batch inputs.
        List<Assigned_User__c> assignedUsersWithTargets = [
            SELECT Id,
                   Account__c,
                   User__c,
                   User__r.Company__c,
                   Type__c,
                   (SELECT Id,
                           Assigned_User__c,
                           Year__c,
                           Month__c,
                           Type__c,
                           Walkin_Revenue__c,
                           Corporate_Revenue__c,
                           AlBorg_Revenue__c,
                           AlMokhtabar_Revenue__c,
                           AlBorgscan_Revenue__c,
                           Total_Revenue_Calculated__c,
                           NumberofVisits__c,
                           NumberofTests__c,
                           AlBorgWalkInRevenue__c,
                           AlBorgWalkInVisits__c,
                           AlBorgWalkInTests__c,
                           AlBorgCorporateRevenue__c,
                           AlBorgCorporateVisits__c,
                           AlBorgCorporateTests__c,
                           AlMokhtabarWalkInRevenue__c,
                           AlMokhtabarWalkInVisits__c,
                           AlMokhtabarWalkInTests__c,
                           AlMokhtabarCorporateRevenue__c,
                           AlMokhtabarCorporateVisits__c,
                           AlMokhtabarCorporateTests__c,
                           AlBorgScanWalkInRevenue__c,
                           AlBorgScanWalkInVisits__c,
                           AlBorgScanWalkInTests__c,
                           AlBorgScanCorporateRevenue__c,
                           AlBorgScanCorporateVisits__c,
                           AlBorgScanCorporateTests__c,
                           AlMokhtabarWalkInRevenueTarget__c,
                           AlMokhtabarCorporateRevenueTarget__c,
                           AlBorgWalkInRevenueTarget__c,
                           AlBorgCorporateRevenueTarget__c,
                           AlBorgScanWalkInRevenueTarget__c,
                           AlBorgScanCorporateRevenueTarget__c,
                           AlMokhtabarWalkInVisitsTarget__c,
                           AlMokhtabarCorporateVisitsTarget__c,
                           AlBorgWalkInVisitsTarget__c,
                           AlBorgCorporateVisitsTarget__c,
                           AlBorgScanWalkInVisitsTarget__c,
                           AlBorgScanCorporateVisitsTarget__c,
                           AlMokhtabarWalkInTestsTarget__c,
                           AlMokhtabarCorporateTestsTarget__c,
                           AlBorgWalkInTestsTarget__c,
                           AlBorgCorporateTestsTarget__c,
                           AlBorgScanWalkInTestsTarget__c,
                           AlBorgScanCorporateTestsTarget__c,
                           TotalWalkInVisits__c,
                           TotalWalkInTests__c,
                           TotalCorporateVisits__c,
                           TotalCorporateTests__c
                    FROM Assigned_Users_Target_Revenue__r
                    WHERE Type__c = 'Month'
                      AND Year__c = :targetYear
                      AND Month__c = :targetMonth 
					/* Commented, no need for filter now
					AND (Total_Revenue_Calculated__c=0 OR Total_Revenue_Calculated__c = null)*/ )
            FROM Assigned_User__c
            WHERE Account__c IN :accountIds AND Status__c = 'Active'
        ];
        
        // Build index Account -> Assigned Users
        Map<Id, List<Assigned_User__c>> accountToAssignedUsers = new Map<Id, List<Assigned_User__c>>();
        for (Assigned_User__c au : assignedUsersWithTargets) {
            List<Assigned_User__c> lst = accountToAssignedUsers.get(au.Account__c);
            if (lst == null) {
                lst = new List<Assigned_User__c>();
                accountToAssignedUsers.put(au.Account__c, lst);
            }
            lst.add(au);
        }
        
        // Overwrite allocation logic with selective division:
        // - Territory Manager and Sales Rep share equally (values divided by count of these two roles)
        // - Account Manager shares equally within its own separate pool (values divided by count of Account Managers)
        // - All other roles (e.g., Handling User, KAM, etc.) receive full ATR values as-is (no division)
        // Use Map keyed by AUTR Id so the same record can't appear twice (e.g., when an account
        // has more than one ATR row for the same month after the revenue filter was loosened).
        Map<Id, AssignedUserTargetRevenue__c> toUpdateById = new Map<Id, AssignedUserTargetRevenue__c>();
        
        for (AccountTargetRevenue__c atr : scope) {
            List<Assigned_User__c> aus = accountToAssignedUsers.get(atr.Account__c);
            if (aus == null || aus.isEmpty()) continue;
            
            // Collect monthly targets per Assigned_User__c and compute divider in one pass
            Map<Id, List<AssignedUserTargetRevenue__c>> auToMonthTargets = new Map<Id, List<AssignedUserTargetRevenue__c>>();
            Map<String, Integer> dividerByCompany = initialCompanyCounts();
            // Account Managers share within their own separate pool, divided independently of the
            // Territory Manager / Sales Rep pool above.
            Map<String, Integer> amDividerByCompany = initialCompanyCounts();
            for (Assigned_User__c au : aus) {
                List<AssignedUserTargetRevenue__c> monthTargets = (List<AssignedUserTargetRevenue__c>) au.getSObjects('Assigned_Users_Target_Revenue__r');
                if (monthTargets != null && !monthTargets.isEmpty()) {
                    auToMonthTargets.put(au.Id, monthTargets);
                    // Count only Territory Manager + Sales Rep who have a monthly AUTR row
                    if (au.Type__c == 'Territory Manager' || au.Type__c == 'Sales Rep') {
                        incrementCompanyCounts(dividerByCompany, au);
                    }
                    // Count Account Managers into their own separate pool.
                    else if (au.Type__c == 'Account Manager') {
                        incrementCompanyCounts(amDividerByCompany, au);
                    }
                }
            }
            if (auToMonthTargets.isEmpty()) continue;
            
            // Prepare base values from ATR (null-safe)
            Decimal walkinBase       = (atr.Walkin_Revenue__c == null ? 0 : atr.Walkin_Revenue__c);
            Decimal corporateBase    = (atr.Corporate_Revenue__c == null ? 0 : atr.Corporate_Revenue__c);
            Decimal alborgBase       = (atr.AlBorg_Revenue__c == null ? 0 : atr.AlBorg_Revenue__c);
            Decimal almokhtabarBase  = (atr.AlMokhtabar_Revenue__c == null ? 0 : atr.AlMokhtabar_Revenue__c);
            Decimal alborgscanBase   = (atr.AlBorgscan_Revenue__c == null ? 0 : atr.AlBorgscan_Revenue__c);
            Decimal totalBase        = (atr.Total_Revenue_Calculated__c != null ? atr.Total_Revenue_Calculated__c
                : (atr.Total_Revenue__c == null ? 0 : atr.Total_Revenue__c));
            
            Decimal visitsBase       = (atr.Number_of_Visits__c == null ? 0 : atr.Number_of_Visits__c);
            Decimal testsBase        = (atr.Number_of_Tests__c == null ? 0 : atr.Number_of_Tests__c);
            Decimal amVisitsBase     = (atr.AlMokhtabarNumberofvisits__c == null ? 0 : atr.AlMokhtabarNumberofvisits__c);
            Decimal amTestsBase      = (atr.AlMokhtabarNumberofTests__c == null ? 0 : atr.AlMokhtabarNumberofTests__c);
            Decimal abVisitsBase     = (atr.AlBorgNumberofVisits__c == null ? 0 : atr.AlBorgNumberofVisits__c);
            Decimal abTestsBase      = (atr.AlBorgNumberofTests__c == null ? 0 : atr.AlBorgNumberofTests__c);
            Decimal asVisitsBase     = (atr.AlBorgscanNumberofVisits__c == null ? 0 : atr.AlBorgscanNumberofVisits__c);
            Decimal asTestsBase      = (atr.AlBorgscanNumberofTests__c == null ? 0 : atr.AlBorgscanNumberofTests__c);
            
            Decimal asCorpRevBase    = (atr.AlBorgScanCorporateRevenue__c == null ? 0 : atr.AlBorgScanCorporateRevenue__c);
            Decimal asCorpVisitsBase = (atr.AlBorgScanCorporateVisits__c == null ? 0 : atr.AlBorgScanCorporateVisits__c);
            Decimal asCorpTestsBase  = (atr.AlBorgScanCorporateTests__c == null ? 0 : atr.AlBorgScanCorporateTests__c);
            
            // New AlBorg Walk-In and Corporate split bases (null-safe)
            Decimal alborgWalkInRevBase   = (atr.AlBorgWalkInRevenue__c == null ? 0 : atr.AlBorgWalkInRevenue__c);
            Decimal alborgWalkInVisitsBase= (atr.AlBorgWalkInVisits__c == null ? 0 : atr.AlBorgWalkInVisits__c);
            Decimal alborgWalkInTestsBase = (atr.AlBorgWalkInTests__c == null ? 0 : atr.AlBorgWalkInTests__c);
            Decimal alborgCorpRevBase     = (atr.AlBorgCorporateRevenue__c == null ? 0 : atr.AlBorgCorporateRevenue__c);
            Decimal alborgCorpVisitsBase  = (atr.AlBorgCorporateVisits__c == null ? 0 : atr.AlBorgCorporateVisits__c);
            Decimal alborgCorpTestsBase   = (atr.AlBorgCorporateTests__c == null ? 0 : atr.AlBorgCorporateTests__c);
            
            // New AlMokhtabar Walk-In and Corporate split bases (null-safe)
            Decimal amWalkInRevBase   = (atr.AlMokhtabarWalkInRevenue__c == null ? 0 : atr.AlMokhtabarWalkInRevenue__c);
            Decimal amWalkInVisitsBase= (atr.AlMokhtabarWalkInVisits__c == null ? 0 : atr.AlMokhtabarWalkInVisits__c);
            Decimal amWalkInTestsBase = (atr.AlMokhtabarWalkInTests__c == null ? 0 : atr.AlMokhtabarWalkInTests__c);
            Decimal amCorpRevBase     = (atr.AlMokhtabarCorporateRevenue__c == null ? 0 : atr.AlMokhtabarCorporateRevenue__c);
            Decimal amCorpVisitsBase  = (atr.AlMokhtabarCorporateVisits__c == null ? 0 : atr.AlMokhtabarCorporateVisits__c);
            Decimal amCorpTestsBase   = (atr.AlMokhtabarCorporateTests__c == null ? 0 : atr.AlMokhtabarCorporateTests__c);
            
            // New AlBorgScan Walk-In and Corporate split bases (null-safe)
            Decimal asWalkInRevBase   = (atr.AlBorgScanWalkInRevenue__c == null ? 0 : atr.AlBorgScanWalkInRevenue__c);
            Decimal asWalkInVisitsBase= (atr.AlBorgScanWalkInVisits__c == null ? 0 : atr.AlBorgScanWalkInVisits__c);
            Decimal asWalkInTestsBase = (atr.AlBorgScanWalkInTests__c == null ? 0 : atr.AlBorgScanWalkInTests__c);
            Decimal asCorpRevBaseNew  = (atr.AlBorgScanCorporateRevenue__c == null ? 0 : atr.AlBorgScanCorporateRevenue__c);
            Decimal asCorpVisitsBaseNew = (atr.AlBorgScanCorporateVisits__c == null ? 0 : atr.AlBorgScanCorporateVisits__c);
            Decimal asCorpTestsBaseNew = (atr.AlBorgScanCorporateTests__c == null ? 0 : atr.AlBorgScanCorporateTests__c);
            
            // Total Walk-In and Corporate counts (null-safe)
            Decimal totalWalkInVisitsBase = (atr.TotalWalkInVisits__c == null ? 0 : atr.TotalWalkInVisits__c);
            Decimal totalWalkInTestsBase  = (atr.TotalWalkInTests__c == null ? 0 : atr.TotalWalkInTests__c);
            Decimal totalCorporateVisitsBase = (atr.TotalCorporateVisits__c == null ? 0 : atr.TotalCorporateVisits__c);
            Decimal totalCorporateTestsBase = (atr.TotalCorporateTests__c == null ? 0 : atr.TotalCorporateTests__c);

            // Per-company target bases (null-safe). These mirror the per-company revenue/visits/tests
            // bases above and feed the same divider/eligibility gating below.
            Decimal amWalkInRevTgtBase  = (atr.AlMokhtabarWalkInRevenueTarget__c   == null ? 0 : atr.AlMokhtabarWalkInRevenueTarget__c);
            Decimal amCorpRevTgtBase    = (atr.AlMokhtabarCorporateRevenueTarget__c == null ? 0 : atr.AlMokhtabarCorporateRevenueTarget__c);
            Decimal abWalkInRevTgtBase  = (atr.AlBorgWalkInRevenueTarget__c        == null ? 0 : atr.AlBorgWalkInRevenueTarget__c);
            Decimal abCorpRevTgtBase    = (atr.AlBorgCorporateRevenueTarget__c     == null ? 0 : atr.AlBorgCorporateRevenueTarget__c);
            Decimal asWalkInRevTgtBase  = (atr.AlBorgScanWalkInRevenueTarget__c    == null ? 0 : atr.AlBorgScanWalkInRevenueTarget__c);
            Decimal asCorpRevTgtBase    = (atr.AlBorgScanCorporateRevenueTarget__c == null ? 0 : atr.AlBorgScanCorporateRevenueTarget__c);

            Decimal amWalkInVisTgtBase  = (atr.AlMokhtabarWalkInVisitsTarget__c    == null ? 0 : atr.AlMokhtabarWalkInVisitsTarget__c);
            Decimal amCorpVisTgtBase    = (atr.AlMokhtabarCorporateVisitsTarget__c  == null ? 0 : atr.AlMokhtabarCorporateVisitsTarget__c);
            Decimal abWalkInVisTgtBase  = (atr.AlBorgWalkInVisitsTarget__c         == null ? 0 : atr.AlBorgWalkInVisitsTarget__c);
            Decimal abCorpVisTgtBase    = (atr.AlBorgCorporateVisitsTarget__c      == null ? 0 : atr.AlBorgCorporateVisitsTarget__c);
            Decimal asWalkInVisTgtBase  = (atr.AlBorgScanWalkInVisitsTarget__c     == null ? 0 : atr.AlBorgScanWalkInVisitsTarget__c);
            Decimal asCorpVisTgtBase    = (atr.AlBorgScanCorporateVisitsTarget__c  == null ? 0 : atr.AlBorgScanCorporateVisitsTarget__c);

            Decimal amWalkInTstTgtBase  = (atr.AlMokhtabarWalkInTestsTarget__c     == null ? 0 : atr.AlMokhtabarWalkInTestsTarget__c);
            Decimal amCorpTstTgtBase    = (atr.AlMokhtabarCorporateTestsTarget__c   == null ? 0 : atr.AlMokhtabarCorporateTestsTarget__c);
            Decimal abWalkInTstTgtBase  = (atr.AlBorgWalkInTestsTarget__c          == null ? 0 : atr.AlBorgWalkInTestsTarget__c);
            Decimal abCorpTstTgtBase    = (atr.AlBorgCorporateTestsTarget__c       == null ? 0 : atr.AlBorgCorporateTestsTarget__c);
            Decimal asWalkInTstTgtBase  = (atr.AlBorgScanWalkInTestsTarget__c      == null ? 0 : atr.AlBorgScanWalkInTestsTarget__c);
            Decimal asCorpTstTgtBase    = (atr.AlBorgScanCorporateTestsTarget__c   == null ? 0 : atr.AlBorgScanCorporateTestsTarget__c);

            for (Assigned_User__c au : aus) {
                List<AssignedUserTargetRevenue__c> monthTargets = auToMonthTargets.get(au.Id);
                if (monthTargets == null || monthTargets.isEmpty()) continue;
                
                Boolean isAccountManager = (au.Type__c == 'Account Manager');
                Boolean divide = (au.Type__c == 'Territory Manager' || au.Type__c == 'Sales Rep' || isAccountManager);
                // Select the divider pool for this user. Territory Manager / Sales Rep share the
                // TM+SR pool; Account Managers share their own separate AM pool. All other roles
                // are not divided (divide == false → divider 1 → full ATR values).
                Map<String, Integer> activeDivider = isAccountManager ? amDividerByCompany : dividerByCompany;
                // IDH users belong to the IDH pool and share credit only with other IDH users,
                // so every company's revenue is divided by the IDH-pool count. Single-company
                // users use their own company's bucket; for the two companies they're not
                // eligible for, isEligibleForCompany short-circuits the per-company values to
                // 0 below regardless of the divider value.
                String pool = compensationPool(au);
                Decimal alborgDivider      = divide ? safeCompanyDivider(activeDivider, pool == 'IDH' ? 'IDH' : 'Al Borg') : 1;
                Decimal almokhtabarDivider = divide ? safeCompanyDivider(activeDivider, pool == 'IDH' ? 'IDH' : 'Al Mokhtabar') : 1;
                Decimal borgscanDivider    = divide ? safeCompanyDivider(activeDivider, pool == 'IDH' ? 'IDH' : 'Borgscan') : 1;
                Boolean includeAlBorg      = isEligibleForCompany(au, 'Al Borg');
                Boolean includeAlMokhtabar = isEligibleForCompany(au, 'Al Mokhtabar');
                Boolean includeBorgscan    = isEligibleForCompany(au, 'Borgscan');
                
                // Overwrite values (no +=). If divide==true, use equal share; else assign full ATR values as-is.
                Decimal alborgVal       = includeAlBorg ? alborgBase / alborgDivider : 0;
                Decimal almokhtabarVal  = includeAlMokhtabar ? almokhtabarBase / almokhtabarDivider : 0;
                Decimal alborgscanVal   = includeBorgscan ? alborgscanBase / borgscanDivider : 0;
                Decimal totalVal        = alborgVal + almokhtabarVal + alborgscanVal;
                
                Decimal amVisitsVal     = includeAlMokhtabar ? amVisitsBase / almokhtabarDivider : 0;
                Decimal amTestsVal      = includeAlMokhtabar ? amTestsBase / almokhtabarDivider : 0;
                Decimal abVisitsVal     = includeAlBorg ? abVisitsBase / alborgDivider : 0;
                Decimal abTestsVal      = includeAlBorg ? abTestsBase / alborgDivider : 0;
                Decimal asVisitsVal     = includeBorgscan ? asVisitsBase / borgscanDivider : 0;
                Decimal asTestsVal      = includeBorgscan ? asTestsBase / borgscanDivider : 0;
                Decimal visitsVal       = amVisitsVal + abVisitsVal + asVisitsVal;
                Decimal testsVal        = amTestsVal + abTestsVal + asTestsVal;
                
                Decimal asCorpRevVal    = includeBorgscan ? asCorpRevBase / borgscanDivider : 0;
                Decimal asCorpVisitsVal = includeBorgscan ? asCorpVisitsBase / borgscanDivider : 0;
                Decimal asCorpTestsVal  = includeBorgscan ? asCorpTestsBase / borgscanDivider : 0;
                
                // New AlBorg Walk-In and Corporate split values
                Decimal alborgWalkInRevVal    = includeAlBorg ? alborgWalkInRevBase / alborgDivider : 0;
                Decimal alborgWalkInVisitsVal = includeAlBorg ? alborgWalkInVisitsBase / alborgDivider : 0;
                Decimal alborgWalkInTestsVal  = includeAlBorg ? alborgWalkInTestsBase / alborgDivider : 0;
                Decimal alborgCorpRevVal      = includeAlBorg ? alborgCorpRevBase / alborgDivider : 0;
                Decimal alborgCorpVisitsVal   = includeAlBorg ? alborgCorpVisitsBase / alborgDivider : 0;
                Decimal alborgCorpTestsVal    = includeAlBorg ? alborgCorpTestsBase / alborgDivider : 0;
                
                // New AlMokhtabar Walk-In and Corporate split values
                Decimal amWalkInRevVal    = includeAlMokhtabar ? amWalkInRevBase / almokhtabarDivider : 0;
                Decimal amWalkInVisitsVal = includeAlMokhtabar ? amWalkInVisitsBase / almokhtabarDivider : 0;
                Decimal amWalkInTestsVal  = includeAlMokhtabar ? amWalkInTestsBase / almokhtabarDivider : 0;
                Decimal amCorpRevVal      = includeAlMokhtabar ? amCorpRevBase / almokhtabarDivider : 0;
                Decimal amCorpVisitsVal   = includeAlMokhtabar ? amCorpVisitsBase / almokhtabarDivider : 0;
                Decimal amCorpTestsVal    = includeAlMokhtabar ? amCorpTestsBase / almokhtabarDivider : 0;
                
                // New AlBorgScan Walk-In and Corporate split values
                Decimal asWalkInRevVal    = includeBorgscan ? asWalkInRevBase / borgscanDivider : 0;
                Decimal asWalkInVisitsVal = includeBorgscan ? asWalkInVisitsBase / borgscanDivider : 0;
                Decimal asWalkInTestsVal  = includeBorgscan ? asWalkInTestsBase / borgscanDivider : 0;
                Decimal asCorpRevValNew   = includeBorgscan ? asCorpRevBaseNew / borgscanDivider : 0;
                Decimal asCorpVisitsValNew = includeBorgscan ? asCorpVisitsBaseNew / borgscanDivider : 0;
                Decimal asCorpTestsValNew  = includeBorgscan ? asCorpTestsBaseNew / borgscanDivider : 0;
                
                // Total Walk-In and Corporate counts
                Decimal walkinVal = alborgWalkInRevVal + amWalkInRevVal + asWalkInRevVal;
                Decimal corporateVal = alborgCorpRevVal + amCorpRevVal + asCorpRevValNew;
                Decimal totalWalkInVisitsVal = alborgWalkInVisitsVal + amWalkInVisitsVal + asWalkInVisitsVal;
                Decimal totalWalkInTestsVal  = alborgWalkInTestsVal + amWalkInTestsVal + asWalkInTestsVal;
                Decimal totalCorporateVisitsVal = alborgCorpVisitsVal + amCorpVisitsVal + asCorpVisitsValNew;
                Decimal totalCorporateTestsVal = alborgCorpTestsVal + amCorpTestsVal + asCorpTestsValNew;

                // Divided/gated target values. Uses the same per-company divider and eligibility
                // gate as the corresponding revenue/visits/tests computations above so that the
                // per-AUTR-row achievement % (revenue / target) is internally consistent.
                Decimal amWalkInRevTgtVal  = includeAlMokhtabar ? amWalkInRevTgtBase / almokhtabarDivider : 0;
                Decimal amCorpRevTgtVal    = includeAlMokhtabar ? amCorpRevTgtBase   / almokhtabarDivider : 0;
                Decimal abWalkInRevTgtVal  = includeAlBorg      ? abWalkInRevTgtBase / alborgDivider      : 0;
                Decimal abCorpRevTgtVal    = includeAlBorg      ? abCorpRevTgtBase   / alborgDivider      : 0;
                Decimal asWalkInRevTgtVal  = includeBorgscan    ? asWalkInRevTgtBase / borgscanDivider    : 0;
                Decimal asCorpRevTgtVal    = includeBorgscan    ? asCorpRevTgtBase   / borgscanDivider    : 0;

                Decimal amWalkInVisTgtVal  = includeAlMokhtabar ? amWalkInVisTgtBase / almokhtabarDivider : 0;
                Decimal amCorpVisTgtVal    = includeAlMokhtabar ? amCorpVisTgtBase   / almokhtabarDivider : 0;
                Decimal abWalkInVisTgtVal  = includeAlBorg      ? abWalkInVisTgtBase / alborgDivider      : 0;
                Decimal abCorpVisTgtVal    = includeAlBorg      ? abCorpVisTgtBase   / alborgDivider      : 0;
                Decimal asWalkInVisTgtVal  = includeBorgscan    ? asWalkInVisTgtBase / borgscanDivider    : 0;
                Decimal asCorpVisTgtVal    = includeBorgscan    ? asCorpVisTgtBase   / borgscanDivider    : 0;

                Decimal amWalkInTstTgtVal  = includeAlMokhtabar ? amWalkInTstTgtBase / almokhtabarDivider : 0;
                Decimal amCorpTstTgtVal    = includeAlMokhtabar ? amCorpTstTgtBase   / almokhtabarDivider : 0;
                Decimal abWalkInTstTgtVal  = includeAlBorg      ? abWalkInTstTgtBase / alborgDivider      : 0;
                Decimal abCorpTstTgtVal    = includeAlBorg      ? abCorpTstTgtBase   / alborgDivider      : 0;
                Decimal asWalkInTstTgtVal  = includeBorgscan    ? asWalkInTstTgtBase / borgscanDivider    : 0;
                Decimal asCorpTstTgtVal    = includeBorgscan    ? asCorpTstTgtBase   / borgscanDivider    : 0;

                for (AssignedUserTargetRevenue__c autr : monthTargets) {
                    autr.Walkin_Revenue__c               = walkinVal;
                    autr.Corporate_Revenue__c            = corporateVal;
                    autr.AlBorg_Revenue__c               = alborgVal;
                    autr.AlMokhtabar_Revenue__c          = almokhtabarVal;
                    autr.AlBorgscan_Revenue__c           = alborgscanVal;
                    autr.Total_Revenue_Calculated__c     = totalVal;
                    
                    autr.NumberofVisits__c               = visitsVal;
                    autr.NumberofTests__c                = testsVal;
                    autr.AlMokhtabarNumberofvisits__c   = amVisitsVal;
                    autr.AlMokhtabarNumberofTests__c    = amTestsVal;
                    autr.AlBorgNumberofVisits__c        = abVisitsVal;
                    autr.AlBorgNumberofTests__c         = abTestsVal;
                    autr.AlBorgscanNumberofVisits__c    = asVisitsVal;
                    autr.AlBorgscanNumberofTests__c     = asTestsVal;
                    
                    autr.AlBorgScanCorporateRevenue__c   = asCorpRevVal;
                    autr.AlBorgScanCorporateVisits__c    = asCorpVisitsVal;
                    autr.AlBorgScanCorporateTests__c     = asCorpTestsVal;
                    
                    // Overwrite new AlBorg fields
                    autr.AlBorgWalkInRevenue__c          = alborgWalkInRevVal;
                    autr.AlBorgWalkInVisits__c           = alborgWalkInVisitsVal;
                    autr.AlBorgWalkInTests__c            = alborgWalkInTestsVal;
                    autr.AlBorgCorporateRevenue__c       = alborgCorpRevVal;
                    autr.AlBorgCorporateVisits__c        = alborgCorpVisitsVal;
                    autr.AlBorgCorporateTests__c         = alborgCorpTestsVal;
                    
                    // Overwrite new AlMokhtabar fields
                    autr.AlMokhtabarWalkInRevenue__c     = amWalkInRevVal;
                    autr.AlMokhtabarWalkInVisits__c      = amWalkInVisitsVal;
                    autr.AlMokhtabarWalkInTests__c       = amWalkInTestsVal;
                    autr.AlMokhtabarCorporateRevenue__c  = amCorpRevVal;
                    autr.AlMokhtabarCorporateVisits__c   = amCorpVisitsVal;
                    autr.AlMokhtabarCorporateTests__c    = amCorpTestsVal;
                    
                    // Overwrite new AlBorgScan fields
                    autr.AlBorgScanWalkInRevenue__c      = asWalkInRevVal;
                    autr.AlBorgScanWalkInVisits__c       = asWalkInVisitsVal;
                    autr.AlBorgScanWalkInTests__c        = asWalkInTestsVal;
                    autr.AlBorgScanCorporateRevenue__c   = asCorpRevValNew;
                    autr.AlBorgScanCorporateVisits__c    = asCorpVisitsValNew;
                    autr.AlBorgScanCorporateTests__c     = asCorpTestsValNew;

                    // Stamp account target snapshots divided by the same per-company pool divider
                    // as the corresponding revenue/visits/tests fields above, so the per-AUTR-row
                    // achievement % is internally consistent.
                    autr.AlMokhtabarWalkInRevenueTarget__c    = amWalkInRevTgtVal;
                    autr.AlMokhtabarCorporateRevenueTarget__c = amCorpRevTgtVal;
                    autr.AlBorgWalkInRevenueTarget__c         = abWalkInRevTgtVal;
                    autr.AlBorgCorporateRevenueTarget__c      = abCorpRevTgtVal;
                    autr.AlBorgScanWalkInRevenueTarget__c     = asWalkInRevTgtVal;
                    autr.AlBorgScanCorporateRevenueTarget__c  = asCorpRevTgtVal;

                    autr.AlMokhtabarWalkInVisitsTarget__c     = amWalkInVisTgtVal;
                    autr.AlMokhtabarCorporateVisitsTarget__c  = amCorpVisTgtVal;
                    autr.AlBorgWalkInVisitsTarget__c          = abWalkInVisTgtVal;
                    autr.AlBorgCorporateVisitsTarget__c       = abCorpVisTgtVal;
                    autr.AlBorgScanWalkInVisitsTarget__c      = asWalkInVisTgtVal;
                    autr.AlBorgScanCorporateVisitsTarget__c   = asCorpVisTgtVal;

                    autr.AlMokhtabarWalkInTestsTarget__c      = amWalkInTstTgtVal;
                    autr.AlMokhtabarCorporateTestsTarget__c   = amCorpTstTgtVal;
                    autr.AlBorgWalkInTestsTarget__c           = abWalkInTstTgtVal;
                    autr.AlBorgCorporateTestsTarget__c        = abCorpTstTgtVal;
                    autr.AlBorgScanWalkInTestsTarget__c       = asWalkInTstTgtVal;
                    autr.AlBorgScanCorporateTestsTarget__c    = asCorpTstTgtVal;
                    
                    // Overwrite new total fields
                    autr.TotalWalkInVisits__c            = totalWalkInVisitsVal;
                    autr.TotalWalkInTests__c             = totalWalkInTestsVal;
                    autr.TotalCorporateVisits__c         = totalCorporateVisitsVal;
                    autr.TotalCorporateTests__c          = totalCorporateTestsVal;
                    
                    toUpdateById.put(autr.Id, autr);
                }
            }
        }

        if (!toUpdateById.isEmpty()) {
            Database.update(toUpdateById.values(), false);
        }
    }

    private static Boolean isEligibleForCompany(Assigned_User__c assignedUser, String revenueCompany) {
        if (String.isBlank(revenueCompany)) return true;
        String userCompany = assignedUser.User__r != null ? assignedUser.User__r.Company__c : null;
        return userCompany == revenueCompany || userCompany == 'IDH';
    }

    // Four buckets, one per compensation pool. IDH users count only in the IDH bucket;
    // single-company users count only in their own company bucket. See compensationPool().
    private static Map<String, Integer> initialCompanyCounts() {
        return new Map<String, Integer>{
            'Al Borg' => 0,
            'Al Mokhtabar' => 0,
            'Borgscan' => 0,
            'IDH' => 0
        };
    }

    // Returns the divider-pool the assigned user belongs to. IDH users are their own pool
    // and never count in single-company dividers. Single-company users count only in their
    // own company's pool. Eligibility to *earn* from a company is a separate concept
    // handled by isEligibleForCompany() — IDH users remain eligible for all three companies.
    private static String compensationPool(Assigned_User__c assignedUser) {
        if (assignedUser.User__r == null) return null;
        String company = assignedUser.User__r.Company__c;
        if (company == 'IDH') return 'IDH';
        if (company == 'Al Borg' || company == 'Al Mokhtabar' || company == 'Borgscan') return company;
        return null;
    }

    // Each TM/SR contributes exactly one count, to exactly one pool. Users with an unknown
    // or null compensation pool do not contribute to any divider — they fall through to the
    // default safeCompanyDivider==1 behavior in execute() and (because isEligibleForCompany
    // returns false for them) receive zero revenue from every company.
    private static void incrementCompanyCounts(Map<String, Integer> dividerByCompany, Assigned_User__c assignedUser) {
        String pool = compensationPool(assignedUser);
        if (pool == null) return;
        dividerByCompany.put(pool, dividerByCompany.get(pool) + 1);
    }

    private static Integer safeCompanyDivider(Map<String, Integer> dividerByCompany, String company) {
        Integer divider = dividerByCompany.get(company);
        return divider == null || divider == 0 ? 1 : divider;
    }
    
    public void finish(Database.BatchableContext bc) {
        System.debug('AllocateUserRevenueFromAccountBatch finish - year=' + targetYear + ', month=' + targetMonth + ', remainingMonths=' + remainingMonths);
        if (remainingMonths != null && !remainingMonths.isEmpty()) {
            Integer next = remainingMonths.remove(0);
            System.debug('Chaining next month: ' + next + ', remaining after: ' + remainingMonths);
            try {
                Database.executeBatch(new AllocateUserRevenueFromAccountBatch(targetYear, next, remainingMonths), 30);
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'AllocateUserRevenueFromAccountBatch finish ERROR chaining month ' + next + ': ' + e.getMessage() + ' | ' + e.getStackTraceString());
            }
        }
    }
}