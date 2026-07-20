/**
 * @description Batch that populates AccountTargetRevenue__c.Working_Days__c and Holidays__c
 *              for one or more (Month__c, Year__c) combinations.
 *
 *              Working Days = Date.daysInMonth(year, month) - distinctHolidayDatesInMonth.
 *              Weekends are NOT excluded — this matches the MTD formula fields on the same
 *              object, whose numerators use DAY(TODAY()) (a calendar-day count).
 *
 *              Holiday dates are produced by HolidayRecurrenceUtility, which honors the full
 *              Holiday recurrence pattern (Daily, Weekly, Monthly, MonthlyNth, Yearly,
 *              YearlyNth) — not just non-recurring ActivityDate matches. This fixes the bug
 *              where recurring holidays whose seed ActivityDate fell outside the target month
 *              were silently dropped.
 *
 * Security:
 * - Class runs `with sharing` to respect org-wide sharing rules at row level.
 * - SOQL and DML run in system context (no FLS enforcement) because this is a system
 *   batch that admins or the schedule context invoke. Working_Days__c / Holidays__c may
 *   not be granted to all profiles, so enforcing FLS would block the batch from running.
 *
 * Usage:
 *   // Single month/year (manual / Anonymous Apex)
 *   Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2, 2026), 200);
 *
 *   // Whole calendar year (used by AccountTargetRevenueWorkingDaysScheduler)
 *   Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2026), 200);
 *
 * @author      Tony
 * @date        2026-04-08
 */
public with sharing class AccountTargetRevenueWorkingDaysBatch implements Database.Batchable<sObject>, Database.Stateful {

    private final Set<Integer> targetMonths;
    private final Set<Integer> targetYears;
    private final Set<String> targetYearMonthKeys; // "YYYY-MM"

    // Precomputed in start(), reused in execute()
    private Map<String, Integer> workingDaysByYearMonth;
    private Map<String, Integer> holidayCountByYearMonth;

    /**
     * @description Single month/year constructor — kept for ad-hoc Anonymous Apex and tests.
     * @param month 1..12
     * @param year  4-digit year
     */
    public AccountTargetRevenueWorkingDaysBatch(Integer month, Integer year) {
        System.debug('AccountTargetRevenueWorkingDaysBatch ctor(month, year) START - month=' + month + ', year=' + year);
        if (month == null || month < 1 || month > 12) {
            throw new IllegalArgumentException('Month must be between 1 and 12. Got: ' + month);
        }
        if (year == null || year < 1900) {
            throw new IllegalArgumentException('Year must be a valid 4-digit year. Got: ' + year);
        }
        this.targetMonths = new Set<Integer>{ month };
        this.targetYears = new Set<Integer>{ year };
        this.targetYearMonthKeys = new Set<String>{ buildKey(year, month) };
    }

    /**
     * @description Whole-year constructor — recomputes all 12 months for the given year.
     *              Used by the monthly Schedulable so a single batch run keeps the entire
     *              current year in sync (newly-added recurring holidays propagate).
     * @param year 4-digit year
     */
    public AccountTargetRevenueWorkingDaysBatch(Integer year) {
        System.debug('AccountTargetRevenueWorkingDaysBatch ctor(year) START - year=' + year);
        if (year == null || year < 1900) {
            throw new IllegalArgumentException('Year must be a valid 4-digit year. Got: ' + year);
        }
        this.targetYears = new Set<Integer>{ year };
        this.targetMonths = new Set<Integer>();
        this.targetYearMonthKeys = new Set<String>();
        for (Integer m = 1; m <= 12; m++) {
            this.targetMonths.add(m);
            this.targetYearMonthKeys.add(buildKey(year, m));
        }
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('AccountTargetRevenueWorkingDaysBatch.start START - targetYearMonthKeys=' + this.targetYearMonthKeys);

        // Precompute working days / holiday count per (year, month) using HolidayRecurrenceUtility
        precomputePerMonthCounts();

        // Bind variables (used by Database.getQueryLocator)
        Set<Integer> monthsBind = this.targetMonths;
        Set<Integer> yearsBind = this.targetYears;

        return Database.getQueryLocator([
            SELECT Id, Month__c, Year__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c IN :monthsBind
              AND Year__c IN :yearsBind
        ]);
    }

    public void execute(Database.BatchableContext bc, List<sObject> scope) {
        System.debug('AccountTargetRevenueWorkingDaysBatch.execute START - scope.size=' + (scope == null ? 0 : scope.size()));
        if (scope == null || scope.isEmpty()) {
            return;
        }
        // Defensive: in normal batch flow start() always precomputes the maps. The
        // empty-scope unit test calls execute() directly, so guard against that path.
        if (this.workingDaysByYearMonth == null) {
            return;
        }

        List<AccountTargetRevenue__c> atrToUpdate = new List<AccountTargetRevenue__c>();
        for (sObject so : scope) {
            AccountTargetRevenue__c atr = (AccountTargetRevenue__c) so;
            if (atr.Month__c == null || atr.Year__c == null) {
                continue;
            }
            String key = buildKey(atr.Year__c.intValue(), atr.Month__c.intValue());
            // Defensive: if a row's (year, month) is not in our precomputed map, skip it.
            // This shouldn't happen because the SOQL filter constrains scope to our targets.
            if (!this.workingDaysByYearMonth.containsKey(key)) {
                continue;
            }
            atr.Working_Days__c = this.workingDaysByYearMonth.get(key);
            atr.Holidays__c = this.holidayCountByYearMonth.get(key);
            atrToUpdate.add(atr);
        }

        if (atrToUpdate.isEmpty()) {
            return;
        }

        try {
            Database.SaveResult[] results = Database.update(atrToUpdate, false);
            List<String> errorMessages = new List<String>();
            for (Integer i = 0; i < results.size(); i++) {
                Database.SaveResult sr = results[i];
                if (!sr.isSuccess()) {
                    String recordId = String.valueOf(atrToUpdate[i].Id);
                    for (Database.Error err : sr.getErrors()) {
                        String msg = recordId + ': ' + err.getStatusCode() + ' - ' + err.getMessage();
                        errorMessages.add(msg);
                        System.debug(LoggingLevel.ERROR,
                            'AccountTargetRevenueWorkingDaysBatch.execute - failed to update ' + msg);
                    }
                }
            }
            // In test context surface the first error so the failure mode is visible
            if (Test.isRunningTest() && !errorMessages.isEmpty()) {
                throw new BatchExecutionException('Batch update failed: ' + String.join(errorMessages, '; '));
            }
        } catch (BatchExecutionException bee) {
            throw bee;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR,
                'AccountTargetRevenueWorkingDaysBatch.execute ERROR: ' + e.getMessage() +
                ' | ' + e.getStackTraceString());
            if (Test.isRunningTest()) {
                throw e;
            }
        }
    }

    /** Custom exception used to surface partial-success failures during tests. */
    public class BatchExecutionException extends Exception {}

    public void finish(Database.BatchableContext bc) {
        System.debug('AccountTargetRevenueWorkingDaysBatch.finish END - targetYearMonthKeys=' + this.targetYearMonthKeys);
    }

    // ---------- Computation ----------

    /**
     * @description Builds workingDaysByYearMonth and holidayCountByYearMonth maps once,
     *              using a single SOQL query against the Holiday object that returns both
     *              non-recurring rows inside the broad window and ALL recurring rows
     *              (recurrence is evaluated in code via HolidayRecurrenceUtility).
     */
    @TestVisible
    private void precomputePerMonthCounts() {
        System.debug('precomputePerMonthCounts START - targetYearMonthKeys=' + this.targetYearMonthKeys);
        this.workingDaysByYearMonth = new Map<String, Integer>();
        this.holidayCountByYearMonth = new Map<String, Integer>();

        if (this.targetYearMonthKeys.isEmpty()) {
            return;
        }

        // Compute the broad window covering all target months
        Date broadStart = null;
        Date broadEnd = null;
        for (Integer y : this.targetYears) {
            for (Integer m : this.targetMonths) {
                Date mStart = Date.newInstance(y, m, 1);
                Date mEnd = Date.newInstance(y, m, Date.daysInMonth(y, m));
                if (broadStart == null || mStart < broadStart) broadStart = mStart;
                if (broadEnd == null || mEnd > broadEnd) broadEnd = mEnd;
            }
        }

        // Query holidays: any IsRecurrence=true (we evaluate them in code), plus any
        // non-recurring whose ActivityDate falls inside the broad window.
        List<Holiday> holidays = [
            SELECT Id, ActivityDate, IsRecurrence, RecurrenceStartDate, RecurrenceEndDateOnly,
                   RecurrenceType, RecurrenceInterval, RecurrenceDayOfWeekMask,
                   RecurrenceDayOfMonth, RecurrenceMonthOfYear, RecurrenceInstance
            FROM Holiday
            WHERE IsRecurrence = true
               OR (ActivityDate >= :broadStart AND ActivityDate <= :broadEnd)
        ];
        System.debug('precomputePerMonthCounts - holidays fetched: ' + holidays.size());

        // For each target (year, month), expand holidays into the actual dates inside that month
        for (Integer y : this.targetYears) {
            for (Integer m : this.targetMonths) {
                Date mStart = Date.newInstance(y, m, 1);
                Date mEnd = Date.newInstance(y, m, Date.daysInMonth(y, m));
                Set<Date> holidayDates = HolidayRecurrenceUtility.expandHolidayDates(holidays, mStart, mEnd);
                Integer totalDays = Date.daysInMonth(y, m);
                Integer holidayCount = holidayDates.size();
                Integer workingDays = totalDays - holidayCount;
                if (workingDays < 0) workingDays = 0;
                String key = buildKey(y, m);
                this.workingDaysByYearMonth.put(key, workingDays);
                this.holidayCountByYearMonth.put(key, holidayCount);
            }
        }
        System.debug('precomputePerMonthCounts END - workingDaysByYearMonth=' + this.workingDaysByYearMonth);
    }

    /**
     * @description Builds the canonical "YYYY-MM" key for a (year, month) pair.
     */
    @TestVisible
    private static String buildKey(Integer year, Integer month) {
        String mStr = String.valueOf(month);
        if (mStr.length() == 1) mStr = '0' + mStr;
        return String.valueOf(year) + '-' + mStr;
    }
}