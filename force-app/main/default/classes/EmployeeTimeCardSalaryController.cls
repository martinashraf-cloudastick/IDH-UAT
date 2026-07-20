/**
 * Aura-enabled API for Admin Console monthly salary management.
 */
public with sharing class EmployeeTimeCardSalaryController {

    @AuraEnabled(cacheable=false)
    public static List<EmployeeTimeCardSalaryService.SalaryRow> loadMonthlySalaries(
        Integer year,
        Integer month
    ) {
        return EmployeeTimeCardSalaryService.loadMonthlySalaries(year, month);
    }

    @AuraEnabled
    public static EmployeeTimeCardSalaryService.SaveSalaryResult saveSalaryUpdates(
        List<EmployeeTimeCardSalaryService.SalaryUpdate> updates
    ) {
        return EmployeeTimeCardSalaryService.saveSalaryUpdates(updates);
    }

    @AuraEnabled
    public static EmployeeTimeCardSalaryService.PreviewCsvResponse previewSalaryCsv(
        Integer year,
        Integer month,
        List<Object> rowsData
    ) {
        return EmployeeTimeCardSalaryService.previewSalaryCsv(year, month, rowsData);
    }

    @AuraEnabled
    public static EmployeeTimeCardSalaryService.ProcessCsvResponse processSalaryCsv(
        Integer year,
        Integer month,
        List<Object> rowsData
    ) {
        return EmployeeTimeCardSalaryService.processSalaryCsv(year, month, rowsData);
    }

    @AuraEnabled
    public static EmployeeTimeCardSalaryService.CopyPreviewResponse previewCopySalaries(
        Integer sourceYear,
        Integer sourceMonth,
        Integer targetYear,
        Integer targetMonth,
        String copyMode
    ) {
        return EmployeeTimeCardSalaryService.previewCopySalaries(
            sourceYear,
            sourceMonth,
            targetYear,
            targetMonth,
            copyMode
        );
    }

    @AuraEnabled
    public static EmployeeTimeCardSalaryService.CopySalariesResult processCopySalaries(
        Integer sourceYear,
        Integer sourceMonth,
        Integer targetYear,
        Integer targetMonth,
        String copyMode
    ) {
        return EmployeeTimeCardSalaryService.processCopySalaries(
            sourceYear,
            sourceMonth,
            targetYear,
            targetMonth,
            copyMode
        );
    }
}