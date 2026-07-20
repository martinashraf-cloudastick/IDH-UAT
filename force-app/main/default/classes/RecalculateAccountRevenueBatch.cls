/**
 * Authoritative recompute of AccountTargetRevenue__c monthly buckets.
 *
 * AccountTargetRevenue__c stores running totals that are mutated incrementally by
 * AllocateAccountRevenueBatch (+=) and OpportunityHelperClass.deAllocateAccountRevenue (-=).
 * Any historical asymmetry between those two paths (e.g. reversing post-update values, or
 * edits/deletes that occurred before the reversal logic existed) leaves residue stranded in
 * the stored totals, so ATR drifts above (or below) the live opportunity sum.
 *
 * This batch heals that drift: for every monthly ATR record it RESETS the revenue/visit/test
 * fields to zero and re-derives them as the exact sum of the currently-Allocated, exclusion-aware
 * opportunities for that account / year / month. It is idempotent and safe to schedule.
 *
 * Sharing: without sharing is required — this is a system-level maintenance job that must see
 * every Opportunity and ATR record regardless of the running user's sharing, exactly like the
 * sibling AllocateAccountRevenueBatch.
 */
public without sharing class RecalculateAccountRevenueBatch implements Database.Batchable<SObject> {

    private static final String WALK_IN = 'Walk-in';
    private static final String CORP    = 'Corp';
    private static final String AL_MOKHTABAR = '10';
    private static final String AL_BORG      = '15';
    private static final String AL_BORG_SCAN = '20';

    // An account-month with more allocated opps than this cannot be loaded into a single execute()
    // (SOQL caps retrieved rows at 50,000). Such accounts — the catch-all "Unknown Doctor" /
    // "Normal Patient" buckets — are skipped and logged rather than throwing. Held well below 50k
    // because a chunk pulls opps for several accounts at once and the limit is the chunk total.
    @TestVisible private static Integer maxOppsPerAccountMonth = 45000;

    // All writable revenue/visit/test fields recomputed by this batch — used both to reset month
    // records and to re-sum the Year parents. Total_Revenue_Calculated__c is a formula and excluded.
    private static final List<String> ROLLUP_FIELDS = new List<String>{
        'Total_Revenue__c', 'Number_of_Visits__c', 'Number_of_Tests__c',
        'Walkin_Revenue__c', 'TotalWalkInVisits__c', 'TotalWalkInTests__c',
        'Corporate_Revenue__c', 'TotalCorporateVisits__c', 'TotalCorporateTests__c',
        'AlMokhtabar_Revenue__c', 'AlMokhtabarNumberofvisits__c', 'AlMokhtabarNumberofTests__c',
        'AlMokhtabarWalkInRevenue__c', 'AlMokhtabarWalkInVisits__c', 'AlMokhtabarWalkInTests__c',
        'AlMokhtabarCorporateRevenue__c', 'AlMokhtabarCorporateVisits__c', 'AlMokhtabarCorporateTests__c',
        'AlBorg_Revenue__c', 'AlBorgNumberofVisits__c', 'AlBorgNumberofTests__c',
        'AlBorgWalkInRevenue__c', 'AlBorgWalkInVisits__c', 'AlBorgWalkInTests__c',
        'AlBorgCorporateRevenue__c', 'AlBorgCorporateVisits__c', 'AlBorgCorporateTests__c',
        'AlBorgscan_Revenue__c', 'AlBorgscanNumberofVisits__c', 'AlBorgscanNumberofTests__c',
        'AlBorgScanWalkInRevenue__c', 'AlBorgScanWalkInVisits__c', 'AlBorgScanWalkInTests__c',
        'AlBorgScanCorporateRevenue__c', 'AlBorgScanCorporateVisits__c', 'AlBorgScanCorporateTests__c'
    };

    public class BatchFilterException extends Exception {}

    private final Integer targetYear;
    private final Integer targetMonth;

    /**
     * Recomputes every monthly ATR record in the org.
     */
    public RecalculateAccountRevenueBatch() {
        this.targetYear = null;
        this.targetMonth = null;
    }

    /**
     * Recomputes only the monthly ATR records for a single year.
     * @param year 4-digit year to restrict the recompute to (null = all years)
     */
    public RecalculateAccountRevenueBatch(Integer year) {
        this.targetYear = year;
        this.targetMonth = null;
    }

    /**
     * Recomputes only the monthly ATR records for a single year + month.
     * @param year  4-digit year to restrict the recompute to (required)
     * @param month month 1-12 to restrict the recompute to (required)
     * @throws BatchFilterException when year is null or month is outside 1-12
     */
    public RecalculateAccountRevenueBatch(Integer year, Integer month) {
        if (year == null) {
            throw new BatchFilterException('Year is required when filtering by month.');
        }
        if (month == null || month < 1 || month > 12) {
            throw new BatchFilterException('Month must be between 1 and 12.');
        }
        this.targetYear = year;
        this.targetMonth = month;
    }

    /**
     * Flat QueryLocator over monthly ATR records (no child subquery — children are queried
     * per chunk in execute() to keep the locator streamable).
     * @param bc batch context
     * @return locator over AccountTargetRevenue__c monthly rows
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        if (targetYear != null && targetMonth != null) {
            return Database.getQueryLocator([
                SELECT Id FROM AccountTargetRevenue__c
                WHERE Type__c = 'Month' AND Year__c = :targetYear AND Month__c = :targetMonth
            ]);
        }
        if (targetYear != null) {
            return Database.getQueryLocator([
                SELECT Id FROM AccountTargetRevenue__c
                WHERE Type__c = 'Month' AND Year__c = :targetYear
            ]);
        }
        return Database.getQueryLocator([
            SELECT Id FROM AccountTargetRevenue__c WHERE Type__c = 'Month'
        ]);
    }

    /**
     * Resets and re-derives each ATR record in the chunk from its currently-Allocated opportunities.
     * @param bc    batch context
     * @param scope monthly ATR records to recompute
     */
    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        if (scope == null || scope.isEmpty()) return;

        // 1. Load full ATR rows for the chunk, reset recompute fields, and capture the candidate
        //    accounts / period span (before any volume filtering).
        List<AccountTargetRevenue__c> chunkAtrs = loadAndResetAtrs((new Map<Id, SObject>(scope)).keySet());
        Set<Id> candidateAccountIds = new Set<Id>();
        Integer minYearMonth = null;
        Integer maxYearMonth = null;
        for (AccountTargetRevenue__c atr : chunkAtrs) {
            if (atr.Account__c == null || atr.Year__c == null || atr.Month__c == null) continue;
            candidateAccountIds.add(atr.Account__c);
            Integer ym = atr.Year__c.intValue() * 100 + atr.Month__c.intValue();
            if (minYearMonth == null || ym < minYearMonth) minYearMonth = ym;
            if (maxYearMonth == null || ym > maxYearMonth) maxYearMonth = ym;
        }
        if (candidateAccountIds.isEmpty()) return;

        Date startDate = Date.newInstance(minYearMonth / 100, Math.mod(minYearMonth, 100), 1);
        Date endDate   = Date.newInstance(maxYearMonth / 100, Math.mod(maxYearMonth, 100), 1).addMonths(1);

        // 2. Volume guard: an account-month whose allocated-opp count exceeds the per-chunk SOQL
        //    ceiling (e.g. catch-all "Unknown Doctor" / "Normal Patient" buckets with 100k-280k
        //    opps/month) cannot be loaded into execute() — the opp query would throw an uncatchable
        //    'Too many query rows' LimitException and fail the whole chunk. Detect those via a cheap
        //    COUNT aggregate (counts groups, not rows, against the limit) and SKIP them: leave their
        //    stored ATR untouched and log it, so the skip is visible rather than a silent failure.
        Set<Id> oversizedAccountIds = findOversizedAccounts(candidateAccountIds, startDate, endDate);

        // 3. Build the working set, excluding oversized accounts.
        Map<String, AccountTargetRevenue__c> atrByKey = new Map<String, AccountTargetRevenue__c>();
        Set<Id> accountIds = new Set<Id>();
        Set<Id> yearParentIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : chunkAtrs) {
            if (atr.Account__c == null || atr.Year__c == null || atr.Month__c == null) continue;
            if (oversizedAccountIds.contains(atr.Account__c)) continue;  // ignored — see guard above
            atrByKey.put(buildKey(atr.Account__c, atr.Year__c.intValue(), atr.Month__c.intValue()), atr);
            accountIds.add(atr.Account__c);
            if (atr.Yearly_Account_Revenue__c != null) yearParentIds.add(atr.Yearly_Account_Revenue__c);
        }
        if (atrByKey.isEmpty()) return;

        // 4. Re-derive from the currently-Allocated opportunities (children queried per chunk).
        Set<String> excludedCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);

        for (Opportunity opp : [
            SELECT Id, Doctor__c, Company__c, Branch__c, finalValue__c,
                   Revenue_Type__c, companyId__c, VisitDate__c,
                   (SELECT Id, final_Value__c, Quantity, Product2.Product_Type__c FROM OpportunityLineItems)
            FROM Opportunity
            WHERE Revenue_Allocated__c = 'Allocated'
              AND RecordType.Name = 'Lms Visit'
              AND VisitDate__c >= :startDate
              AND VisitDate__c <  :endDate
              AND (Doctor__c IN :accountIds OR Company__c IN :accountIds OR Branch__c IN :accountIds)
        ]) {
            if (opp.finalValue__c == null || opp.VisitDate__c == null) continue;

            Decimal allowedRevenue = opp.finalValue__c;
            Decimal allowedTests = 0;
            for (OpportunityLineItem oli : safeLines(opp)) {
                String code = (oli.Product2 == null) ? null : oli.Product2.Product_Type__c;
                if (code != null && excludedCodes.contains(code)) {
                    allowedRevenue -= (oli.final_Value__c == null) ? 0 : oli.final_Value__c;
                } else {
                    allowedTests += (oli.Quantity == null) ? 0 : oli.Quantity;
                }
            }
            if (allowedRevenue < 0) allowedRevenue = 0;
            if (allowedTests   < 0) allowedTests   = 0;

            Integer yr = opp.VisitDate__c.year();
            Integer mo = opp.VisitDate__c.month();
            addToBucket(atrByKey.get(buildKey(opp.Doctor__c,  yr, mo)), allowedRevenue, allowedTests, opp.Revenue_Type__c, opp.companyId__c);
            addToBucket(atrByKey.get(buildKey(opp.Company__c, yr, mo)), allowedRevenue, allowedTests, opp.Revenue_Type__c, opp.companyId__c);
            addToBucket(atrByKey.get(buildKey(opp.Branch__c,  yr, mo)), allowedRevenue, allowedTests, opp.Revenue_Type__c, opp.companyId__c);
        }

        // 3. Persist. Bypass the AccountTargetRevenue__c rollup trigger: it re-derives the Year
        //    parents via LREngine and chokes on any orphaned month record (null Yearly_Account_Revenue__c)
        //    in the chunk, which would fail the WHOLE chunk's update. We recompute the Year parents
        //    ourselves below, so the trigger is redundant here anyway. This mirrors the bypass the
        //    rollup helper itself uses (AccountTargetRevenueBypass.skipRollup).
        try {
            AccountTargetRevenueBypass.skipRollup = true;
            logSaveErrors(Database.update(atrByKey.values(), false));
            recomputeYearRecords(yearParentIds);
        } finally {
            AccountTargetRevenueBypass.skipRollup = false;
        }
    }

    /**
     * Re-derives each affected Year ATR record as the sum of its child month records, so the
     * yearly totals stay consistent with the months this batch just recomputed. Runs with the
     * rollup trigger bypassed (caller's responsibility) to avoid recursive/!fragile rollups.
     * @param yearParentIds Year ATR record ids whose children were recomputed in this chunk
     */
    private static void recomputeYearRecords(Set<Id> yearParentIds) {
        if (yearParentIds == null || yearParentIds.isEmpty()) return;

        String fieldCsv = String.join(ROLLUP_FIELDS, ', ');
        Map<Id, AccountTargetRevenue__c> yearById = new Map<Id, AccountTargetRevenue__c>(
            (List<AccountTargetRevenue__c>) Database.query(
                'SELECT Id, ' + fieldCsv + ' FROM AccountTargetRevenue__c WHERE Id IN :yearParentIds'
            )
        );
        for (AccountTargetRevenue__c yearRec : yearById.values()) {
            for (String f : ROLLUP_FIELDS) yearRec.put(f, 0);
        }

        for (AccountTargetRevenue__c child : (List<AccountTargetRevenue__c>) Database.query(
                'SELECT Yearly_Account_Revenue__c, ' + fieldCsv +
                ' FROM AccountTargetRevenue__c WHERE Type__c = \'Month\' AND Yearly_Account_Revenue__c IN :yearParentIds')) {
            AccountTargetRevenue__c yearRec = yearById.get(child.Yearly_Account_Revenue__c);
            if (yearRec == null) continue;
            for (String f : ROLLUP_FIELDS) {
                Decimal yv = (Decimal) yearRec.get(f);
                Decimal cv = (Decimal) child.get(f);
                yearRec.put(f, (yv == null ? 0 : yv) + (cv == null ? 0 : cv));
            }
        }
        logSaveErrors(Database.update(yearById.values(), false));
    }

    private static void logSaveErrors(Database.SaveResult[] results) {
        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                for (Database.Error err : sr.getErrors()) {
                    System.debug(LoggingLevel.ERROR, 'RecalculateAccountRevenueBatch update failed: ' + err.getMessage());
                }
            }
        }
    }

    /**
     * @param bc batch context
     */
    public void finish(Database.BatchableContext bc) {
        System.debug('RecalculateAccountRevenueBatch finished: ' + bc.getJobId());
    }

    /**
     * Builds the account/year/month composite key used to match opportunities to ATR rows.
     * @param accountId account
     * @param year      visit year
     * @param month     visit month
     * @return composite key, or null when accountId is null
     */
    private static String buildKey(Id accountId, Integer year, Integer month) {
        if (accountId == null) return null;
        return String.valueOf(accountId) + '_' + year + '_' + month;
    }

    /**
     * Identifies accounts whose allocated-opp count in the period exceeds maxOppsPerAccountMonth,
     * so the caller can skip them before the bulk opp query would blow the row limit. Uses COUNT
     * aggregates (which count returned groups, not scanned rows, against governor limits), so this
     * is safe even for accounts with hundreds of thousands of opps. An account's opps are summed
     * across the Doctor/Company/Branch roles (a conservative over-estimate, which is the safe side).
     * @param accountIds candidate accounts in the chunk
     * @param startDate   inclusive period start
     * @param endDate     exclusive period end
     * @return accounts that must be skipped
     */
    private static Set<Id> findOversizedAccounts(Set<Id> accountIds, Date startDate, Date endDate) {
        Map<Id, Integer> countByAccount = new Map<Id, Integer>();
        for (String roleField : new List<String>{'Doctor__c', 'Company__c', 'Branch__c'}) {
            String soql =
                'SELECT ' + roleField + ' acc, COUNT(Id) cnt FROM Opportunity ' +
                'WHERE Revenue_Allocated__c = \'Allocated\' AND RecordType.Name = \'Lms Visit\' ' +
                '  AND VisitDate__c >= :startDate AND VisitDate__c < :endDate ' +
                '  AND ' + roleField + ' IN :accountIds ' +
                'GROUP BY ' + roleField;
            for (AggregateResult ar : (List<AggregateResult>) Database.query(soql)) {
                Id acc = (Id) ar.get('acc');
                if (acc == null) continue;
                Integer running = countByAccount.containsKey(acc) ? countByAccount.get(acc) : 0;
                countByAccount.put(acc, running + (Integer) ar.get('cnt'));
            }
        }
        Set<Id> oversized = new Set<Id>();
        for (Id acc : countByAccount.keySet()) {
            if (countByAccount.get(acc) > maxOppsPerAccountMonth) {
                oversized.add(acc);
                System.debug(LoggingLevel.WARN, 'RecalculateAccountRevenueBatch SKIPPING oversized account '
                    + acc + ' with ~' + countByAccount.get(acc) + ' allocated opps in ['
                    + startDate + ', ' + endDate + ') — exceeds maxOppsPerAccountMonth=' + maxOppsPerAccountMonth);
            }
        }
        return oversized;
    }

    private static List<OpportunityLineItem> safeLines(Opportunity opp) {
        return (opp.OpportunityLineItems == null)
            ? new List<OpportunityLineItem>()
            : opp.OpportunityLineItems;
    }

    /**
     * Loads the chunk's ATR rows with every recompute field and zeroes them in memory.
     * @param atrIds ATR record ids in the chunk
     * @return reset ATR records
     */
    private static List<AccountTargetRevenue__c> loadAndResetAtrs(Set<Id> atrIds) {
        List<AccountTargetRevenue__c> atrs = [
            SELECT Id, Account__c, Year__c, Month__c, Yearly_Account_Revenue__c,
                   Total_Revenue__c, Number_of_Visits__c, Number_of_Tests__c,
                   Walkin_Revenue__c, TotalWalkInVisits__c, TotalWalkInTests__c,
                   Corporate_Revenue__c, TotalCorporateVisits__c, TotalCorporateTests__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarNumberofvisits__c, AlMokhtabarNumberofTests__c,
                   AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c,
                   AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c,
                   AlBorg_Revenue__c, AlBorgNumberofVisits__c, AlBorgNumberofTests__c,
                   AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c,
                   AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c,
                   AlBorgscan_Revenue__c, AlBorgscanNumberofVisits__c, AlBorgscanNumberofTests__c,
                   AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c,
                   AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c
            FROM AccountTargetRevenue__c
            WHERE Id IN :atrIds
        ];
        for (AccountTargetRevenue__c atr : atrs) {
            atr.Total_Revenue__c = 0; atr.Number_of_Visits__c = 0; atr.Number_of_Tests__c = 0;
            atr.Walkin_Revenue__c = 0; atr.TotalWalkInVisits__c = 0; atr.TotalWalkInTests__c = 0;
            atr.Corporate_Revenue__c = 0; atr.TotalCorporateVisits__c = 0; atr.TotalCorporateTests__c = 0;
            atr.AlMokhtabar_Revenue__c = 0; atr.AlMokhtabarNumberofvisits__c = 0; atr.AlMokhtabarNumberofTests__c = 0;
            atr.AlMokhtabarWalkInRevenue__c = 0; atr.AlMokhtabarWalkInVisits__c = 0; atr.AlMokhtabarWalkInTests__c = 0;
            atr.AlMokhtabarCorporateRevenue__c = 0; atr.AlMokhtabarCorporateVisits__c = 0; atr.AlMokhtabarCorporateTests__c = 0;
            atr.AlBorg_Revenue__c = 0; atr.AlBorgNumberofVisits__c = 0; atr.AlBorgNumberofTests__c = 0;
            atr.AlBorgWalkInRevenue__c = 0; atr.AlBorgWalkInVisits__c = 0; atr.AlBorgWalkInTests__c = 0;
            atr.AlBorgCorporateRevenue__c = 0; atr.AlBorgCorporateVisits__c = 0; atr.AlBorgCorporateTests__c = 0;
            atr.AlBorgscan_Revenue__c = 0; atr.AlBorgscanNumberofVisits__c = 0; atr.AlBorgscanNumberofTests__c = 0;
            atr.AlBorgScanWalkInRevenue__c = 0; atr.AlBorgScanWalkInVisits__c = 0; atr.AlBorgScanWalkInTests__c = 0;
            atr.AlBorgScanCorporateRevenue__c = 0; atr.AlBorgScanCorporateVisits__c = 0; atr.AlBorgScanCorporateTests__c = 0;
        }
        return atrs;
    }

    /**
     * Adds a single opportunity's allowed revenue/tests to the matching ATR record's buckets.
     * Mirrors AllocateAccountRevenueBatch.calculateRevenue so allocate and recompute stay in lockstep.
     * @param atr           target ATR record (no-op when null — opp's account is outside this chunk)
     * @param finalValue    exclusion-adjusted revenue to add
     * @param testsCount    exclusion-adjusted test count to add
     * @param revenueType   'Walk-in' or 'Corp'
     * @param companyId     '10' Al Mokhtabar, '15' Al Borg, '20' Al Borg Scan
     */
    private static void addToBucket(AccountTargetRevenue__c atr, Decimal finalValue, Decimal testsCount, String revenueType, String companyId) {
        if (atr == null) return;
        if (testsCount == null) testsCount = 0;

        atr.Number_of_Visits__c += 1;
        atr.Number_of_Tests__c  += testsCount;
        atr.Total_Revenue__c    += finalValue;

        Boolean isWalkIn = (revenueType == WALK_IN);
        Boolean isCorp   = (revenueType == CORP);

        if (isWalkIn) {
            atr.Walkin_Revenue__c    += finalValue;
            atr.TotalWalkInVisits__c += 1;
            atr.TotalWalkInTests__c  += testsCount;
        } else if (isCorp) {
            atr.Corporate_Revenue__c    += finalValue;
            atr.TotalCorporateVisits__c += 1;
            atr.TotalCorporateTests__c  += testsCount;
        }

        if (companyId == AL_MOKHTABAR) {
            atr.AlMokhtabar_Revenue__c       += finalValue;
            atr.AlMokhtabarNumberofvisits__c += 1;
            atr.AlMokhtabarNumberofTests__c  += testsCount;
            if (isWalkIn) {
                atr.AlMokhtabarWalkInRevenue__c += finalValue;
                atr.AlMokhtabarWalkInVisits__c  += 1;
                atr.AlMokhtabarWalkInTests__c   += testsCount;
            } else if (isCorp) {
                atr.AlMokhtabarCorporateRevenue__c += finalValue;
                atr.AlMokhtabarCorporateVisits__c  += 1;
                atr.AlMokhtabarCorporateTests__c   += testsCount;
            }
        } else if (companyId == AL_BORG) {
            atr.AlBorg_Revenue__c       += finalValue;
            atr.AlBorgNumberofVisits__c += 1;
            atr.AlBorgNumberofTests__c  += testsCount;
            if (isWalkIn) {
                atr.AlBorgWalkInRevenue__c += finalValue;
                atr.AlBorgWalkInVisits__c  += 1;
                atr.AlBorgWalkInTests__c   += testsCount;
            } else if (isCorp) {
                atr.AlBorgCorporateRevenue__c += finalValue;
                atr.AlBorgCorporateVisits__c  += 1;
                atr.AlBorgCorporateTests__c   += testsCount;
            }
        } else if (companyId == AL_BORG_SCAN) {
            atr.AlBorgscan_Revenue__c       += finalValue;
            atr.AlBorgscanNumberofVisits__c += 1;
            atr.AlBorgscanNumberofTests__c  += testsCount;
            if (isWalkIn) {
                atr.AlBorgScanWalkInRevenue__c += finalValue;
                atr.AlBorgScanWalkInVisits__c  += 1;
                atr.AlBorgScanWalkInTests__c   += testsCount;
            } else if (isCorp) {
                atr.AlBorgScanCorporateRevenue__c += finalValue;
                atr.AlBorgScanCorporateVisits__c  += 1;
                atr.AlBorgScanCorporateTests__c   += testsCount;
            }
        }
    }
}