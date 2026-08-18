/**
 * MTD/YTD pace panel metrics: MTD WD/brand/commission + YTD aggregation + AUTR account rows.
 */
public with sharing class EmployeeTimeCardMtdYtdService {

  private static final Decimal MTD_COMM_GATE_PCT = 90;
  private static final String AUTR_TYPE_MONTH = 'Month';
  // ponytail: cap ~200 AUTR rows — raise if account drill-down volume grows
  private static final Integer ACCOUNT_ROW_CAP = 200;

  public class WorkingDaysBlock {
    @AuraEnabled public Integer monthWd { get; set; }
    @AuraEnabled public Integer mtdWd { get; set; }
    @AuraEnabled public Decimal mtdWdPercent { get; set; }
    @AuraEnabled public Integer remainingWd { get; set; }
    @AuraEnabled public Date asOfDate { get; set; }
    @AuraEnabled public Integer yearWd { get; set; }
    @AuraEnabled public Integer ytdWd { get; set; }
    @AuraEnabled public Decimal ytdWdPercent { get; set; }
    @AuraEnabled public Integer remainingYearWd { get; set; }
  }

  public class MetricSlice {
    @AuraEnabled public Decimal revenue { get; set; }
    @AuraEnabled public Decimal target { get; set; }
    @AuraEnabled public Decimal achPercent { get; set; }
    @AuraEnabled public Decimal visits { get; set; }
    @AuraEnabled public Decimal visitTarget { get; set; }
    @AuraEnabled public Decimal visitAchPercent { get; set; }
    @AuraEnabled public Decimal commRate { get; set; }
    @AuraEnabled public Decimal finalCommission { get; set; }
    @AuraEnabled public Decimal commission { get; set; }
    @AuraEnabled public Decimal remainingRevenue { get; set; }
    @AuraEnabled public Decimal remainingVisits { get; set; }
  }

  public class BrandBlock {
    @AuraEnabled public String brandKey { get; set; }
    @AuraEnabled public String brandLabel { get; set; }
    @AuraEnabled public MetricSlice full { get; set; }
    @AuraEnabled public MetricSlice mtd { get; set; }
    @AuraEnabled public MetricSlice mtdCorporate { get; set; }
    @AuraEnabled public YtdBlock ytd { get; set; }
    @AuraEnabled public YtdBlock ytdCorporate { get; set; }
  }

  public class CommissionStrip {
    @AuraEnabled public Decimal mtdCommission { get; set; }
    @AuraEnabled public Decimal expectedFinal { get; set; }
    @AuraEnabled public Decimal score { get; set; }
    @AuraEnabled public Decimal salaryPercent { get; set; }
    @AuraEnabled public Decimal grossSalary { get; set; }
    @AuraEnabled public Decimal scoreCommission { get; set; }
    @AuraEnabled public String payrollNote { get; set; }
  }

  public class YtdBlock {
    @AuraEnabled public Decimal ytdRevenue { get; set; }
    @AuraEnabled public Decimal ytdTarget { get; set; }
    @AuraEnabled public Decimal ytdAchPercent { get; set; }
    @AuraEnabled public Decimal ytdRemaining { get; set; }
    @AuraEnabled public Decimal fyTarget { get; set; }
    @AuraEnabled public Decimal nextMonthsTarget { get; set; }
    @AuraEnabled public Decimal expectedClosing { get; set; }
    @AuraEnabled public Decimal expectedClosingPercent { get; set; }
    @AuraEnabled public Decimal fyRemaining { get; set; }
  }

  public class AccountBrandMetrics {
    @AuraEnabled public Decimal revenue { get; set; }
    @AuraEnabled public Decimal target { get; set; }
    @AuraEnabled public Decimal visits { get; set; }
    @AuraEnabled public Decimal visitTarget { get; set; }
    @AuraEnabled public Decimal tests { get; set; }
    @AuraEnabled public Decimal testPerVisit { get; set; }
  }

  public class AccountRow {
    @AuraEnabled public Id autrId { get; set; }
    @AuraEnabled public String employeeName { get; set; }
    @AuraEnabled public String profileName { get; set; }
    @AuraEnabled public String accountExtId { get; set; }
    @AuraEnabled public String accountRegion { get; set; }
    @AuraEnabled public String accountName { get; set; }
    @AuraEnabled public String accountArabicName { get; set; }
    @AuraEnabled public String specialty { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public AccountBrandMetrics total { get; set; }
    @AuraEnabled public AccountBrandMetrics mokhtabar { get; set; }
    @AuraEnabled public AccountBrandMetrics alborg { get; set; }
    @AuraEnabled public AccountBrandMetrics borgscan { get; set; }
    @AuraEnabled public AccountBrandMetrics mokhtabarCorporate { get; set; }
    @AuraEnabled public AccountBrandMetrics alborgCorporate { get; set; }
    @AuraEnabled public AccountBrandMetrics borgscanCorporate { get; set; }
  }

  public class AccountViewContext {
    @AuraEnabled public String company { get; set; }
    @AuraEnabled public String businessSegment { get; set; }
    @AuraEnabled public String channel { get; set; }
    @AuraEnabled public List<String> brandKeys { get; set; }
    @AuraEnabled public String scopeLabel { get; set; }
  }

  public class MtdYtdResult {
    @AuraEnabled public WorkingDaysBlock workingDays { get; set; }
    @AuraEnabled public List<BrandBlock> brands { get; set; }
    @AuraEnabled public CommissionStrip commissionStrip { get; set; }
    @AuraEnabled public YtdBlock ytd { get; set; }
    @AuraEnabled public List<AccountRow> accountRows { get; set; }
    @AuraEnabled public AccountViewContext accountViewContext { get; set; }
  }

  public static MtdYtdResult buildMtdYtdDetail(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate
  ) {
    MtdYtdResult result = new MtdYtdResult();
    result.ytd = null;
    result.accountRows = new List<AccountRow>();
    if (card == null) {
      return result;
    }

    Date effectiveAsOf = asOfDate == null ? Date.today() : asOfDate;
    EmployeeTimeCardPaceService.PaceWorkingDays wd =
      EmployeeTimeCardPaceService.computeWorkingDays(card, dayEntries, effectiveAsOf);
    Decimal paceRatio = wd.paceRatio != null && wd.paceRatio > 0 ? wd.paceRatio : 1;

    result.workingDays = buildWorkingDays(wd, effectiveAsOf);

    CommissionSchemeLookupService.SettingsCache cache =
      CommissionSchemeLookupService.loadActiveSettings();
    String userCompany = card.Employee__r != null ? card.Employee__r.Company__c : null;
    String businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    String profileName = card.Employee__r != null ? card.Employee__r.Profile.Name : null;
    Commission_Settings__c settings = ETCScoreCommissionService.resolveCommissionSettings(
      businessSegment,
      cache
    );

    BrandBlock mokh = buildBrand(
      'mokhtabar',
      'Al Mokhtabar',
      'Al Mokhtabar',
      card.Al_Mokhtabar_Walk_in_Revenue__c,
      card.Al_Mokhtabar_Walk_in_Revenue_Target__c,
      card.Al_Mokhtabar_Walk_in_Revenue_Ach__c,
      card.Al_Mokhtabar_Walk_in_Visits__c,
      card.Al_Mokhtabar_Walk_in_Visits_Target__c,
      card.Al_Mokhtabar_Walk_in_Visits_Ach__c,
      paceRatio,
      settings,
      cache,
      profileName,
      false
    );
    attachCorporateMtd(
      mokh,
      card.Al_Mokhtabar_Corp_Revenue__c,
      card.Al_Mokhtabar_Corp_Revenue_Target__c,
      card.Al_Mokhtabar_Corp_Revenue_Ach__c,
      card.Al_Mokhtabar_Corp_Visits__c,
      card.Al_Mokhtabar_Corp_Visits_Target__c,
      card.Al_Mokhtabar_Corp_Visits_Ach__c,
      paceRatio
    );
    BrandBlock alborg = buildBrand(
      'alborg',
      'Al Borg',
      'Al Borg',
      card.Al_Borg_Walk_in_Revenue__c,
      card.Al_Borg_Walk_in_Revenue_Target__c,
      card.Al_Borg_Walk_in_Revenue_Ach__c,
      card.Al_Borg_Walk_in_Visits__c,
      card.Al_Borg_Walk_in_Visits_Target__c,
      card.Al_Borg_Walk_in_Visits_Ach__c,
      paceRatio,
      settings,
      cache,
      profileName,
      false
    );
    attachCorporateMtd(
      alborg,
      card.Al_Borg_Corp_Revenue__c,
      card.Al_Borg_Corp_Revenue_Target__c,
      card.Al_Borg_Corp_Revenue_Ach__c,
      card.Al_Borg_Corp_Visits__c,
      card.Al_Borg_Corp_Visits_Target__c,
      card.Al_Borg_Corp_Visits_Ach__c,
      paceRatio
    );
    BrandBlock borgscan = buildBrand(
      'borgscan',
      'Borgscan',
      'Borgscan',
      card.Al_Borg_Scan_Walk_in_Revenue__c,
      card.Al_Borg_Scan_Walk_in_Revenue_Target__c,
      card.Al_Borg_Scan_Walk_in_Revenue_Ach__c,
      card.Al_Borg_Scan_Walk_in_Visits__c,
      card.Al_Borg_Scan_Walk_in_Visits_Target__c,
      card.Al_Borg_Scan_Walk_in_Visits_Ach__c,
      paceRatio,
      settings,
      cache,
      profileName,
      false
    );
    attachCorporateMtd(
      borgscan,
      card.Al_Borg_Scan_Corp_Revenue__c,
      card.Al_Borg_Scan_Corp_Revenue_Target__c,
      card.Al_Borg_Scan_Corp_Revenue_Ach__c,
      card.Al_Borg_Scan_Corp_Visits__c,
      card.Al_Borg_Scan_Corp_Visits_Target__c,
      card.Al_Borg_Scan_Corp_Visits_Ach__c,
      paceRatio
    );

    result.brands = new List<BrandBlock>{
      buildTotalBrand(mokh, alborg, borgscan, paceRatio),
      mokh,
      alborg,
      borgscan
    };

    result.commissionStrip = buildCommissionStrip(
      card,
      paceRatio,
      cache,
      settings,
      userCompany,
      businessSegment,
      profileName
    );

    fillYtd(result, card, dayEntries, wd, paceRatio);
    result.accountViewContext = resolveAccountViewContext(userCompany, businessSegment);
    if (card.Time_Card_Month_Start_Date__c != null && card.Employee__c != null) {
      result.accountRows = loadAccountRows(
        card.Employee__c,
        card.Time_Card_Month_Start_Date__c.year(),
        card.Time_Card_Month_Start_Date__c.month()
      );
    }
    return result;
  }

  /**
   * Maps User.Company__c + BusinessSegment__c to account-table brand keys + channel.
   * PM* / Borg Scan → walkin; AM* / B2B → corporate.
   */
  @TestVisible
  private static AccountViewContext resolveAccountViewContext(
    String company,
    String businessSegment
  ) {
    AccountViewContext ctx = new AccountViewContext();
    ctx.company = company;
    ctx.businessSegment = businessSegment;
    ctx.channel = resolveAccountChannel(businessSegment);
    ctx.brandKeys = resolveAccountBrandKeys(company, businessSegment);
    ctx.scopeLabel = buildAccountScopeLabel(company, ctx.brandKeys, ctx.channel);
    return ctx;
  }

  private static String resolveAccountChannel(String businessSegment) {
    if (String.isBlank(businessSegment)) {
      return 'walkin';
    }
    if (businessSegment == 'Borg Scan' || businessSegment.startsWith('PM')) {
      return 'walkin';
    }
    if (businessSegment == 'B2B' || businessSegment.startsWith('AM')) {
      return 'corporate';
    }
    return 'walkin';
  }

  private static List<String> resolveAccountBrandKeys(String company, String businessSegment) {
    List<String> keys = new List<String>();
    if (company == 'Al Mokhtabar') {
      keys.add('mokhtabar');
    } else if (company == 'Al Borg') {
      keys.add('alborg');
    } else if (company == 'Borgscan') {
      keys.add('borgscan');
    } else if (company == 'IDH') {
      keys.add('mokhtabar');
      keys.add('alborg');
      if (ETCScoreCommissionService.businessSegmentIncludesBorgScan(businessSegment)) {
        keys.add('borgscan');
      }
    } else {
      // Unknown / blank company — keep total of all brands (legacy fallback)
      keys.add('mokhtabar');
      keys.add('alborg');
      keys.add('borgscan');
    }
    return keys;
  }

  private static String buildAccountScopeLabel(
    String company,
    List<String> brandKeys,
    String channel
  ) {
    String channelLabel = channel == 'corporate' ? 'Corporate' : 'Walk-in';
    String brandLabel;
    if (String.isNotBlank(company) && company != 'IDH') {
      brandLabel = company;
    } else if (brandKeys != null && brandKeys.size() == 1) {
      brandLabel = brandKeyToLabel(brandKeys[0]);
    } else if (company == 'IDH') {
      brandLabel = brandKeys != null && brandKeys.contains('borgscan')
        ? 'IDH (Mokhtabar + Borg + Scan)'
        : 'IDH (Mokhtabar + Borg)';
    } else {
      brandLabel = 'All brands';
    }
    return brandLabel + ' · ' + channelLabel;
  }

  private static String brandKeyToLabel(String brandKey) {
    if (brandKey == 'mokhtabar') {
      return 'Al Mokhtabar';
    }
    if (brandKey == 'alborg') {
      return 'Al Borg';
    }
    if (brandKey == 'borgscan') {
      return 'Borgscan';
    }
    return brandKey;
  }

  /**
   * Month AUTR for selected employee/year/month (same filter as EmployeeTimeCardTargetAutrAggregator).
   * Brand walk-in + corporate metrics nested so LWC scopes columns client-side.
   */
  private static List<AccountRow> loadAccountRows(Id employeeUserId, Integer year, Integer month) {
    List<AccountRow> rows = new List<AccountRow>();
    if (employeeUserId == null || year == null || month == null) {
      return rows;
    }
    String userIdText = String.valueOf(employeeUserId);
    for (AssignedUserTargetRevenue__c autr : [
      SELECT
        Id,
        UserName__c,
        UserProfile__c,
        Account_External_ID__c,
        AccountRegion__c,
        AccountName__c,
        AccountArabicName__c,
        Specialty__c,
        Category__c,
        AlMokhtabarWalkInRevenue__c,
        AlMokhtabarWalkInRevenueTarget__c,
        AlMokhtabarWalkInVisits__c,
        AlMokhtabarWalkInVisitsTarget__c,
        AlMokhtabarWalkInTests__c,
        AlBorgWalkInRevenue__c,
        AlBorgWalkInRevenueTarget__c,
        AlBorgWalkInVisits__c,
        AlBorgWalkInVisitsTarget__c,
        AlBorgWalkInTests__c,
        AlBorgScanWalkInRevenue__c,
        AlBorgScanWalkInRevenueTarget__c,
        AlBorgScanWalkInVisits__c,
        AlBorgScanWalkInVisitsTarget__c,
        AlBorgScanWalkInTests__c,
        AlMokhtabarCorporateRevenue__c,
        AlMokhtabarCorporateRevenueTarget__c,
        AlMokhtabarCorporateVisits__c,
        AlMokhtabarCorporateVisitsTarget__c,
        AlMokhtabarCorporateTests__c,
        AlBorgCorporateRevenue__c,
        AlBorgCorporateRevenueTarget__c,
        AlBorgCorporateVisits__c,
        AlBorgCorporateVisitsTarget__c,
        AlBorgCorporateTests__c,
        AlBorgScanCorporateRevenue__c,
        AlBorgScanCorporateRevenueTarget__c,
        AlBorgScanCorporateVisits__c,
        AlBorgScanCorporateVisitsTarget__c,
        AlBorgScanCorporateTests__c
      FROM AssignedUserTargetRevenue__c
      WHERE
        UserId__c = :userIdText
        AND Year__c = :year
        AND Month__c = :month
        AND Type__c = :AUTR_TYPE_MONTH
      ORDER BY AccountName__c ASC NULLS LAST
      LIMIT :ACCOUNT_ROW_CAP
    ]) {
      rows.add(mapAccountRow(autr));
    }
    // PACE.xlsx: one row per Account External ID (not once per Specialty/Category AUTR)
    return dedupeAccountRowsByExtId(rows);
  }

  private static AccountRow mapAccountRow(AssignedUserTargetRevenue__c autr) {
    AccountRow row = new AccountRow();
    row.autrId = autr.Id;
    row.employeeName = autr.UserName__c;
    row.profileName = autr.UserProfile__c;
    row.accountExtId = autr.Account_External_ID__c;
    row.accountRegion = autr.AccountRegion__c;
    row.accountName = autr.AccountName__c;
    row.accountArabicName = autr.AccountArabicName__c;
    row.specialty = autr.Specialty__c;
    row.category = autr.Category__c;
    row.mokhtabar = buildAccountBrandMetrics(
      autr.AlMokhtabarWalkInRevenue__c,
      autr.AlMokhtabarWalkInRevenueTarget__c,
      autr.AlMokhtabarWalkInVisits__c,
      autr.AlMokhtabarWalkInVisitsTarget__c,
      autr.AlMokhtabarWalkInTests__c
    );
    row.alborg = buildAccountBrandMetrics(
      autr.AlBorgWalkInRevenue__c,
      autr.AlBorgWalkInRevenueTarget__c,
      autr.AlBorgWalkInVisits__c,
      autr.AlBorgWalkInVisitsTarget__c,
      autr.AlBorgWalkInTests__c
    );
    row.borgscan = buildAccountBrandMetrics(
      autr.AlBorgScanWalkInRevenue__c,
      autr.AlBorgScanWalkInRevenueTarget__c,
      autr.AlBorgScanWalkInVisits__c,
      autr.AlBorgScanWalkInVisitsTarget__c,
      autr.AlBorgScanWalkInTests__c
    );
    row.mokhtabarCorporate = buildAccountBrandMetrics(
      autr.AlMokhtabarCorporateRevenue__c,
      autr.AlMokhtabarCorporateRevenueTarget__c,
      autr.AlMokhtabarCorporateVisits__c,
      autr.AlMokhtabarCorporateVisitsTarget__c,
      autr.AlMokhtabarCorporateTests__c
    );
    row.alborgCorporate = buildAccountBrandMetrics(
      autr.AlBorgCorporateRevenue__c,
      autr.AlBorgCorporateRevenueTarget__c,
      autr.AlBorgCorporateVisits__c,
      autr.AlBorgCorporateVisitsTarget__c,
      autr.AlBorgCorporateTests__c
    );
    row.borgscanCorporate = buildAccountBrandMetrics(
      autr.AlBorgScanCorporateRevenue__c,
      autr.AlBorgScanCorporateRevenueTarget__c,
      autr.AlBorgScanCorporateVisits__c,
      autr.AlBorgScanCorporateVisitsTarget__c,
      autr.AlBorgScanCorporateTests__c
    );
    row.total = sumAccountBrandMetrics(row.mokhtabar, row.alborg, row.borgscan);
    return row;
  }

  /**
   * Collapse duplicate AUTR rows for the same Account External ID into one table row.
   */
  private static List<AccountRow> dedupeAccountRowsByExtId(List<AccountRow> rows) {
    if (rows == null || rows.isEmpty()) {
      return rows;
    }
    Map<String, AccountRow> byExtId = new Map<String, AccountRow>();
    List<AccountRow> withoutExtId = new List<AccountRow>();
    for (AccountRow row : rows) {
      String key = String.isNotBlank(row.accountExtId) ? row.accountExtId.trim() : null;
      // ponytail: BlankAsZero formulas often surface blank as "0" — do not merge unrelated AUTRs
      if (key == '0') {
        key = null;
      }
      if (key == null) {
        withoutExtId.add(row);
        continue;
      }
      if (!byExtId.containsKey(key)) {
        byExtId.put(key, row);
        continue;
      }
      mergeAccountRow(byExtId.get(key), row);
    }
    List<AccountRow> merged = new List<AccountRow>();
    merged.addAll(byExtId.values());
    merged.addAll(withoutExtId);
    Map<String, List<AccountRow>> byName = new Map<String, List<AccountRow>>();
    for (AccountRow r : merged) {
      String nameKey = r.accountName == null ? '' : r.accountName;
      if (!byName.containsKey(nameKey)) {
        byName.put(nameKey, new List<AccountRow>());
      }
      byName.get(nameKey).add(r);
    }
    List<String> names = new List<String>(byName.keySet());
    names.sort();
    List<AccountRow> sorted = new List<AccountRow>();
    for (String nameKey : names) {
      sorted.addAll(byName.get(nameKey));
    }
    return sorted;
  }

  private static void mergeAccountRow(AccountRow targetRow, AccountRow fromRow) {
    targetRow.specialty = mergeDistinctText(targetRow.specialty, fromRow.specialty);
    targetRow.category = mergeDistinctText(targetRow.category, fromRow.category);
    if (String.isBlank(targetRow.accountRegion) && String.isNotBlank(fromRow.accountRegion)) {
      targetRow.accountRegion = fromRow.accountRegion;
    }
    if (String.isBlank(targetRow.accountName) && String.isNotBlank(fromRow.accountName)) {
      targetRow.accountName = fromRow.accountName;
    }
    targetRow.mokhtabar = sumTwoAccountBrandMetrics(targetRow.mokhtabar, fromRow.mokhtabar);
    targetRow.alborg = sumTwoAccountBrandMetrics(targetRow.alborg, fromRow.alborg);
    targetRow.borgscan = sumTwoAccountBrandMetrics(targetRow.borgscan, fromRow.borgscan);
    targetRow.mokhtabarCorporate = sumTwoAccountBrandMetrics(
      targetRow.mokhtabarCorporate,
      fromRow.mokhtabarCorporate
    );
    targetRow.alborgCorporate = sumTwoAccountBrandMetrics(
      targetRow.alborgCorporate,
      fromRow.alborgCorporate
    );
    targetRow.borgscanCorporate = sumTwoAccountBrandMetrics(
      targetRow.borgscanCorporate,
      fromRow.borgscanCorporate
    );
    targetRow.total = sumAccountBrandMetrics(targetRow.mokhtabar, targetRow.alborg, targetRow.borgscan);
  }

  private static String mergeDistinctText(String a, String b) {
    Set<String> parts = new Set<String>();
    if (String.isNotBlank(a)) {
      for (String p : a.split(',')) {
        String t = p != null ? p.trim() : '';
        if (String.isNotBlank(t)) {
          parts.add(t);
        }
      }
    }
    if (String.isNotBlank(b)) {
      for (String p : b.split(',')) {
        String t = p != null ? p.trim() : '';
        if (String.isNotBlank(t)) {
          parts.add(t);
        }
      }
    }
    if (parts.isEmpty()) {
      return null;
    }
    List<String> ordered = new List<String>(parts);
    ordered.sort();
    return String.join(ordered, ', ');
  }

  private static AccountBrandMetrics sumTwoAccountBrandMetrics(
    AccountBrandMetrics a,
    AccountBrandMetrics b
  ) {
    return buildAccountBrandMetrics(
      nvl(a != null ? a.revenue : null) + nvl(b != null ? b.revenue : null),
      nvl(a != null ? a.target : null) + nvl(b != null ? b.target : null),
      nvl(a != null ? a.visits : null) + nvl(b != null ? b.visits : null),
      nvl(a != null ? a.visitTarget : null) + nvl(b != null ? b.visitTarget : null),
      nvl(a != null ? a.tests : null) + nvl(b != null ? b.tests : null)
    );
  }

  private static AccountBrandMetrics buildAccountBrandMetrics(
    Decimal revenue,
    Decimal target,
    Decimal visits,
    Decimal visitTarget,
    Decimal tests
  ) {
    AccountBrandMetrics m = new AccountBrandMetrics();
    m.revenue = nvl(revenue);
    m.target = nvl(target);
    m.visits = nvl(visits);
    m.visitTarget = nvl(visitTarget);
    m.tests = nvl(tests);
    m.testPerVisit = m.visits > 0 ? m.tests / m.visits : null;
    return m;
  }

  private static AccountBrandMetrics sumAccountBrandMetrics(
    AccountBrandMetrics a,
    AccountBrandMetrics b,
    AccountBrandMetrics c
  ) {
    return buildAccountBrandMetrics(
      nvl(a != null ? a.revenue : null) +
        nvl(b != null ? b.revenue : null) +
        nvl(c != null ? c.revenue : null),
      nvl(a != null ? a.target : null) +
        nvl(b != null ? b.target : null) +
        nvl(c != null ? c.target : null),
      nvl(a != null ? a.visits : null) +
        nvl(b != null ? b.visits : null) +
        nvl(c != null ? c.visits : null),
      nvl(a != null ? a.visitTarget : null) +
        nvl(b != null ? b.visitTarget : null) +
        nvl(c != null ? c.visitTarget : null),
      nvl(a != null ? a.tests : null) +
        nvl(b != null ? b.tests : null) +
        nvl(c != null ? c.tests : null)
    );
  }

  private static WorkingDaysBlock buildWorkingDays(
    EmployeeTimeCardPaceService.PaceWorkingDays wd,
    Date asOfDate
  ) {
    WorkingDaysBlock block = new WorkingDaysBlock();
    block.monthWd = wd.totalWorkingDays;
    block.mtdWd = wd.elapsedWorkingDays;
    block.mtdWdPercent = wd.paceRatio != null ? wd.paceRatio * 100 : 0;
    block.remainingWd = Math.max(0, nvlInt(wd.totalWorkingDays) - nvlInt(wd.elapsedWorkingDays));
    block.asOfDate = asOfDate;
    return block;
  }

  private static BrandBlock buildBrand(
    String brandKey,
    String brandLabel,
    String companyName,
    Decimal revenue,
    Decimal target,
    Decimal storedAch,
    Decimal visits,
    Decimal visitTarget,
    Decimal storedVisitAch,
    Decimal paceRatio,
    Commission_Settings__c settings,
    CommissionSchemeLookupService.SettingsCache cache,
    String profileName,
    Boolean isAM
  ) {
    BrandBlock b = new BrandBlock();
    b.brandKey = brandKey;
    b.brandLabel = brandLabel;

    Decimal rev = nvl(revenue);
    Decimal tgt = nvl(target);
    Decimal vis = nvl(visits);
    Decimal visTgt = nvl(visitTarget);
    Decimal fullAch = storedAch != null
      ? nvl(storedAch)
      : EmployeeTimeCardPaceService.achievementPercent(rev, tgt);
    Decimal fullVisAch = storedVisitAch != null
      ? nvl(storedVisitAch)
      : EmployeeTimeCardPaceService.achievementPercent(vis, visTgt);

    Decimal mtdTgt = paceRatio > 0 ? tgt * paceRatio : tgt;
    Decimal mtdVisTgt = paceRatio > 0 ? visTgt * paceRatio : visTgt;
    Decimal mtdAch = EmployeeTimeCardPaceService.achievementPercent(rev, mtdTgt);
    Decimal mtdVisAch = EmployeeTimeCardPaceService.achievementPercent(vis, mtdVisTgt);

    EmployeeTimeCardCommissionService.ChannelCommissionResult fullComm =
      EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        companyName,
        fullAch,
        fullVisAch,
        rev,
        isAM
      );
    EmployeeTimeCardCommissionService.ChannelCommissionResult mtdComm =
      computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        companyName,
        mtdAch,
        mtdVisAch,
        rev,
        isAM
      );

    MetricSlice full = new MetricSlice();
    full.revenue = rev;
    full.target = tgt;
    full.achPercent = fullAch;
    full.visits = vis;
    full.visitTarget = visTgt;
    full.visitAchPercent = fullVisAch;
    full.commRate = fullComm != null ? nvl(fullComm.commissionSchemeRatePct) : 0;
    full.finalCommission = fullComm != null ? nvl(fullComm.amount) : 0;

    MetricSlice mtd = new MetricSlice();
    mtd.revenue = rev;
    mtd.target = mtdTgt;
    mtd.achPercent = mtdAch;
    mtd.visits = vis;
    mtd.visitTarget = mtdVisTgt;
    mtd.visitAchPercent = mtdVisAch;
    mtd.commission = mtdComm != null ? nvl(mtdComm.amount) : 0;
    mtd.remainingRevenue = remaining(mtdTgt, rev);
    mtd.remainingVisits = remaining(mtdVisTgt, vis);

    b.full = full;
    b.mtd = mtd;
    return b;
  }

  private static void attachCorporateMtd(
    BrandBlock brand,
    Decimal revenue,
    Decimal target,
    Decimal storedAch,
    Decimal visits,
    Decimal visitTarget,
    Decimal storedVisitAch,
    Decimal paceRatio
  ) {
    if (brand == null) {
      return;
    }
    brand.mtdCorporate = buildMtdMetricSlice(
      revenue,
      target,
      storedAch,
      visits,
      visitTarget,
      storedVisitAch,
      paceRatio
    );
  }

  private static MetricSlice buildMtdMetricSlice(
    Decimal revenue,
    Decimal target,
    Decimal storedAch,
    Decimal visits,
    Decimal visitTarget,
    Decimal storedVisitAch,
    Decimal paceRatio
  ) {
    Decimal rev = nvl(revenue);
    Decimal tgt = nvl(target);
    Decimal vis = nvl(visits);
    Decimal visTgt = nvl(visitTarget);
    Decimal mtdTgt = paceRatio > 0 ? tgt * paceRatio : tgt;
    Decimal mtdVisTgt = paceRatio > 0 ? visTgt * paceRatio : visTgt;
    MetricSlice mtd = new MetricSlice();
    mtd.revenue = rev;
    mtd.target = mtdTgt;
    mtd.achPercent = EmployeeTimeCardPaceService.achievementPercent(rev, mtdTgt);
    mtd.visits = vis;
    mtd.visitTarget = mtdVisTgt;
    mtd.visitAchPercent = EmployeeTimeCardPaceService.achievementPercent(vis, mtdVisTgt);
    mtd.remainingRevenue = remaining(mtdTgt, rev);
    mtd.remainingVisits = remaining(mtdVisTgt, vis);
    return mtd;
  }

  /**
   * Sheet gate: IF(mtdAch% < 90, 0, schemeRate × revenue). Reuses scheme tier lookup via computeChannelCommission.
   */
  private static EmployeeTimeCardCommissionService.ChannelCommissionResult computeMtdChannelCommission(
    Commission_Settings__c settings,
    CommissionSchemeLookupService.SettingsCache cache,
    String profileName,
    String companyName,
    Decimal mtdAch,
    Decimal mtdVisAch,
    Decimal revenue,
    Boolean isAM
  ) {
    if (nvl(mtdAch) < MTD_COMM_GATE_PCT) {
      return new EmployeeTimeCardCommissionService.ChannelCommissionResult(0, 0, 0);
    }
    return EmployeeTimeCardCommissionService.computeChannelCommission(
      settings,
      cache,
      profileName,
      companyName,
      mtdAch,
      mtdVisAch,
      revenue,
      isAM
    );
  }

  private static BrandBlock buildTotalBrand(
    BrandBlock mokh,
    BrandBlock alborg,
    BrandBlock borgscan,
    Decimal paceRatio
  ) {
    BrandBlock total = new BrandBlock();
    total.brandKey = 'total';
    total.brandLabel = 'Total';

    Decimal rev = nvl(mokh.full.revenue) + nvl(alborg.full.revenue) + nvl(borgscan.full.revenue);
    Decimal tgt = nvl(mokh.full.target) + nvl(alborg.full.target) + nvl(borgscan.full.target);
    Decimal vis = nvl(mokh.full.visits) + nvl(alborg.full.visits) + nvl(borgscan.full.visits);
    Decimal visTgt =
      nvl(mokh.full.visitTarget) + nvl(alborg.full.visitTarget) + nvl(borgscan.full.visitTarget);
    Decimal mtdTgt = paceRatio > 0 ? tgt * paceRatio : tgt;
    Decimal mtdVisTgt = paceRatio > 0 ? visTgt * paceRatio : visTgt;

    MetricSlice full = new MetricSlice();
    full.revenue = rev;
    full.target = tgt;
    full.achPercent = EmployeeTimeCardPaceService.achievementPercent(rev, tgt);
    full.visits = vis;
    full.visitTarget = visTgt;
    full.visitAchPercent = EmployeeTimeCardPaceService.achievementPercent(vis, visTgt);
    full.commRate = null;
    full.finalCommission =
      nvl(mokh.full.finalCommission) +
      nvl(alborg.full.finalCommission) +
      nvl(borgscan.full.finalCommission);

    MetricSlice mtd = new MetricSlice();
    mtd.revenue = rev;
    mtd.target = mtdTgt;
    mtd.achPercent = EmployeeTimeCardPaceService.achievementPercent(rev, mtdTgt);
    mtd.visits = vis;
    mtd.visitTarget = mtdVisTgt;
    mtd.visitAchPercent = EmployeeTimeCardPaceService.achievementPercent(vis, mtdVisTgt);
    mtd.commission =
      nvl(mokh.mtd.commission) + nvl(alborg.mtd.commission) + nvl(borgscan.mtd.commission);
    mtd.remainingRevenue = remaining(mtdTgt, rev);
    mtd.remainingVisits = remaining(mtdVisTgt, vis);

    total.full = full;
    total.mtd = mtd;
    total.mtdCorporate = sumMtdCorporateSlices(
      mokh.mtdCorporate,
      alborg.mtdCorporate,
      borgscan.mtdCorporate
    );
    return total;
  }

  private static MetricSlice sumMtdCorporateSlices(
    MetricSlice a,
    MetricSlice b,
    MetricSlice c
  ) {
    Decimal rev = nvl(a != null ? a.revenue : null) +
      nvl(b != null ? b.revenue : null) +
      nvl(c != null ? c.revenue : null);
    Decimal tgt = nvl(a != null ? a.target : null) +
      nvl(b != null ? b.target : null) +
      nvl(c != null ? c.target : null);
    Decimal vis = nvl(a != null ? a.visits : null) +
      nvl(b != null ? b.visits : null) +
      nvl(c != null ? c.visits : null);
    Decimal visTgt = nvl(a != null ? a.visitTarget : null) +
      nvl(b != null ? b.visitTarget : null) +
      nvl(c != null ? c.visitTarget : null);
    MetricSlice mtd = new MetricSlice();
    mtd.revenue = rev;
    mtd.target = tgt;
    mtd.achPercent = EmployeeTimeCardPaceService.achievementPercent(rev, tgt);
    mtd.visits = vis;
    mtd.visitTarget = visTgt;
    mtd.visitAchPercent = EmployeeTimeCardPaceService.achievementPercent(vis, visTgt);
    mtd.remainingRevenue = remaining(tgt, rev);
    mtd.remainingVisits = remaining(visTgt, vis);
    return mtd;
  }

  private static CommissionStrip buildCommissionStrip(
    Employee_Time_Card__c card,
    Decimal paceRatio,
    CommissionSchemeLookupService.SettingsCache cache,
    Commission_Settings__c settings,
    String userCompany,
    String businessSegment,
    String profileName
  ) {
    // ponytail: MTD ach on clone (targets stay full) — unlike Pace buildProjectedTimeCard which projects to month-end
    Employee_Time_Card__c mtdCard = buildMtdAchTimeCard(card, paceRatio);

    Decimal walkInChannel = sumMtdChannelCommissions(
      card,
      mtdCard,
      settings,
      cache,
      profileName,
      false
    );
    Decimal corpChannel = sumMtdChannelCommissions(
      card,
      mtdCard,
      settings,
      cache,
      profileName,
      true
    );
    mtdCard.Total_Walk_in_Commission__c = walkInChannel;
    mtdCard.Total_Corporate_Commission__c = corpChannel;
    mtdCard.Salary_This_Month__c = card.Salary_This_Month__c;

    Decimal walkInScore = ETCScoreCommissionService.calculateWalkInScore(
      mtdCard,
      userCompany,
      businessSegment,
      cache
    );
    Decimal corpScore = ETCScoreCommissionService.calculateCorporateScore(
      mtdCard,
      userCompany,
      businessSegment,
      cache
    );
    Decimal salary = nvl(card.Salary_This_Month__c);
    Decimal walkInScoreComm = ETCScoreCommissionService.scoreToSalaryCommission(
      walkInScore,
      salary,
      userCompany,
      businessSegment
    );
    Decimal corpScoreComm = ETCScoreCommissionService.scoreToSalaryCommission(
      corpScore,
      salary,
      userCompany,
      businessSegment
    );
    Decimal combinedScore = nvl(walkInScore) + nvl(corpScore);
    Decimal scoreCommission = nvl(walkInScoreComm) + nvl(corpScoreComm);
    Decimal mtdCommission = nvl(walkInChannel) + nvl(corpChannel);

    CommissionStrip strip = new CommissionStrip();
    strip.mtdCommission = mtdCommission;
    strip.score = combinedScore;
    strip.grossSalary = salary;
    strip.scoreCommission = scoreCommission;
    strip.salaryPercent = salary > 0 ? (scoreCommission / salary) * 100 : 0;
    strip.expectedFinal = ETCScoreCommissionService.computeUncappedFinalCommission(
      salary,
      walkInScore,
      corpScore,
      walkInChannel,
      corpChannel,
      walkInScoreComm,
      corpScoreComm
    );
    strip.payrollNote = salary <= 0 ? 'Salary not set for this month.' : null;
    return strip;
  }

  private static Employee_Time_Card__c buildMtdAchTimeCard(
    Employee_Time_Card__c card,
    Decimal paceRatio
  ) {
    Decimal ratio = paceRatio != null && paceRatio > 0 ? paceRatio : 1;
    Employee_Time_Card__c p = card.clone(false, true, false, false);
    p.Walk_in_Revenue_Ach__c = mtdAch(
      card.Walk_in_Revenue__c,
      card.Walk_in_Revenue_Target__c,
      ratio
    );
    p.Walk_in_Visits_Ach__c = mtdAch(
      card.Walk_in_Visits__c,
      card.Walk_in_Visits_Target__c,
      ratio
    );
    p.Al_Mokhtabar_Walk_in_Revenue_Ach__c = mtdAch(
      card.Al_Mokhtabar_Walk_in_Revenue__c,
      card.Al_Mokhtabar_Walk_in_Revenue_Target__c,
      ratio
    );
    p.Al_Mokhtabar_Walk_in_Visits_Ach__c = mtdAch(
      card.Al_Mokhtabar_Walk_in_Visits__c,
      card.Al_Mokhtabar_Walk_in_Visits_Target__c,
      ratio
    );
    p.Al_Borg_Walk_in_Revenue_Ach__c = mtdAch(
      card.Al_Borg_Walk_in_Revenue__c,
      card.Al_Borg_Walk_in_Revenue_Target__c,
      ratio
    );
    p.Al_Borg_Walk_in_Visits_Ach__c = mtdAch(
      card.Al_Borg_Walk_in_Visits__c,
      card.Al_Borg_Walk_in_Visits_Target__c,
      ratio
    );
    p.Al_Borg_Scan_Walk_in_Revenue_Ach__c = mtdAch(
      card.Al_Borg_Scan_Walk_in_Revenue__c,
      card.Al_Borg_Scan_Walk_in_Revenue_Target__c,
      ratio
    );
    p.Al_Borg_Scan_Walk_in_Visits_Ach__c = mtdAch(
      card.Al_Borg_Scan_Walk_in_Visits__c,
      card.Al_Borg_Scan_Walk_in_Visits_Target__c,
      ratio
    );
    p.Al_Mokhtabar_Corp_Revenue_Ach__c = mtdAch(
      card.Al_Mokhtabar_Corp_Revenue__c,
      card.Al_Mokhtabar_Corp_Revenue_Target__c,
      ratio
    );
    p.Al_Mokhtabar_Corp_Visits_Ach__c = mtdAch(
      card.Al_Mokhtabar_Corp_Visits__c,
      card.Al_Mokhtabar_Corp_Visits_Target__c,
      ratio
    );
    p.Al_Borg_Corp_Revenue_Ach__c = mtdAch(
      card.Al_Borg_Corp_Revenue__c,
      card.Al_Borg_Corp_Revenue_Target__c,
      ratio
    );
    p.Al_Borg_Corp_Visits_Ach__c = mtdAch(
      card.Al_Borg_Corp_Visits__c,
      card.Al_Borg_Corp_Visits_Target__c,
      ratio
    );
    p.Al_Borg_Scan_Corp_Revenue_Ach__c = mtdAch(
      card.Al_Borg_Scan_Corp_Revenue__c,
      card.Al_Borg_Scan_Corp_Revenue_Target__c,
      ratio
    );
    p.Al_Borg_Scan_Corp_Visits_Ach__c = mtdAch(
      card.Al_Borg_Scan_Corp_Visits__c,
      card.Al_Borg_Scan_Corp_Visits_Target__c,
      ratio
    );
    return p;
  }

  private static Decimal mtdAch(Decimal actual, Decimal fullTarget, Decimal paceRatio) {
    Decimal mtdTarget = paceRatio > 0 ? nvl(fullTarget) * paceRatio : nvl(fullTarget);
    return EmployeeTimeCardPaceService.achievementPercent(actual, mtdTarget);
  }

  private static Decimal sumMtdChannelCommissions(
    Employee_Time_Card__c card,
    Employee_Time_Card__c mtdCard,
    Commission_Settings__c settings,
    CommissionSchemeLookupService.SettingsCache cache,
    String profileName,
    Boolean corporate
  ) {
    Decimal mokh;
    Decimal borg;
    Decimal scan;
    if (!corporate) {
      mokh = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Al Mokhtabar',
        mtdCard.Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        mtdCard.Al_Mokhtabar_Walk_in_Visits_Ach__c,
        card.Al_Mokhtabar_Walk_in_Revenue__c,
        false
      ).amount;
      borg = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Al Borg',
        mtdCard.Al_Borg_Walk_in_Revenue_Ach__c,
        mtdCard.Al_Borg_Walk_in_Visits_Ach__c,
        card.Al_Borg_Walk_in_Revenue__c,
        false
      ).amount;
      scan = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Borgscan',
        mtdCard.Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        mtdCard.Al_Borg_Scan_Walk_in_Visits_Ach__c,
        card.Al_Borg_Scan_Walk_in_Revenue__c,
        false
      ).amount;
    } else {
      mokh = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Al Mokhtabar',
        mtdCard.Al_Mokhtabar_Corp_Revenue_Ach__c,
        mtdCard.Al_Mokhtabar_Corp_Visits_Ach__c,
        card.Al_Mokhtabar_Corp_Revenue__c,
        true
      ).amount;
      borg = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Al Borg',
        mtdCard.Al_Borg_Corp_Revenue_Ach__c,
        mtdCard.Al_Borg_Corp_Visits_Ach__c,
        card.Al_Borg_Corp_Revenue__c,
        true
      ).amount;
      scan = computeMtdChannelCommission(
        settings,
        cache,
        profileName,
        'Borgscan',
        mtdCard.Al_Borg_Scan_Corp_Revenue_Ach__c,
        mtdCard.Al_Borg_Scan_Corp_Visits_Ach__c,
        card.Al_Borg_Scan_Corp_Revenue__c,
        true
      ).amount;
    }
    String userCompany = card.Employee__r != null ? card.Employee__r.Company__c : null;
    String businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    return ETCScoreCommissionService.computeTotalChannelCommission(
      mokh,
      borg,
      scan,
      userCompany,
      businessSegment
    );
  }

  private static Decimal remaining(Decimal target, Decimal actual) {
    Decimal gap = nvl(target) - nvl(actual);
    return gap > 0 ? gap : 0;
  }

  /**
   * PACE.xlsx YTD: sum months 1..current (current targets MTD-prorated);
   * Expected Closing = YTD Rev + (FY Target − YTD Target); Year WD via day entries or weekend walk.
   */
  private static void fillYtd(
    MtdYtdResult result,
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> currentDayEntries,
    EmployeeTimeCardPaceService.PaceWorkingDays currentWd,
    Decimal paceRatio
  ) {
    if (card.Time_Card_Month_Start_Date__c == null || card.Employee__c == null) {
      return;
    }

    Integer year = card.Time_Card_Month_Start_Date__c.year();
    Integer currentMonth = card.Time_Card_Month_Start_Date__c.month();
    String department = card.Employee__r != null ? card.Employee__r.Department : null;
    Decimal ratio = paceRatio != null && paceRatio > 0 ? paceRatio : 1;

    Map<Integer, Employee_Time_Card__c> byMonth = loadYearCardsByMonth(card.Employee__c, year);
    byMonth.put(currentMonth, card);

    Set<Id> cardIds = new Set<Id>();
    for (Employee_Time_Card__c c : byMonth.values()) {
      if (c != null && c.Id != null) {
        cardIds.add(c.Id);
      }
    }
    Map<Id, List<Employee_Time_Card_Day_Entry__c>> entriesByCard = queryDayEntriesByCardIds(cardIds);
    if (card.Id != null) {
      entriesByCard.put(card.Id, currentDayEntries);
    }

    Decimal mokhYtdRev = 0;
    Decimal mokhYtdTgt = 0;
    Decimal mokhFyTgt = 0;
    Decimal alborgYtdRev = 0;
    Decimal alborgYtdTgt = 0;
    Decimal alborgFyTgt = 0;
    Decimal scanYtdRev = 0;
    Decimal scanYtdTgt = 0;
    Decimal scanFyTgt = 0;

    Decimal mokhCorpYtdRev = 0;
    Decimal mokhCorpYtdTgt = 0;
    Decimal mokhCorpFyTgt = 0;
    Decimal alborgCorpYtdRev = 0;
    Decimal alborgCorpYtdTgt = 0;
    Decimal alborgCorpFyTgt = 0;
    Decimal scanCorpYtdRev = 0;
    Decimal scanCorpYtdTgt = 0;
    Decimal scanCorpFyTgt = 0;

    Integer yearWd = 0;
    Integer ytdWd = 0;

    for (Integer m = 1; m <= 12; m++) {
      Employee_Time_Card__c monthCard = byMonth.get(m);
      Integer monthWd = resolveMonthWorkingDays(
        year,
        m,
        monthCard,
        monthCard != null ? entriesByCard.get(monthCard.Id) : null,
        department
      );
      yearWd += monthWd;
      if (m < currentMonth) {
        ytdWd += monthWd;
      } else if (m == currentMonth) {
        ytdWd += nvlInt(currentWd.elapsedWorkingDays);
      }

      if (monthCard == null) {
        continue;
      }

      Decimal mokhRev = nvl(monthCard.Al_Mokhtabar_Walk_in_Revenue__c);
      Decimal mokhTgt = nvl(monthCard.Al_Mokhtabar_Walk_in_Revenue_Target__c);
      Decimal alborgRev = nvl(monthCard.Al_Borg_Walk_in_Revenue__c);
      Decimal alborgTgt = nvl(monthCard.Al_Borg_Walk_in_Revenue_Target__c);
      Decimal scanRev = nvl(monthCard.Al_Borg_Scan_Walk_in_Revenue__c);
      Decimal scanTgt = nvl(monthCard.Al_Borg_Scan_Walk_in_Revenue_Target__c);

      Decimal mokhCorpRev = nvl(monthCard.Al_Mokhtabar_Corp_Revenue__c);
      Decimal mokhCorpTgt = nvl(monthCard.Al_Mokhtabar_Corp_Revenue_Target__c);
      Decimal alborgCorpRev = nvl(monthCard.Al_Borg_Corp_Revenue__c);
      Decimal alborgCorpTgt = nvl(monthCard.Al_Borg_Corp_Revenue_Target__c);
      Decimal scanCorpRev = nvl(monthCard.Al_Borg_Scan_Corp_Revenue__c);
      Decimal scanCorpTgt = nvl(monthCard.Al_Borg_Scan_Corp_Revenue_Target__c);

      mokhFyTgt += mokhTgt;
      alborgFyTgt += alborgTgt;
      scanFyTgt += scanTgt;
      mokhCorpFyTgt += mokhCorpTgt;
      alborgCorpFyTgt += alborgCorpTgt;
      scanCorpFyTgt += scanCorpTgt;

      if (m < currentMonth) {
        mokhYtdRev += mokhRev;
        mokhYtdTgt += mokhTgt;
        alborgYtdRev += alborgRev;
        alborgYtdTgt += alborgTgt;
        scanYtdRev += scanRev;
        scanYtdTgt += scanTgt;
        mokhCorpYtdRev += mokhCorpRev;
        mokhCorpYtdTgt += mokhCorpTgt;
        alborgCorpYtdRev += alborgCorpRev;
        alborgCorpYtdTgt += alborgCorpTgt;
        scanCorpYtdRev += scanCorpRev;
        scanCorpYtdTgt += scanCorpTgt;
      } else if (m == currentMonth) {
        mokhYtdRev += mokhRev;
        mokhYtdTgt += mokhTgt * ratio;
        alborgYtdRev += alborgRev;
        alborgYtdTgt += alborgTgt * ratio;
        scanYtdRev += scanRev;
        scanYtdTgt += scanTgt * ratio;
        mokhCorpYtdRev += mokhCorpRev;
        mokhCorpYtdTgt += mokhCorpTgt * ratio;
        alborgCorpYtdRev += alborgCorpRev;
        alborgCorpYtdTgt += alborgCorpTgt * ratio;
        scanCorpYtdRev += scanCorpRev;
        scanCorpYtdTgt += scanCorpTgt * ratio;
      }
    }

    YtdBlock mokhYtd = buildYtdBlock(mokhYtdRev, mokhYtdTgt, mokhFyTgt);
    YtdBlock alborgYtd = buildYtdBlock(alborgYtdRev, alborgYtdTgt, alborgFyTgt);
    YtdBlock scanYtd = buildYtdBlock(scanYtdRev, scanYtdTgt, scanFyTgt);
    YtdBlock totalYtd = buildYtdBlock(
      mokhYtdRev + alborgYtdRev + scanYtdRev,
      mokhYtdTgt + alborgYtdTgt + scanYtdTgt,
      mokhFyTgt + alborgFyTgt + scanFyTgt
    );

    YtdBlock mokhCorpYtd = buildYtdBlock(mokhCorpYtdRev, mokhCorpYtdTgt, mokhCorpFyTgt);
    YtdBlock alborgCorpYtd = buildYtdBlock(alborgCorpYtdRev, alborgCorpYtdTgt, alborgCorpFyTgt);
    YtdBlock scanCorpYtd = buildYtdBlock(scanCorpYtdRev, scanCorpYtdTgt, scanCorpFyTgt);
    YtdBlock totalCorpYtd = buildYtdBlock(
      mokhCorpYtdRev + alborgCorpYtdRev + scanCorpYtdRev,
      mokhCorpYtdTgt + alborgCorpYtdTgt + scanCorpYtdTgt,
      mokhCorpFyTgt + alborgCorpFyTgt + scanCorpFyTgt
    );

    result.ytd = totalYtd;
    if (result.brands != null) {
      for (BrandBlock b : result.brands) {
        if (b.brandKey == 'total') {
          b.ytd = totalYtd;
          b.ytdCorporate = totalCorpYtd;
        } else if (b.brandKey == 'mokhtabar') {
          b.ytd = mokhYtd;
          b.ytdCorporate = mokhCorpYtd;
        } else if (b.brandKey == 'alborg') {
          b.ytd = alborgYtd;
          b.ytdCorporate = alborgCorpYtd;
        } else if (b.brandKey == 'borgscan') {
          b.ytd = scanYtd;
          b.ytdCorporate = scanCorpYtd;
        }
      }
    }

    if (result.workingDays != null) {
      result.workingDays.yearWd = yearWd;
      result.workingDays.ytdWd = ytdWd;
      result.workingDays.ytdWdPercent = yearWd > 0
        ? (Decimal.valueOf(ytdWd) / Decimal.valueOf(yearWd)) * 100
        : 0;
      result.workingDays.remainingYearWd = Math.max(0, yearWd - ytdWd);
    }
  }

  private static YtdBlock buildYtdBlock(Decimal ytdRevenue, Decimal ytdTarget, Decimal fyTarget) {
    YtdBlock y = new YtdBlock();
    y.ytdRevenue = nvl(ytdRevenue);
    y.ytdTarget = nvl(ytdTarget);
    y.fyTarget = nvl(fyTarget);
    y.ytdAchPercent = EmployeeTimeCardPaceService.achievementPercent(y.ytdRevenue, y.ytdTarget);
    y.ytdRemaining = remaining(y.ytdTarget, y.ytdRevenue);
    // Sheet: next months = FY Target − YTD Target (includes unprorated remainder of current month)
    y.nextMonthsTarget = remaining(y.fyTarget, y.ytdTarget);
    y.expectedClosing = y.ytdRevenue + y.nextMonthsTarget;
    y.expectedClosingPercent = EmployeeTimeCardPaceService.achievementPercent(
      y.expectedClosing,
      y.fyTarget
    );
    y.fyRemaining = remaining(y.fyTarget, y.expectedClosing);
    return y;
  }

  private static Map<Integer, Employee_Time_Card__c> loadYearCardsByMonth(Id employeeId, Integer year) {
    Date yearStart = Date.newInstance(year, 1, 1);
    Date yearEnd = Date.newInstance(year, 12, 1);
    Map<Integer, Employee_Time_Card__c> byMonth = new Map<Integer, Employee_Time_Card__c>();
    for (Employee_Time_Card__c c : [
      SELECT
        Id,
        Time_Card_Month_Start_Date__c,
        Time_Card_Month_End_Date__c,
        Al_Mokhtabar_Walk_in_Revenue__c,
        Al_Mokhtabar_Walk_in_Revenue_Target__c,
        Al_Borg_Walk_in_Revenue__c,
        Al_Borg_Walk_in_Revenue_Target__c,
        Al_Borg_Scan_Walk_in_Revenue__c,
        Al_Borg_Scan_Walk_in_Revenue_Target__c,
        Al_Mokhtabar_Corp_Revenue__c,
        Al_Mokhtabar_Corp_Revenue_Target__c,
        Al_Borg_Corp_Revenue__c,
        Al_Borg_Corp_Revenue_Target__c,
        Al_Borg_Scan_Corp_Revenue__c,
        Al_Borg_Scan_Corp_Revenue_Target__c
      FROM Employee_Time_Card__c
      WHERE
        Employee__c = :employeeId
        AND Time_Card_Month_Start_Date__c >= :yearStart
        AND Time_Card_Month_Start_Date__c <= :yearEnd
    ]) {
      if (c.Time_Card_Month_Start_Date__c != null) {
        byMonth.put(c.Time_Card_Month_Start_Date__c.month(), c);
      }
    }
    return byMonth;
  }

  private static Map<Id, List<Employee_Time_Card_Day_Entry__c>> queryDayEntriesByCardIds(Set<Id> cardIds) {
    Map<Id, List<Employee_Time_Card_Day_Entry__c>> byCard =
      new Map<Id, List<Employee_Time_Card_Day_Entry__c>>();
    if (cardIds == null || cardIds.isEmpty()) {
      return byCard;
    }
    for (Employee_Time_Card_Day_Entry__c e : [
      SELECT Id, Employee_Time_Card__c, Date__c, Calendar_Working_Days__c
      FROM Employee_Time_Card_Day_Entry__c
      WHERE Employee_Time_Card__c IN :cardIds
      ORDER BY Date__c ASC
    ]) {
      if (!byCard.containsKey(e.Employee_Time_Card__c)) {
        byCard.put(e.Employee_Time_Card__c, new List<Employee_Time_Card_Day_Entry__c>());
      }
      byCard.get(e.Employee_Time_Card__c).add(e);
    }
    return byCard;
  }

  /**
   * Month WD from day-entry Calendar_Working_Days, else weekend walk.
   * // ponytail: never estimate Year WD as monthWd × 12
   */
  private static Integer resolveMonthWorkingDays(
    Integer year,
    Integer month,
    Employee_Time_Card__c monthCard,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    String department
  ) {
    if (dayEntries != null && !dayEntries.isEmpty()) {
      Integer total = 0;
      for (Employee_Time_Card_Day_Entry__c entry : dayEntries) {
        total += nvl(entry.Calendar_Working_Days__c).intValue();
      }
      return total;
    }
    Date startDate = monthCard != null && monthCard.Time_Card_Month_Start_Date__c != null
      ? monthCard.Time_Card_Month_Start_Date__c
      : Date.newInstance(year, month, 1);
    Date endDate = monthCard != null && monthCard.Time_Card_Month_End_Date__c != null
      ? monthCard.Time_Card_Month_End_Date__c
      : startDate.addMonths(1).addDays(-1);
    return countCalendarWorkingDays(startDate, endDate, department);
  }

  private static Integer countCalendarWorkingDays(Date startDate, Date endDate, String department) {
    if (startDate == null || endDate == null || startDate > endDate) {
      return 0;
    }
    Integer total = 0;
    Date cursor = startDate;
    while (cursor <= endDate) {
      if (!EmployeeTimeCardFlowHelper.isWeekendDay(cursor, department)) {
        total++;
      }
      cursor = cursor.addDays(1);
    }
    return total;
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }

  private static Integer nvlInt(Integer value) {
    return value == null ? 0 : value;
  }
}