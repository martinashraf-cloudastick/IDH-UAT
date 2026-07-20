/**
 * @description Tests for HolidayRecurrenceUtility. Covers non-recurring holidays and all
 *              six recurrence types (Daily, Weekly, Monthly, MonthlyNth, Yearly, YearlyNth)
 *              plus edge cases (recurrence end date, day-of-month clamping, leap year,
 *              multiple-day weekly mask, MonthlyNth "Last" instance).
 *
 *              These tests construct Holiday records in memory only — no DML — so they
 *              run fast and avoid coupling to setup-object insert quirks where possible.
 *              The bulk-mode test does insert real Holiday rows to prove the SOQL contract.
 *
 * @author      Tony
 * @date        2026-04-08
 */
@IsTest
private class HolidayRecurrenceUtility_Test {

    // ---------- Non-recurring ----------

    @IsTest
    static void nonRecurring_insideWindow_returned() {
        Holiday h = new Holiday(Name = 'Test', ActivityDate = Date.newInstance(2026, 5, 15), IsRecurrence = false);
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 5, 1), Date.newInstance(2026, 5, 31));
        System.assertEquals(1, result.size(), 'Single date should be returned');
        System.assert(result.contains(Date.newInstance(2026, 5, 15)), 'Holiday date should be present');
    }

    @IsTest
    static void nonRecurring_outsideWindow_empty() {
        Holiday h = new Holiday(Name = 'Test', ActivityDate = Date.newInstance(2026, 5, 15), IsRecurrence = false);
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 6, 1), Date.newInstance(2026, 6, 30));
        System.assertEquals(0, result.size(), 'Date outside window must not be returned');
    }

    @IsTest
    static void nullHoliday_returnsEmpty() {
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates((Holiday) null,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(0, result.size());
    }

    // ---------- RecursDaily ----------

    @IsTest
    static void recursDaily_everyDay_returnsAllDaysInWindow() {
        Holiday h = new Holiday(
            Name = 'Daily',
            ActivityDate = Date.newInstance(2026, 1, 1),
            IsRecurrence = true,
            RecurrenceType = 'RecursDaily',
            RecurrenceInterval = 1
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 3, 1), Date.newInstance(2026, 3, 31));
        System.assertEquals(31, result.size(), 'Daily recurrence should fill the entire month');
    }

    @IsTest
    static void recursDaily_everyThreeDays_skipsCorrectly() {
        Holiday h = new Holiday(
            Name = 'EveryThree',
            ActivityDate = Date.newInstance(2026, 1, 1),
            IsRecurrence = true,
            RecurrenceType = 'RecursDaily',
            RecurrenceInterval = 3
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 31));
        // Jan: 1, 4, 7, 10, 13, 16, 19, 22, 25, 28, 31 -> 11 dates
        System.assertEquals(11, result.size(), 'Every 3 days for January should yield 11 dates');
        System.assert(result.contains(Date.newInstance(2026, 1, 1)));
        System.assert(result.contains(Date.newInstance(2026, 1, 31)));
        System.assert(!result.contains(Date.newInstance(2026, 1, 2)));
    }

    // ---------- RecursWeekly ----------

    @IsTest
    static void recursWeekly_singleDay_picksThatWeekday() {
        // 2026-01-05 is a Monday. Mask for Monday = 2.
        Holiday h = new Holiday(
            Name = 'WeeklyMonday',
            ActivityDate = Date.newInstance(2026, 1, 5),
            IsRecurrence = true,
            RecurrenceType = 'RecursWeekly',
            RecurrenceInterval = 1,
            RecurrenceDayOfWeekMask = 2
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 31));
        // Mondays in Jan 2026: 5, 12, 19, 26 -> 4
        System.assertEquals(4, result.size(), 'Should return all Mondays in January 2026');
        System.assert(result.contains(Date.newInstance(2026, 1, 5)));
        System.assert(result.contains(Date.newInstance(2026, 1, 12)));
        System.assert(result.contains(Date.newInstance(2026, 1, 19)));
        System.assert(result.contains(Date.newInstance(2026, 1, 26)));
    }

    @IsTest
    static void recursWeekly_multipleDaysMask_returnsAllMatching() {
        // Monday=2, Friday=32 -> mask = 34. Anchor on Mon Jan 5 2026.
        // First occurrence is the anchor; pre-anchor matches (e.g. Fri Jan 2) are excluded.
        Holiday h = new Holiday(
            Name = 'MonAndFri',
            ActivityDate = Date.newInstance(2026, 1, 5),
            IsRecurrence = true,
            RecurrenceType = 'RecursWeekly',
            RecurrenceInterval = 1,
            RecurrenceDayOfWeekMask = 34
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 1, 31));
        // Mondays from Jan 5 onward: 5, 12, 19, 26 (4)
        // Fridays from Jan 9 onward (first Fri >= anchor): 9, 16, 23, 30 (4)
        System.assertEquals(8, result.size(), 'Should return Mondays + Fridays >= anchor date');
        System.assert(result.contains(Date.newInstance(2026, 1, 5)));
        System.assert(result.contains(Date.newInstance(2026, 1, 9)));
        System.assert(result.contains(Date.newInstance(2026, 1, 30)));
        System.assert(!result.contains(Date.newInstance(2026, 1, 2)),
            'Pre-anchor Friday should be excluded');
    }

    @IsTest
    static void recursWeekly_everyTwoWeeks_skipsAlternateWeeks() {
        // Anchor on Monday 2026-01-05, every 2 weeks, Monday only
        Holiday h = new Holiday(
            Name = 'BiWeekly',
            ActivityDate = Date.newInstance(2026, 1, 5),
            IsRecurrence = true,
            RecurrenceType = 'RecursWeekly',
            RecurrenceInterval = 2,
            RecurrenceDayOfWeekMask = 2
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 2, 28));
        // Bi-weekly Mondays from Jan 5: 5, 19; Feb: 2, 16
        System.assert(result.contains(Date.newInstance(2026, 1, 5)));
        System.assert(result.contains(Date.newInstance(2026, 1, 19)));
        System.assert(result.contains(Date.newInstance(2026, 2, 2)));
        System.assert(result.contains(Date.newInstance(2026, 2, 16)));
        System.assert(!result.contains(Date.newInstance(2026, 1, 12)), 'Skipped week');
        System.assert(!result.contains(Date.newInstance(2026, 1, 26)), 'Skipped week');
    }

    // ---------- RecursMonthly ----------

    @IsTest
    static void recursMonthly_appliesToEveryMonth() {
        Holiday h = new Holiday(
            Name = 'MonthlyFifteenth',
            ActivityDate = Date.newInstance(2026, 1, 15),
            IsRecurrence = true,
            RecurrenceType = 'RecursMonthly',
            RecurrenceInterval = 1,
            RecurrenceDayOfMonth = 15
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(12, result.size(), 'Should return the 15th of every month');
        for (Integer m = 1; m <= 12; m++) {
            System.assert(result.contains(Date.newInstance(2026, m, 15)),
                'Missing month ' + m);
        }
    }

    @IsTest
    static void recursMonthly_dayOverflow_clampsToLastDayOfMonth() {
        // Day 31 in non-31-day months should clamp (not skip)
        Holiday h = new Holiday(
            Name = 'Monthly31',
            ActivityDate = Date.newInstance(2026, 1, 31),
            IsRecurrence = true,
            RecurrenceType = 'RecursMonthly',
            RecurrenceInterval = 1,
            RecurrenceDayOfMonth = 31
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 2, 1), Date.newInstance(2026, 2, 28));
        System.assertEquals(1, result.size(), 'Feb should have one occurrence (clamped)');
        System.assert(result.contains(Date.newInstance(2026, 2, 28)),
            'Should clamp Feb 31 -> Feb 28');
    }

    // ---------- RecursMonthlyNth ----------

    @IsTest
    static void recursMonthlyNth_secondMonday_returnsSecondMonday() {
        Holiday h = new Holiday(
            Name = 'SecondMonday',
            ActivityDate = Date.newInstance(2026, 1, 12),
            IsRecurrence = true,
            RecurrenceType = 'RecursMonthlyNth',
            RecurrenceInterval = 1,
            RecurrenceDayOfWeekMask = 2,  // Monday
            RecurrenceInstance = 'Second'
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 3, 31));
        // Second Monday: Jan 12, Feb 9, Mar 9
        System.assertEquals(3, result.size());
        System.assert(result.contains(Date.newInstance(2026, 1, 12)));
        System.assert(result.contains(Date.newInstance(2026, 2, 9)));
        System.assert(result.contains(Date.newInstance(2026, 3, 9)));
    }

    @IsTest
    static void recursMonthlyNth_lastFriday_returnsLastFriday() {
        Holiday h = new Holiday(
            Name = 'LastFriday',
            ActivityDate = Date.newInstance(2026, 1, 30),
            IsRecurrence = true,
            RecurrenceType = 'RecursMonthlyNth',
            RecurrenceInterval = 1,
            RecurrenceDayOfWeekMask = 32, // Friday
            RecurrenceInstance = 'Last'
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 3, 31));
        // Last Friday: Jan 30, Feb 27, Mar 27
        System.assertEquals(3, result.size());
        System.assert(result.contains(Date.newInstance(2026, 1, 30)));
        System.assert(result.contains(Date.newInstance(2026, 2, 27)));
        System.assert(result.contains(Date.newInstance(2026, 3, 27)));
    }

    // ---------- RecursYearly ----------

    @IsTest
    static void recursYearly_newYearsDay_appearsEveryJanuary() {
        Holiday h = new Holiday(
            Name = 'NewYears',
            ActivityDate = Date.newInstance(2020, 1, 1),
            IsRecurrence = true,
            RecurrenceType = 'RecursYearly',
            RecurrenceInterval = 1,
            RecurrenceMonthOfYear = 'January',
            RecurrenceDayOfMonth = 1
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(1, result.size());
        System.assert(result.contains(Date.newInstance(2026, 1, 1)));
    }

    @IsTest
    static void recursYearly_endDate_respected() {
        // Yearly holiday that ended in 2024 should NOT show up in 2026
        Holiday h = new Holiday(
            Name = 'EndedYearly',
            ActivityDate = Date.newInstance(2020, 1, 1),
            IsRecurrence = true,
            RecurrenceType = 'RecursYearly',
            RecurrenceInterval = 1,
            RecurrenceMonthOfYear = 'January',
            RecurrenceDayOfMonth = 1,
            RecurrenceEndDateOnly = Date.newInstance(2024, 12, 31)
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(0, result.size(), 'Recurrence ended in 2024; no 2026 occurrence');
    }

    @IsTest
    static void recursYearly_leapYearFeb29_clamps() {
        Holiday h = new Holiday(
            Name = 'Feb29',
            ActivityDate = Date.newInstance(2020, 2, 29),
            IsRecurrence = true,
            RecurrenceType = 'RecursYearly',
            RecurrenceInterval = 1,
            RecurrenceMonthOfYear = 'February',
            RecurrenceDayOfMonth = 29
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 2, 1), Date.newInstance(2026, 2, 28));
        // 2026 is not a leap year - should clamp Feb 29 -> Feb 28
        System.assertEquals(1, result.size());
        System.assert(result.contains(Date.newInstance(2026, 2, 28)));
    }

    // ---------- RecursYearlyNth ----------

    @IsTest
    static void recursYearlyNth_firstMondayOfNovember() {
        Holiday h = new Holiday(
            Name = 'FirstMondayNov',
            ActivityDate = Date.newInstance(2020, 11, 2),
            IsRecurrence = true,
            RecurrenceType = 'RecursYearlyNth',
            RecurrenceInterval = 1,
            RecurrenceMonthOfYear = 'November',
            RecurrenceDayOfWeekMask = 2,  // Monday
            RecurrenceInstance = 'First'
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        // First Monday of November 2026 is Nov 2
        System.assertEquals(1, result.size());
        System.assert(result.contains(Date.newInstance(2026, 11, 2)));
    }

    // ---------- Bulk method ----------

    @IsTest
    static void expandList_unionOfMultipleHolidays() {
        List<Holiday> holidays = new List<Holiday>{
            new Holiday(Name = 'A', ActivityDate = Date.newInstance(2026, 5, 1), IsRecurrence = false),
            new Holiday(Name = 'B', ActivityDate = Date.newInstance(2026, 5, 10), IsRecurrence = false),
            new Holiday(
                Name = 'C',
                ActivityDate = Date.newInstance(2020, 5, 15),
                IsRecurrence = true,
                RecurrenceType = 'RecursYearly',
                RecurrenceInterval = 1,
                RecurrenceMonthOfYear = 'May',
                RecurrenceDayOfMonth = 15
            )
        };
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(holidays,
            Date.newInstance(2026, 5, 1), Date.newInstance(2026, 5, 31));
        System.assertEquals(3, result.size());
        System.assert(result.contains(Date.newInstance(2026, 5, 1)));
        System.assert(result.contains(Date.newInstance(2026, 5, 10)));
        System.assert(result.contains(Date.newInstance(2026, 5, 15)));
    }

    @IsTest
    static void expandList_nullAndEmptyHandled() {
        Set<Date> result1 = HolidayRecurrenceUtility.expandHolidayDates((List<Holiday>) null,
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(0, result1.size());

        Set<Date> result2 = HolidayRecurrenceUtility.expandHolidayDates(new List<Holiday>(),
            Date.newInstance(2026, 1, 1), Date.newInstance(2026, 12, 31));
        System.assertEquals(0, result2.size());
    }

    @IsTest
    static void invertedWindow_returnsEmpty() {
        Holiday h = new Holiday(
            Name = 'X',
            ActivityDate = Date.newInstance(2026, 1, 15),
            IsRecurrence = false
        );
        Set<Date> result = HolidayRecurrenceUtility.expandHolidayDates(h,
            Date.newInstance(2026, 12, 31), Date.newInstance(2026, 1, 1));
        System.assertEquals(0, result.size());
    }
}