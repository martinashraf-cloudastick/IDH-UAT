/**
 * Aura entry for Gifts ROI report (Visit + Account Activity vs ATR).
 */
public with sharing class GiftsRoiReportController {
  private static final String TEAM_PERMISSION = 'View_Employee_Pace_Team';

  public class FilterOption {
    @AuraEnabled public String value { get; set; }
    @AuraEnabled public String label { get; set; }
    @AuraEnabled public String company { get; set; }
    @AuraEnabled public String externalId { get; set; }
    @AuraEnabled public String businessSegment { get; set; }
  }

  public class FilterOptionsResult {
    @AuraEnabled public List<FilterOption> monthOptions { get; set; }
    @AuraEnabled public List<FilterOption> categoryOptions { get; set; }
    @AuraEnabled public List<FilterOption> accountOptions { get; set; }
    @AuraEnabled public List<FilterOption> companyOptions { get; set; }
    /** @deprecated Segment replaced by revenue type; kept for API compatibility. */
    @AuraEnabled public List<FilterOption> businessSegmentOptions { get; set; }
    @AuraEnabled public List<FilterOption> revenueTypeOptions { get; set; }
    @AuraEnabled public Boolean canViewTeam { get; set; }
    @AuraEnabled public String defaultMonthValue { get; set; }
    @AuraEnabled public String defaultCategory { get; set; }
    @AuraEnabled public String defaultRevenueType { get; set; }
  }

  public class CascadeOptionsResult {
    @AuraEnabled public List<FilterOption> voucherNameOptions { get; set; }
    @AuraEnabled public List<FilterOption> valueBandOptions { get; set; }
    @AuraEnabled public Boolean showVoucherName { get; set; }
    @AuraEnabled public Boolean showValueBand { get; set; }
  }

  public class ReportRequest {
    @AuraEnabled public String monthValue { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public String voucherName { get; set; }
    @AuraEnabled public String valueBand { get; set; }
    @AuraEnabled public String company { get; set; }
    /** @deprecated use revenueType */
    @AuraEnabled public String businessSegment { get; set; }
    @AuraEnabled public String revenueType { get; set; }
    @AuraEnabled public Id accountId { get; set; }
  }

  public class ChartPoint {
    @AuraEnabled public String monthValue { get; set; }
    @AuraEnabled public String label { get; set; }
    @AuraEnabled public Decimal avgRevenue { get; set; }
    @AuraEnabled public Boolean isSelectedMonth { get; set; }
  }

  public class ReportResult {
    @AuraEnabled public Integer accountCount { get; set; }
    @AuraEnabled public Decimal cost { get; set; }
    @AuraEnabled public Decimal avgRevenueBefore { get; set; }
    @AuraEnabled public Decimal avgRevenueAfter { get; set; }
    @AuraEnabled public Decimal growthPct { get; set; }
    @AuraEnabled public Decimal avgRevenueAfterLy { get; set; }
    @AuraEnabled public Decimal growthPctVsLy { get; set; }
    @AuraEnabled public List<ChartPoint> chartPoints { get; set; }
    @AuraEnabled public String selectedMonthLabel { get; set; }
    @AuraEnabled public String categoryLabel { get; set; }
    @AuraEnabled public String selectedRegion { get; set; }
  }

  @AuraEnabled(cacheable=true)
  public static FilterOptionsResult getFilterOptions() {
    return GiftsRoiReportService.getFilterOptions(canViewTeam());
  }

  @AuraEnabled(cacheable=true)
  public static CascadeOptionsResult getCascadeOptions(String category) {
    return GiftsRoiReportService.getCascadeOptions(category);
  }

  @AuraEnabled
  public static List<FilterOption> getAccountFilterOptions(ReportRequest request, String searchTerm) {
    return GiftsRoiReportService.getAccountFilterOptions(request, canViewTeam(), searchTerm);
  }

  @AuraEnabled
  public static ReportResult getReport(ReportRequest request) {
    if (request == null) {
      throw new AuraHandledException('Report request is required.');
    }
    Boolean team = canViewTeam();
    return GiftsRoiReportService.getReport(request, team);
  }

  public static Boolean canViewTeam() {
    return FeatureManagement.checkPermission(TEAM_PERMISSION);
  }
}