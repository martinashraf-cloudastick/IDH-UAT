/**
 * Aura-enabled export API for pace dashboard monthly performance reports.
 */
public with sharing class EmployeeTimeCardPaceExportController {

  @AuraEnabled(cacheable=false)
  public static String getMonthlyPerformanceCsv(Integer year, Integer month) {
    EmployeeTimeCardSalaryService.assertSalaryPermission();
    validateYearMonth(year, month);
    List<EmployeeTimeCardPaceExportService.PaceExportRow> rows =
      EmployeeTimeCardPaceExportService.loadExportRows(year, month);
    return EmployeeTimeCardPaceExportService.buildCsv(rows);
  }

  @AuraEnabled(cacheable=false)
  public static String getExecutiveReportPageUrl(Integer year, Integer month) {
    EmployeeTimeCardSalaryService.assertSalaryPermission();
    validateYearMonth(year, month);
    return '/apex/PaceExecutiveReport?year=' + String.valueOf(year) + '&month=' + String.valueOf(month);
  }

  private static void validateYearMonth(Integer year, Integer month) {
    if (year == null || month == null || month < 1 || month > 12) {
      throw new AuraHandledException('Valid year and month are required.');
    }
  }
}