/**
 * Aura-enabled API for the ETC Month Lock Console LWC.
 */
public with sharing class EmployeeTimeCardLockController {

    public static final String LOCK_PERMISSION = 'Lock_Employee_Time_Cards';
    private static final Integer MIN_YEAR = 2020;
    private static final Integer MAX_YEAR = 2035;

    public class MonthLockActionResult {
        @AuraEnabled public String jobId { get; set; }
        @AuraEnabled public String message { get; set; }
    }

    @AuraEnabled
    public static EmployeeTimeCardLockService.BatchJobStatusResult getBatchJobStatus(String jobId) {
        assertLockPermission();
        return EmployeeTimeCardLockService.getBatchJobStatus(jobId);
    }

    @AuraEnabled
    public static List<EmployeeTimeCardLockService.AffectedEmployeeRow> getAffectedEmployees(
        Integer year,
        Integer month,
        Boolean locked
    ) {
        assertLockPermission();
        validateYearMonth(year, month);
        return EmployeeTimeCardLockService.getAffectedEmployees(year, month, locked);
    }

    @AuraEnabled
    public static List<EmployeeTimeCardLockService.AffectedTimeCardRow> getAffectedTimeCards(
        Integer year,
        Integer month,
        Boolean locked,
        Integer limitRows
    ) {
        assertLockPermission();
        validateYearMonth(year, month);
        return EmployeeTimeCardLockService.getAffectedTimeCards(year, month, locked, limitRows);
    }

    @AuraEnabled(cacheable=true)
    public static EmployeeTimeCardLockService.MonthLockStatusResult getMonthLockStatus(
        Integer year,
        Integer month
    ) {
        assertLockPermission();
        validateYearMonth(year, month);
        return EmployeeTimeCardLockService.getMonthLockStatus(year, month);
    }

    @AuraEnabled
    public static MonthLockActionResult submitMonthLockAction(Integer year, Integer month, Boolean lockRecords) {
        assertLockPermission();
        validateYearMonth(year, month);

        Id jobId = System.enqueueJob(
            new EmployeeTimeCardMonthLockQueueable(year, month, lockRecords == true)
        );

        MonthLockActionResult result = new MonthLockActionResult();
        result.jobId = String.valueOf(jobId);
        String actionLabel = lockRecords == true ? 'Lock' : 'Unlock';
        result.message = actionLabel + ' job queued for ' + monthLabel(month) + ' ' + year + '.';
        return result;
    }

    @TestVisible
    private static void assertLockPermission() {
        if (!FeatureManagement.checkPermission(LOCK_PERMISSION)) {
            throw new AuraHandledException('You are not authorized to lock or unlock employee time cards.');
        }
    }

    @TestVisible
    private static void validateYearMonth(Integer year, Integer month) {
        if (year == null || month == null) {
            throw new AuraHandledException('Year and month are required.');
        }
        if (month < 1 || month > 12) {
            throw new AuraHandledException('Month must be between 1 and 12.');
        }
        if (year < MIN_YEAR || year > MAX_YEAR) {
            throw new AuraHandledException('Year must be between ' + MIN_YEAR + ' and ' + MAX_YEAR + '.');
        }
    }

    private static String monthLabel(Integer month) {
        if (month == null || month < 1 || month > 12) {
            return String.valueOf(month);
        }
        return DateTime.newInstance(2000, month, 1).format('MMMM');
    }
}