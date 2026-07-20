/**
 * @description Expands a standard Salesforce Holiday record into the actual set of dates
 *              it produces inside a date window, honoring all six recurrence types
 *              (RecursDaily, RecursWeekly, RecursMonthly, RecursMonthlyNth,
 *              RecursYearly, RecursYearlyNth) plus non-recurring single-date holidays.
 *
 *              The standard Holiday object stores ActivityDate as the seed/first occurrence
 *              for recurring holidays. Filtering Holiday SOQL on ActivityDate alone misses
 *              every future occurrence of a recurring holiday. This utility solves that by
 *              evaluating the recurrence pattern in Apex and returning the dates that
 *              actually fall inside the caller's window.
 *
 *              No SOQL or DML inside — pure computation. Bulk-safe.
 *
 * @author      Tony
 * @date        2026-04-08
 */
public with sharing class HolidayRecurrenceUtility {

    // Day-of-week index: 0 = Sunday, 1 = Monday, ..., 6 = Saturday
    // Holiday.RecurrenceDayOfWeekMask uses: Sunday=1, Monday=2, Tuesday=4,
    // Wednesday=8, Thursday=16, Friday=32, Saturday=64
    private static final Map<Integer, Integer> DOW_INDEX_TO_MASK_BIT = new Map<Integer, Integer>{
        0 => 1,
        1 => 2,
        2 => 4,
        3 => 8,
        4 => 16,
        5 => 32,
        6 => 64
    };

    private static final Map<String, Integer> MONTH_NAME_TO_INT = new Map<String, Integer>{
        'January' => 1, 'February' => 2, 'March' => 3, 'April' => 4,
        'May' => 5, 'June' => 6, 'July' => 7, 'August' => 8,
        'September' => 9, 'October' => 10, 'November' => 11, 'December' => 12
    };

    private static final Map<String, Integer> INSTANCE_TO_NTH = new Map<String, Integer>{
        'First' => 1, 'Second' => 2, 'Third' => 3, 'Fourth' => 4
        // 'Last' is handled separately
    };

    private static final Date FAR_FUTURE = Date.newInstance(9999, 12, 31);

    /**
     * @description Expand a list of Holiday records into the union set of dates that
     *              fall inside the [windowStart, windowEnd] inclusive window.
     * @param holidays    Holidays already queried by the caller. Should include all
     *                    Holidays where IsRecurrence = true OR ActivityDate is inside the window.
     * @param windowStart Inclusive lower bound of the window.
     * @param windowEnd   Inclusive upper bound of the window.
     * @return            Set of unique Dates representing every holiday occurrence inside the window.
     */
    public static Set<Date> expandHolidayDates(List<Holiday> holidays, Date windowStart, Date windowEnd) {
        System.debug('HolidayRecurrenceUtility.expandHolidayDates(List) START - holidays=' +
            (holidays == null ? 0 : holidays.size()) + ', window=' + windowStart + '..' + windowEnd);
        Set<Date> result = new Set<Date>();
        if (holidays == null || holidays.isEmpty() || windowStart == null || windowEnd == null || windowStart > windowEnd) {
            return result;
        }
        for (Holiday h : holidays) {
            result.addAll(expandHolidayDates(h, windowStart, windowEnd));
        }
        System.debug('HolidayRecurrenceUtility.expandHolidayDates(List) END - resultDates=' + result.size());
        return result;
    }

    /**
     * @description Expand a single Holiday into the dates it produces inside the window.
     * @param h           The Holiday record. Query at minimum: ActivityDate, IsRecurrence,
     *                    RecurrenceStartDate, RecurrenceEndDateOnly, RecurrenceType,
     *                    RecurrenceInterval, RecurrenceDayOfWeekMask, RecurrenceDayOfMonth,
     *                    RecurrenceMonthOfYear, RecurrenceInstance.
     * @param windowStart Inclusive lower bound.
     * @param windowEnd   Inclusive upper bound.
     * @return            Set of dates inside the window where this holiday occurs.
     */
    public static Set<Date> expandHolidayDates(Holiday h, Date windowStart, Date windowEnd) {
        Set<Date> result = new Set<Date>();
        if (h == null || windowStart == null || windowEnd == null || windowStart > windowEnd) {
            return result;
        }

        // Non-recurring: single date stored on ActivityDate
        if (h.IsRecurrence != true) {
            if (h.ActivityDate != null && h.ActivityDate >= windowStart && h.ActivityDate <= windowEnd) {
                result.add(h.ActivityDate);
            }
            return result;
        }

        // Recurring: anchor is RecurrenceStartDate (required for recurring Holiday rows).
        // Fall back to ActivityDate if RecurrenceStartDate is somehow null.
        Date effectiveStart = (h.RecurrenceStartDate != null) ? h.RecurrenceStartDate : h.ActivityDate;
        if (effectiveStart == null) {
            return result;
        }
        Date effectiveEnd = (h.RecurrenceEndDateOnly != null) ? h.RecurrenceEndDateOnly : FAR_FUTURE;

        // Recurrence end happened before the window starts -> nothing to do
        if (effectiveEnd < windowStart) {
            return result;
        }
        // Recurrence hasn't started by the window's end -> nothing to do
        if (effectiveStart > windowEnd) {
            return result;
        }

        Date scanStart = (effectiveStart > windowStart) ? effectiveStart : windowStart;
        Date scanEnd = (effectiveEnd < windowEnd) ? effectiveEnd : windowEnd;

        Integer interval = (h.RecurrenceInterval != null && h.RecurrenceInterval > 0) ? h.RecurrenceInterval : 1;
        String type = h.RecurrenceType;

        if (type == 'RecursDaily') {
            expandDaily(effectiveStart, scanStart, scanEnd, interval, result);
        } else if (type == 'RecursWeekly') {
            expandWeekly(effectiveStart, scanStart, scanEnd, interval, h.RecurrenceDayOfWeekMask, result);
        } else if (type == 'RecursMonthly') {
            expandMonthly(effectiveStart, scanStart, scanEnd, interval, h.RecurrenceDayOfMonth, result);
        } else if (type == 'RecursMonthlyNth') {
            expandMonthlyNth(effectiveStart, scanStart, scanEnd, interval,
                h.RecurrenceDayOfWeekMask, h.RecurrenceInstance, result);
        } else if (type == 'RecursYearly') {
            expandYearly(effectiveStart, scanStart, scanEnd, interval,
                h.RecurrenceMonthOfYear, h.RecurrenceDayOfMonth, result);
        } else if (type == 'RecursYearlyNth') {
            expandYearlyNth(effectiveStart, scanStart, scanEnd, interval,
                h.RecurrenceMonthOfYear, h.RecurrenceDayOfWeekMask, h.RecurrenceInstance, result);
        }

        return result;
    }

    // ---------- Per-recurrence-type expanders ----------

    private static void expandDaily(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval, Set<Date> out) {
        // Walk forward from effectiveStart by `interval` days, skipping efficiently to scanStart
        Date d = effectiveStart;
        if (d < scanStart) {
            Integer gap = d.daysBetween(scanStart); // positive
            // Number of intervals to advance to land on or after scanStart
            Integer steps = (gap + interval - 1) / interval;
            d = d.addDays(steps * interval);
        }
        while (d <= scanEnd) {
            out.add(d);
            d = d.addDays(interval);
        }
    }

    private static void expandWeekly(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval,
                                     Integer mask, Set<Date> out) {
        Set<Integer> dowIndices = bitmaskToDowIndices(mask);
        if (dowIndices.isEmpty()) {
            return;
        }
        // Treat the recurrence as anchored on effectiveStart's week.
        // Each cycle starts every (interval * 7) days from effectiveStart.
        Date cycleStart = effectiveStart;
        // Skip cycles that end before scanStart
        if (cycleStart.addDays(6) < scanStart) {
            Integer gapDays = cycleStart.daysBetween(scanStart) - 6;
            if (gapDays < 0) gapDays = 0;
            Integer cycleLen = 7 * interval;
            Integer cycles = (gapDays + cycleLen - 1) / cycleLen;
            cycleStart = cycleStart.addDays(cycles * cycleLen);
        }
        while (cycleStart <= scanEnd) {
            for (Integer i = 0; i < 7; i++) {
                Date day = cycleStart.addDays(i);
                if (day < scanStart || day > scanEnd) continue;
                if (dowIndices.contains(getDayOfWeekIndex(day))) {
                    out.add(day);
                }
            }
            cycleStart = cycleStart.addDays(7 * interval);
        }
    }

    private static void expandMonthly(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval,
                                      Integer dayOfMonth, Set<Date> out) {
        Integer dom = (dayOfMonth != null) ? dayOfMonth : effectiveStart.day();
        Integer year = effectiveStart.year();
        Integer month = effectiveStart.month();
        // Walk forward by interval months until we reach scanStart's month (or pass it)
        Date occurrence = clampDayInMonth(year, month, dom);
        while (occurrence < scanStart) {
            month += interval;
            while (month > 12) { month -= 12; year += 1; }
            occurrence = clampDayInMonth(year, month, dom);
            if (year > scanEnd.year() + 1) break; // safety
        }
        while (occurrence <= scanEnd) {
            out.add(occurrence);
            month += interval;
            while (month > 12) { month -= 12; year += 1; }
            occurrence = clampDayInMonth(year, month, dom);
        }
    }

    private static void expandMonthlyNth(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval,
                                         Integer mask, String instance, Set<Date> out) {
        Set<Integer> dowIndices = bitmaskToDowIndices(mask);
        if (dowIndices.isEmpty() || String.isBlank(instance)) {
            return;
        }
        Integer year = effectiveStart.year();
        Integer month = effectiveStart.month();
        Date occurrence = nthWeekdayOfMonth(year, month, dowIndices, instance);
        while (occurrence != null && occurrence < scanStart) {
            month += interval;
            while (month > 12) { month -= 12; year += 1; }
            occurrence = nthWeekdayOfMonth(year, month, dowIndices, instance);
            if (year > scanEnd.year() + 1) break;
        }
        while (occurrence != null && occurrence <= scanEnd) {
            out.add(occurrence);
            month += interval;
            while (month > 12) { month -= 12; year += 1; }
            occurrence = nthWeekdayOfMonth(year, month, dowIndices, instance);
        }
    }

    private static void expandYearly(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval,
                                     String monthName, Integer dayOfMonth, Set<Date> out) {
        Integer m = monthNameToInt(monthName);
        if (m == null) m = effectiveStart.month();
        Integer dom = (dayOfMonth != null) ? dayOfMonth : effectiveStart.day();
        Integer year = effectiveStart.year();
        Date occurrence = clampDayInMonth(year, m, dom);
        while (occurrence < scanStart) {
            year += interval;
            occurrence = clampDayInMonth(year, m, dom);
            if (year > scanEnd.year() + interval) break;
        }
        while (occurrence <= scanEnd) {
            out.add(occurrence);
            year += interval;
            occurrence = clampDayInMonth(year, m, dom);
        }
    }

    private static void expandYearlyNth(Date effectiveStart, Date scanStart, Date scanEnd, Integer interval,
                                        String monthName, Integer mask, String instance, Set<Date> out) {
        Set<Integer> dowIndices = bitmaskToDowIndices(mask);
        Integer m = monthNameToInt(monthName);
        if (m == null) m = effectiveStart.month();
        if (dowIndices.isEmpty() || String.isBlank(instance)) {
            return;
        }
        Integer year = effectiveStart.year();
        Date occurrence = nthWeekdayOfMonth(year, m, dowIndices, instance);
        while (occurrence != null && occurrence < scanStart) {
            year += interval;
            occurrence = nthWeekdayOfMonth(year, m, dowIndices, instance);
            if (year > scanEnd.year() + interval) break;
        }
        while (occurrence != null && occurrence <= scanEnd) {
            out.add(occurrence);
            year += interval;
            occurrence = nthWeekdayOfMonth(year, m, dowIndices, instance);
        }
    }

    // ---------- Helpers ----------

    /**
     * @description Returns the day-of-week index for a Date. 0 = Sunday, 6 = Saturday.
     */
    @TestVisible
    private static Integer getDayOfWeekIndex(Date d) {
        DateTime dt = DateTime.newInstanceGmt(d, Time.newInstance(0, 0, 0, 0));
        String name = dt.formatGmt('EEEE');
        Map<String, Integer> idx = new Map<String, Integer>{
            'Sunday' => 0, 'Monday' => 1, 'Tuesday' => 2, 'Wednesday' => 3,
            'Thursday' => 4, 'Friday' => 5, 'Saturday' => 6
        };
        Integer i = idx.get(name);
        return (i == null) ? 0 : i;
    }

    /**
     * @description Decodes Holiday.RecurrenceDayOfWeekMask into a Set of day-of-week indices.
     */
    @TestVisible
    private static Set<Integer> bitmaskToDowIndices(Integer mask) {
        Set<Integer> result = new Set<Integer>();
        if (mask == null || mask <= 0) {
            return result;
        }
        for (Integer dowIdx : DOW_INDEX_TO_MASK_BIT.keySet()) {
            Integer bit = DOW_INDEX_TO_MASK_BIT.get(dowIdx);
            if ((mask & bit) == bit) {
                result.add(dowIdx);
            }
        }
        return result;
    }

    /**
     * @description Translates 'January'..'December' to 1..12. Returns null if unknown.
     */
    @TestVisible
    private static Integer monthNameToInt(String name) {
        if (String.isBlank(name)) return null;
        return MONTH_NAME_TO_INT.get(name);
    }

    /**
     * @description Returns Date(year, month, min(dayOfMonth, daysInMonth(year, month))).
     *              Handles "January 31 -> February 28" style clamping that monthly recurrences need.
     */
    @TestVisible
    private static Date clampDayInMonth(Integer year, Integer month, Integer dayOfMonth) {
        Integer maxDay = Date.daysInMonth(year, month);
        Integer day = (dayOfMonth > maxDay) ? maxDay : dayOfMonth;
        if (day < 1) day = 1;
        return Date.newInstance(year, month, day);
    }

    /**
     * @description Returns the Nth (or Last) weekday occurrence in a given year/month.
     *              instance must be one of 'First', 'Second', 'Third', 'Fourth', 'Last'.
     *              dowIndices is the set of day-of-week indices that count (typically a single bit).
     *              Returns null if no such occurrence exists in that month.
     */
    @TestVisible
    private static Date nthWeekdayOfMonth(Integer year, Integer month, Set<Integer> dowIndices, String instance) {
        if (dowIndices == null || dowIndices.isEmpty() || String.isBlank(instance)) {
            return null;
        }
        Integer maxDay = Date.daysInMonth(year, month);

        if (instance == 'Last') {
            for (Integer day = maxDay; day >= 1; day--) {
                Date d = Date.newInstance(year, month, day);
                if (dowIndices.contains(getDayOfWeekIndex(d))) {
                    return d;
                }
            }
            return null;
        }

        Integer nth = INSTANCE_TO_NTH.get(instance);
        if (nth == null) return null;
        Integer matchCount = 0;
        for (Integer day = 1; day <= maxDay; day++) {
            Date d = Date.newInstance(year, month, day);
            if (dowIndices.contains(getDayOfWeekIndex(d))) {
                matchCount++;
                if (matchCount == nth) {
                    return d;
                }
            }
        }
        return null;
    }
}