/**
 * @description Unit tests for AccountTargetRevenueWorkingDaysBatch.
 *
 *  Covers:
 *   - Constructor validations (single-month and full-year)
 *   - Happy path: month/year update with non-recurring holidays
 *   - Distinct-date counting (duplicate holiday rows on the same date counted once)
 *   - Negative-guard (all days marked as holidays -> working days = 0)
 *   - Empty scope no-op
 *   - Full-year constructor exercising the new (Integer year) overload
 *   - Recurring holiday handling — yearly recurrence is honored
 *   - Recurring holiday respects RecurrenceEndDateOnly
 *   - Monthly recurrence applies to every month in the year
 *
 *  Notes:
 *   - No SeeAllData usage
 *   - Uses Test.startTest/stopTest
 *   - Holiday inserts are wrapped in System.runAs(thisUser) because Holiday is a setup
 *     object and the @TestSetup also performs non-setup DML on AccountTargetRevenue__c.
 *     Without runAs, Salesforce raises MIXED_DML_OPERATION.
 *   - Recurring Holiday inserts must set RecurrenceStartDate explicitly — the platform
 *     requires it whenever IsRecurrence = true.
 *
 * @author Tony
 */
@IsTest
private class AccountTargetRevenueWorkingDaysBatchTest {

    @TestSetup
    static void setupData() {
        // Disable the existing AccountTargetRevenueTrigger so its handler logic doesn't run
        // during these tests. Without a Trigger_Enabler__c row the trigger NPEs at runtime;
        // with all booleans false the trigger short-circuits cleanly.
        insert new Trigger_Enabler__c(
            Name = 'AccountTargetRevenue__c',
            Is_Before_Insert__c = false,
            Is_After_Insert__c = false,
            Is_Before_Update__c = false,
            Is_After_Update__c = false,
            Is_Before_Delete__c = false,
            Is_After_Delete__c = false,
            Is_After_UnDelete__c = false
        );

        // Minimal setup: create some ATR records across different months/years
        List<AccountTargetRevenue__c> atrs = new List<AccountTargetRevenue__c>();
        // Target month: February 2026
        atrs.add(new AccountTargetRevenue__c(Month__c = 2, Year__c = 2026, Working_Days__c = 0, Holidays__c = 0));
        atrs.add(new AccountTargetRevenue__c(Month__c = 2, Year__c = 2026, Working_Days__c = 5, Holidays__c = 1));
        // Different month same year - should not be updated by Feb batch
        atrs.add(new AccountTargetRevenue__c(Month__c = 3, Year__c = 2026, Working_Days__c = 9, Holidays__c = 0));
        // Different year same month - should not be updated by Feb 2026 batch
        atrs.add(new AccountTargetRevenue__c(Month__c = 2, Year__c = 2025, Working_Days__c = 7, Holidays__c = 2));
        insert atrs;
    }

    /**
     * @description Helper that wraps Holiday DML in System.runAs to bypass MIXED_DML.
     */
    private static void insertHolidaysAsCurrentUser(List<Holiday> hols) {
        User thisUser = new User(Id = UserInfo.getUserId());
        System.runAs(thisUser) {
            insert hols;
        }
    }

    @IsTest
    static void happyPath_updatesATRForMonthYear() {
        // Feb 2026 has 28 days. Add two non-recurring holidays on distinct dates.
        insertHolidaysAsCurrentUser(new List<Holiday>{
            new Holiday(Name = 'Test Holiday 1', ActivityDate = Date.newInstance(2026, 2, 5)),
            new Holiday(Name = 'Test Holiday 2', ActivityDate = Date.newInstance(2026, 2, 20))
        });

        Test.startTest();
        Id jobId = Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2, 2026), 200);
        Test.stopTest();

        Integer expectedWorkingDays = 26; // 28 - 2
        Integer expectedHolidays = 2;

        // Feb-2026 records (2 rows) should be updated to expected values
        List<AccountTargetRevenue__c> feb2026 = [
            SELECT Id, Month__c, Year__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 2 AND Year__c = 2026
        ];
        System.assertEquals(2, feb2026.size(), 'There should be 2 ATR rows for Feb 2026');
        for (AccountTargetRevenue__c rec : feb2026) {
            System.assertEquals(expectedWorkingDays, rec.Working_Days__c, 'Working days should match computed value');
            System.assertEquals(expectedHolidays, rec.Holidays__c, 'Holiday count should match computed value');
        }

        // Mar-2026 should remain as-is (not updated by Feb 2026 batch)
        AccountTargetRevenue__c mar2026 = [
            SELECT Id, Month__c, Year__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 3 AND Year__c = 2026
            LIMIT 1
        ];
        System.assertEquals(9, mar2026.Working_Days__c, 'Non-target month should remain unchanged');
        System.assertEquals(0, mar2026.Holidays__c, 'Non-target month should remain unchanged');

        // Feb-2025 should remain as-is (not updated by Feb 2026 batch)
        AccountTargetRevenue__c feb2025 = [
            SELECT Id, Month__c, Year__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 2 AND Year__c = 2025
            LIMIT 1
        ];
        System.assertEquals(7, feb2025.Working_Days__c, 'Non-target year should remain unchanged');
        System.assertEquals(2, feb2025.Holidays__c, 'Non-target year should remain unchanged');
    }

    @IsTest
    static void honorsHolidayCount_duplicateDatesAreDistinct() {
        // Use a far-future year to avoid colliding with real org holidays.
        // (Holiday is a setup object — pre-existing rows are visible inside tests.)
        insert new AccountTargetRevenue__c(Month__c = 1, Year__c = 2099);

        Date day = Date.newInstance(2099, 1, 10);
        insertHolidaysAsCurrentUser(new List<Holiday>{
            new Holiday(Name = 'H1', ActivityDate = day),
            new Holiday(Name = 'H1-dup', ActivityDate = day) // same date
        });

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(1, 2099), 200);
        Test.stopTest();

        AccountTargetRevenue__c jan = [
            SELECT Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 1 AND Year__c = 2099
            LIMIT 1
        ];
        // Jan 2099 has 31 days, but only 1 distinct holiday date should be counted
        System.assertEquals(31 - 1, jan.Working_Days__c, 'Only one distinct holiday date should be subtracted');
        System.assertEquals(1, jan.Holidays__c, 'Distinct holiday count should be 1');
    }

    @IsTest
    static void start_returnsLocatorForTargetMonthYear() {
        AccountTargetRevenueWorkingDaysBatch b = new AccountTargetRevenueWorkingDaysBatch(2, 2026);
        Test.startTest();
        Id jobId = Database.executeBatch(b, 50);
        Test.stopTest();
        System.assertNotEquals(null, jobId, 'Batch job id should be returned');
    }

    @IsTest
    static void execute_noopOnEmptyScope() {
        // Directly invoke execute with empty scope to ensure no exceptions
        AccountTargetRevenueWorkingDaysBatch b = new AccountTargetRevenueWorkingDaysBatch(12, 2026);
        b.execute((Database.BatchableContext) null, new List<sObject>());
        // Expect no exception
        System.assert(true, 'Execute should be a no-op on empty scope');
    }

    @IsTest
    static void constructor_guards_invalidMonthYear() {
        // Invalid month < 1
        Boolean threw = false;
        try {
            new AccountTargetRevenueWorkingDaysBatch(0, 2026);
        } catch (IllegalArgumentException e) {
            threw = true;
        }
        System.assert(threw, 'Month < 1 should throw IllegalArgumentException');

        // Invalid month > 12
        threw = false;
        try {
            new AccountTargetRevenueWorkingDaysBatch(13, 2026);
        } catch (IllegalArgumentException e) {
            threw = true;
        }
        System.assert(threw, 'Month > 12 should throw IllegalArgumentException');

        // Invalid year (single-month constructor)
        threw = false;
        try {
            new AccountTargetRevenueWorkingDaysBatch(1, 1800);
        } catch (IllegalArgumentException e) {
            threw = true;
        }
        System.assert(threw, 'Year < 1900 should throw IllegalArgumentException');

        // Invalid year (whole-year constructor)
        threw = false;
        try {
            new AccountTargetRevenueWorkingDaysBatch(1800);
        } catch (IllegalArgumentException e) {
            threw = true;
        }
        System.assert(threw, 'Whole-year constructor should reject year < 1900');
    }

    @IsTest
    static void computeWorkingDays_guardAgainstNegative() {
        // Insert holidays for every single day in February 2026 (28 days)
        List<Holiday> hs = new List<Holiday>();
        for (Integer i = 1; i <= 28; i++) {
            hs.add(new Holiday(Name = 'AllDays-' + i, ActivityDate = Date.newInstance(2026, 2, i)));
        }
        insertHolidaysAsCurrentUser(hs);

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2, 2026), 200);
        Test.stopTest();

        List<AccountTargetRevenue__c> febRows = [
            SELECT Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 2 AND Year__c = 2026
        ];
        for (AccountTargetRevenue__c r : febRows) {
            System.assertEquals(0, r.Working_Days__c, 'Working days should not be negative; expect 0');
            System.assertEquals(28, r.Holidays__c, 'All days were marked holidays');
        }
    }

    // ---------- Recurrence handling ----------

    @IsTest
    static void recurringYearlyHoliday_isCountedInTargetYear() {
        // New Year's Day: yearly recurrence seeded in 2020, no end date.
        // Without recurrence handling, this would be missed for any year != 2020.
        // Use a far-future year (2099) to avoid colliding with real org holidays.
        // Salesforce requires RecurrenceInterval to be NULL for RecursYearly.
        insertHolidaysAsCurrentUser(new List<Holiday>{
            new Holiday(
                Name = 'New Years',
                ActivityDate = Date.newInstance(2020, 1, 1),
                IsRecurrence = true,
                RecurrenceStartDate = Date.newInstance(2020, 1, 1),
                RecurrenceType = 'RecursYearly',
                RecurrenceMonthOfYear = 'January',
                RecurrenceDayOfMonth = 1
            )
        });
        // Need an ATR row for Jan 2099 to update
        insert new AccountTargetRevenue__c(Month__c = 1, Year__c = 2099, Working_Days__c = 0, Holidays__c = 0);

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(1, 2099), 200);
        Test.stopTest();

        AccountTargetRevenue__c jan = [
            SELECT Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 1 AND Year__c = 2099
            LIMIT 1
        ];
        System.assertEquals(1, jan.Holidays__c, 'Yearly recurrence should be counted in 2099');
        System.assertEquals(30, jan.Working_Days__c, '31 days in Jan minus 1 holiday');
    }

    @IsTest
    static void recurringYearlyHoliday_respectsRecurrenceEndDate() {
        // Yearly recurrence that ENDED in 2024 — should NOT count for 2099
        insertHolidaysAsCurrentUser(new List<Holiday>{
            new Holiday(
                Name = 'Ended Yearly',
                ActivityDate = Date.newInstance(2020, 1, 1),
                IsRecurrence = true,
                RecurrenceStartDate = Date.newInstance(2020, 1, 1),
                RecurrenceType = 'RecursYearly',
                RecurrenceMonthOfYear = 'January',
                RecurrenceDayOfMonth = 1,
                RecurrenceEndDateOnly = Date.newInstance(2024, 12, 31)
            )
        });
        insert new AccountTargetRevenue__c(Month__c = 1, Year__c = 2099, Working_Days__c = 0, Holidays__c = 0);

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(1, 2099), 200);
        Test.stopTest();

        AccountTargetRevenue__c jan = [
            SELECT Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Month__c = 1 AND Year__c = 2099
            LIMIT 1
        ];
        System.assertEquals(0, jan.Holidays__c, 'Recurrence ended before 2099 — should not count');
        System.assertEquals(31, jan.Working_Days__c, 'Should be a full 31-day month');
    }

    @IsTest
    static void recurringMonthlyHoliday_appliesToEveryMonth() {
        // Holiday recurring on the 15th of every month — use 2099 to avoid org-data collisions
        insertHolidaysAsCurrentUser(new List<Holiday>{
            new Holiday(
                Name = 'Monthly 15th',
                ActivityDate = Date.newInstance(2099, 1, 15),
                IsRecurrence = true,
                RecurrenceStartDate = Date.newInstance(2099, 1, 15),
                RecurrenceType = 'RecursMonthly',
                RecurrenceInterval = 1,
                RecurrenceDayOfMonth = 15
            )
        });
        // Create an ATR row for every month of 2099
        List<AccountTargetRevenue__c> atrs = new List<AccountTargetRevenue__c>();
        for (Integer m = 1; m <= 12; m++) {
            atrs.add(new AccountTargetRevenue__c(Month__c = m, Year__c = 2099, Working_Days__c = 0, Holidays__c = 0));
        }
        insert atrs;

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2099), 200);
        Test.stopTest();

        // Every month should now have Holidays__c = 1
        List<AccountTargetRevenue__c> all2099 = [
            SELECT Month__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Year__c = 2099
        ];
        System.assertEquals(12, all2099.size(), 'Should have 12 ATR rows to verify');
        for (AccountTargetRevenue__c r : all2099) {
            Integer monthInt = r.Month__c.intValue();
            Integer expectedDays = Date.daysInMonth(2099, monthInt);
            System.assertEquals(1, r.Holidays__c,
                'Month ' + monthInt + ' should have one recurring holiday');
            System.assertEquals(expectedDays - 1, r.Working_Days__c,
                'Month ' + monthInt + ' working days = totalDays - 1');
        }
    }

    @IsTest
    static void runForFullYear_updatesAllTwelveMonths() {
        // Insert ATR rows for every month of 2027 (clean year, no setup conflicts)
        List<AccountTargetRevenue__c> atrs = new List<AccountTargetRevenue__c>();
        for (Integer m = 1; m <= 12; m++) {
            atrs.add(new AccountTargetRevenue__c(Month__c = m, Year__c = 2027));
        }
        insert atrs;

        Test.startTest();
        Database.executeBatch(new AccountTargetRevenueWorkingDaysBatch(2027), 200);
        Test.stopTest();

        // No holidays inserted for 2027 -> Working_Days__c should equal daysInMonth for each
        List<AccountTargetRevenue__c> all2027 = [
            SELECT Month__c, Working_Days__c, Holidays__c
            FROM AccountTargetRevenue__c
            WHERE Year__c = 2027
            ORDER BY Month__c
        ];
        System.assertEquals(12, all2027.size());
        for (AccountTargetRevenue__c r : all2027) {
            Integer monthInt = r.Month__c.intValue();
            System.assertEquals(0, r.Holidays__c, 'No holidays in 2027');
            System.assertEquals(Date.daysInMonth(2027, monthInt), r.Working_Days__c,
                'Working days should equal calendar days when no holidays exist');
        }
    }
}