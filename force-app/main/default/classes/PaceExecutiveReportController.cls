/**
 * Visualforce controller for monthly pace executive PDF report.
 */
public with sharing class PaceExecutiveReportController {

  public PdfReportView view { get; private set; }
  public String disclaimer { get; private set; }

  public class PdfReportView {
    public String monthLabel { get; set; }
    public String generatedAt { get; set; }
    public String totalEmployees { get; set; }
    public String grandTotalProjectedCommission { get; set; }
    public String grandTotalCurrentCommission { get; set; }
    public String grandTotalWalkInRevenue { get; set; }
    public String grandTotalCorpRevenue { get; set; }
    public List<PdfCompanyRow> companyRows { get; set; }
    public List<PdfEmployeeRow> employeeRows { get; set; }
    public List<EmployeeTimeCardPaceExportService.PaceTopPerformer> topPerformers { get; set; }
  }

  public class PdfCompanyRow {
    public String company { get; set; }
    public String employeeCount { get; set; }
    public String walkInRevenue { get; set; }
    public String corpRevenue { get; set; }
    public String currentCommission { get; set; }
    public String projectedCommission { get; set; }
    public Integer walkInBarWidth { get; set; }
    public Integer corpBarWidth { get; set; }
    public String mixLegend { get; set; }
  }

  public class PdfEmployeeRow {
    public String employeeName { get; set; }
    public String company { get; set; }
    public String projectedRevPercent { get; set; }
    public String callRatePercent { get; set; }
    public String currentCommission { get; set; }
    public String projectedCommission { get; set; }
  }

  public PaceExecutiveReportController() {
    disclaimer =
      'Projected commission is a linear run-rate estimate from month-to-date achievement. It is not a payroll guarantee.';
    Integer year = parseIntegerParam(ApexPages.currentPage().getParameters().get('year'));
    Integer month = parseIntegerParam(ApexPages.currentPage().getParameters().get('month'));
    if (year == null || month == null || month < 1 || month > 12) {
      throw new AuraHandledException('Valid year and month are required.');
    }
    if (!FeatureManagement.checkPermission(EmployeeTimeCardSalaryService.SALARY_PERMISSION)) {
      throw new AuraHandledException('You are not authorized to export monthly performance reports.');
    }
    EmployeeTimeCardPaceExportService.PaceExecutiveReportModel report =
      EmployeeTimeCardPaceExportService.buildExecutiveReportModel(year, month);
    view = buildView(report);
    report = null;
  }

  private static PdfReportView buildView(
    EmployeeTimeCardPaceExportService.PaceExecutiveReportModel report
  ) {
    PdfReportView view = new PdfReportView();
    view.monthLabel = report.monthLabel;
    view.generatedAt = report.generatedAt != null ? report.generatedAt.format() : '';
    view.totalEmployees = String.valueOf(report.totalEmployees);
    view.grandTotalProjectedCommission = formatCurrency(report.grandTotalProjectedCommission);
    view.grandTotalCurrentCommission = formatCurrency(report.grandTotalCurrentCommission);
    view.grandTotalWalkInRevenue = formatCurrency(report.grandTotalWalkInRevenue);
    view.grandTotalCorpRevenue = formatCurrency(report.grandTotalCorpRevenue);
    view.topPerformers = report.topPerformers;

    view.companyRows = new List<PdfCompanyRow>();
    for (EmployeeTimeCardPaceExportService.PaceCompanySummary company : report.companySummaries) {
      PdfCompanyRow row = new PdfCompanyRow();
      row.company = company.company;
      row.employeeCount = String.valueOf(company.employeeCount);
      row.walkInRevenue = formatCurrency(company.totalWalkInRevenue);
      row.corpRevenue = formatCurrency(company.totalCorpRevenue);
      row.currentCommission = formatCurrency(company.totalCurrentFinalCommission);
      row.projectedCommission = formatCurrency(company.totalProjectedFinalCommission);
      row.walkInBarWidth = barWidth(company.walkInRevenueSharePercent);
      row.corpBarWidth = barWidth(company.corpRevenueSharePercent);
      row.mixLegend =
        'WI ' +
        formatPercent(company.walkInRevenueSharePercent) +
        ' · Corp ' +
        formatPercent(company.corpRevenueSharePercent);
      view.companyRows.add(row);
    }

    view.employeeRows = new List<PdfEmployeeRow>();
    for (EmployeeTimeCardPaceExportService.PaceExportRow employee : report.employeeRows) {
      PdfEmployeeRow row = new PdfEmployeeRow();
      row.employeeName = employee.employeeName;
      row.company = employee.company;
      row.projectedRevPercent = formatPercent(employee.walkInRevenueProjectedAchPercent);
      row.callRatePercent = formatPercent(employee.callRatePercent);
      row.currentCommission = formatCurrency(employee.currentFinalCommission);
      row.projectedCommission = formatCurrency(employee.projectedFinalCommission);
      view.employeeRows.add(row);
    }
    return view;
  }

  private static Integer barWidth(Decimal percent) {
    if (percent == null) {
      return 0;
    }
    Integer width = percent.intValue();
    return width < 0 ? 0 : Math.min(width, 100);
  }

  private static String formatCurrency(Decimal value) {
    if (value == null) {
      return '—';
    }
    return 'EGP ' + value.setScale(0).format();
  }

  private static String formatPercent(Decimal value) {
    if (value == null) {
      return '—';
    }
    return value.setScale(0) + '%';
  }

  private static Integer parseIntegerParam(String raw) {
    if (String.isBlank(raw)) {
      return null;
    }
    return Integer.valueOf(raw);
  }
}