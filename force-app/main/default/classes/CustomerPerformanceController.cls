/**
 * "Customer Performance" report (PACE-style accounts table).
 * Source of truth: monthly AccountTargetRevenue__c; visits from Visit__c; rep counts from
 * Assigned_User__c; AM/PM filter scope from monthly AUTR.
 *
 * The LWC loads a report in two steps because a year-to-date window is more ATR rows than one
 * transaction may read: getReportChunk for each block of months (merged client-side), then
 * getReportDetails once for the accounts that came back.
 *
 * Access is gated by the View_Customer_Performance_Report custom permission.
 */
public with sharing class CustomerPerformanceController {
  public static final String REPORT_PERMISSION = 'View_Customer_Performance_Report';

  public class FilterOption {
    @AuraEnabled public String value { get; set; }
    @AuraEnabled public String label { get; set; }
    @AuraEnabled public String subLabel { get; set; }
  }

  public class FilterOptionsResult {
    @AuraEnabled public List<FilterOption> monthOptions { get; set; }
    @AuraEnabled public List<FilterOption> customerTypeOptions { get; set; }
    @AuraEnabled public List<FilterOption> amOptions { get; set; }
    @AuraEnabled public List<FilterOption> pmOptions { get; set; }
    @AuraEnabled public List<FilterOption> companyOptions { get; set; }
    @AuraEnabled public List<FilterOption> accountTypeOptions { get; set; }
    @AuraEnabled public List<FilterOption> regionOptions { get; set; }
    /** subLabel holds the Region the Area belongs to (Area depends on Region). */
    @AuraEnabled public List<FilterOption> areaOptions { get; set; }
    @AuraEnabled public List<FilterOption> categoryOptions { get; set; }
    @AuraEnabled public List<FilterOption> specialtyOptions { get; set; }
    @AuraEnabled public List<FilterOption> classOptions { get; set; }
    @AuraEnabled public List<FilterOption> mokhtabarClassOptions { get; set; }
    @AuraEnabled public List<FilterOption> borgClassOptions { get; set; }
    @AuraEnabled public List<FilterOption> borgScanClassOptions { get; set; }
    @AuraEnabled public List<FilterOption> listedOptions { get; set; }
    @AuraEnabled public Boolean fullAccess { get; set; }
    @AuraEnabled public String defaultFromMonth { get; set; }
    @AuraEnabled public String defaultToMonth { get; set; }
    @AuraEnabled public String defaultCustomerType { get; set; }
    @AuraEnabled public Integer maxRangeMonths { get; set; }
    @AuraEnabled public Integer chunkMonths { get; set; }
  }

  public class ReportRequest {
    @AuraEnabled public String fromMonth { get; set; }
    @AuraEnabled public String toMonth { get; set; }
    @AuraEnabled public String customerType { get; set; }
    @AuraEnabled public Id amUserId { get; set; }
    @AuraEnabled public Id pmUserId { get; set; }
    /** ALL, AL_MOKHTABAR, AL_BORG or AL_BORG_SCAN: which company's ATR fields are summed. */
    @AuraEnabled public String company { get; set; }
    /** PM = Dr Lead accounts, AM = every other account type; blank = all. */
    @AuraEnabled public String accountType { get; set; }
    @AuraEnabled public String region { get; set; }
    @AuraEnabled public String area { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public Id specialtyId { get; set; }
    @AuraEnabled public String accountClass { get; set; }
    @AuraEnabled public String mokhtabarClass { get; set; }
    @AuraEnabled public String borgClass { get; set; }
    @AuraEnabled public String borgScanClass { get; set; }
    /** YES / NO / blank. */
    @AuraEnabled public String mokhtabarListed { get; set; }
    @AuraEnabled public String borgListed { get; set; }
    @AuraEnabled public String borgScanListed { get; set; }
  }

  public class Metrics {
    @AuraEnabled public Decimal revenue { get; set; }
    @AuraEnabled public Decimal revenueTarget { get; set; }
    @AuraEnabled public Decimal visits { get; set; }
    @AuraEnabled public Decimal visitTarget { get; set; }
    @AuraEnabled public Decimal tests { get; set; }
    @AuraEnabled public Decimal testTarget { get; set; }
  }

  public class AccountMetrics {
    @AuraEnabled public Id accountId { get; set; }
    @AuraEnabled public Metrics current { get; set; }
    @AuraEnabled public Metrics lastYear { get; set; }
  }

  public class AccountRow {
    @AuraEnabled public Id accountId { get; set; }
    @AuraEnabled public String accountName { get; set; }
    @AuraEnabled public String cleanRegion { get; set; }
    @AuraEnabled public String specialty { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public String address { get; set; }
    @AuraEnabled public String contactPerson { get; set; }
    @AuraEnabled public String contactTitle { get; set; }
    @AuraEnabled public String contactMobile { get; set; }
    /** Visit__c rows in the period (cancelled excluded) and those with Status Completed. */
    @AuraEnabled public Integer totalVisits { get; set; }
    @AuraEnabled public Integer completedVisits { get; set; }
    @AuraEnabled public List<Id> territoryManagerIds { get; set; }
    @AuraEnabled public List<Id> accountManagerIds { get; set; }
  }

  public class ReportResult {
    @AuraEnabled public List<AccountRow> rows { get; set; }
    @AuraEnabled public String periodLabel { get; set; }
    @AuraEnabled public String lastYearPeriodLabel { get; set; }
    @AuraEnabled public String customerTypeLabel { get; set; }
    @AuraEnabled public String companyLabel { get; set; }
    @AuraEnabled public String scopeLabel { get; set; }
    /** Active account filters, e.g. "Region: Cairo", for the chips above the table. */
    @AuraEnabled public List<String> filterLabels { get; set; }
  }

  @AuraEnabled(cacheable=true)
  public static FilterOptionsResult getFilterOptions(String fromMonth, String toMonth) {
    assertAccess();
    try {
      return CustomerPerformanceService.getFilterOptions(fromMonth, toMonth);
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw handled(e);
    }
  }

  /** Per-account metrics for up to CustomerPerformanceService.CHUNK_MONTHS months of the range. */
  @AuraEnabled
  public static List<AccountMetrics> getReportChunk(ReportRequest request, List<String> months) {
    assertAccess();
    assertRequest(request);
    try {
      return CustomerPerformanceService.getChunk(request, months);
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw handled(e);
    }
  }

  /** Labels, AM/PM scope label, and account details + rep ids for the given accounts. */
  @AuraEnabled
  public static ReportResult getReportDetails(ReportRequest request, List<Id> accountIds) {
    assertAccess();
    assertRequest(request);
    try {
      return CustomerPerformanceService.getDetails(request, accountIds);
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw handled(e);
    }
  }

  private static void assertAccess() {
    if (!FeatureManagement.checkPermission(REPORT_PERMISSION)) {
      throw auraError('You do not have access to the Customer Performance report.');
    }
  }

  private static void assertRequest(ReportRequest request) {
    if (request == null) {
      throw auraError('Report request is required.');
    }
  }

  private static AuraHandledException handled(Exception e) {
    return auraError(e.getMessage());
  }

  private static AuraHandledException auraError(String message) {
    return CustomerPerformanceService.auraError(message);
  }
}