/**
 * Monthly performance export (CSV + executive PDF model) for pace dashboard admins.
 */
public without sharing class EmployeeTimeCardPaceExportService {

  private static final Integer DEFAULT_TOP_PER_COMPANY = 5;

  public class PaceExportRow {
    @AuraEnabled public Id employeeUserId { get; set; }
    @AuraEnabled public String employeeName { get; set; }
    @AuraEnabled public String company { get; set; }
    @AuraEnabled public String businessSegment { get; set; }
    @AuraEnabled public String externalId { get; set; }
    @AuraEnabled public Id timeCardId { get; set; }
    @AuraEnabled public Date monthStart { get; set; }
    @AuraEnabled public Decimal walkInRevenueActual { get; set; }
    @AuraEnabled public Decimal walkInRevenueTarget { get; set; }
    @AuraEnabled public Decimal walkInRevenueAchPercent { get; set; }
    @AuraEnabled public Decimal walkInRevenueProjectedAchPercent { get; set; }
    @AuraEnabled public Decimal walkInVisitsActual { get; set; }
    @AuraEnabled public Decimal walkInVisitsTarget { get; set; }
    @AuraEnabled public Decimal walkInVisitsAchPercent { get; set; }
    @AuraEnabled public Decimal walkInVisitsProjectedAchPercent { get; set; }
    @AuraEnabled public Decimal corpRevenueActual { get; set; }
    @AuraEnabled public Decimal corpRevenueTarget { get; set; }
    @AuraEnabled public Decimal corpRevenueAchPercent { get; set; }
    @AuraEnabled public Decimal corpRevenueProjectedAchPercent { get; set; }
    @AuraEnabled public Decimal corpVisitsActual { get; set; }
    @AuraEnabled public Decimal corpVisitsTarget { get; set; }
    @AuraEnabled public Decimal corpVisitsAchPercent { get; set; }
    @AuraEnabled public Decimal corpVisitsProjectedAchPercent { get; set; }
    @AuraEnabled public Decimal mokhtabarWiRevActual { get; set; }
    @AuraEnabled public Decimal mokhtabarWiRevTarget { get; set; }
    @AuraEnabled public Decimal mokhtabarWiRevAchPercent { get; set; }
    @AuraEnabled public Decimal mokhtabarWiVisActual { get; set; }
    @AuraEnabled public Decimal mokhtabarWiVisTarget { get; set; }
    @AuraEnabled public Decimal mokhtabarWiVisAchPercent { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpRevActual { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpRevTarget { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpRevAchPercent { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpVisActual { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpVisTarget { get; set; }
    @AuraEnabled public Decimal mokhtabarCorpVisAchPercent { get; set; }
    @AuraEnabled public Decimal alborgWiRevActual { get; set; }
    @AuraEnabled public Decimal alborgWiRevTarget { get; set; }
    @AuraEnabled public Decimal alborgWiRevAchPercent { get; set; }
    @AuraEnabled public Decimal alborgWiVisActual { get; set; }
    @AuraEnabled public Decimal alborgWiVisTarget { get; set; }
    @AuraEnabled public Decimal alborgWiVisAchPercent { get; set; }
    @AuraEnabled public Decimal alborgCorpRevActual { get; set; }
    @AuraEnabled public Decimal alborgCorpRevTarget { get; set; }
    @AuraEnabled public Decimal alborgCorpRevAchPercent { get; set; }
    @AuraEnabled public Decimal alborgCorpVisActual { get; set; }
    @AuraEnabled public Decimal alborgCorpVisTarget { get; set; }
    @AuraEnabled public Decimal alborgCorpVisAchPercent { get; set; }
    @AuraEnabled public Decimal borgscanWiRevActual { get; set; }
    @AuraEnabled public Decimal borgscanWiRevTarget { get; set; }
    @AuraEnabled public Decimal borgscanWiRevAchPercent { get; set; }
    @AuraEnabled public Decimal borgscanWiVisActual { get; set; }
    @AuraEnabled public Decimal borgscanWiVisTarget { get; set; }
    @AuraEnabled public Decimal borgscanWiVisAchPercent { get; set; }
    @AuraEnabled public Decimal borgscanCorpRevActual { get; set; }
    @AuraEnabled public Decimal borgscanCorpRevTarget { get; set; }
    @AuraEnabled public Decimal borgscanCorpRevAchPercent { get; set; }
    @AuraEnabled public Decimal borgscanCorpVisActual { get; set; }
    @AuraEnabled public Decimal borgscanCorpVisTarget { get; set; }
    @AuraEnabled public Decimal borgscanCorpVisAchPercent { get; set; }
    @AuraEnabled public Decimal walkInScore { get; set; }
    @AuraEnabled public Decimal corporateScore { get; set; }
    @AuraEnabled public Decimal currentWalkInCommission { get; set; }
    @AuraEnabled public Decimal currentCorpCommission { get; set; }
    @AuraEnabled public Decimal currentFinalCommission { get; set; }
    @AuraEnabled public Decimal projectedWalkInCommission { get; set; }
    @AuraEnabled public Decimal projectedCorpCommission { get; set; }
    @AuraEnabled public Decimal projectedFinalCommission { get; set; }
    @AuraEnabled public Decimal salary { get; set; }
    @AuraEnabled public Decimal commissionCap { get; set; }
    @AuraEnabled public Decimal callRatePercent { get; set; }
    @AuraEnabled public String paceStatus { get; set; }
    @AuraEnabled public Integer badgeCount { get; set; }
    @AuraEnabled public Integer streakDays { get; set; }
    @AuraEnabled public Decimal timeOffDays { get; set; }
  }

  public class PaceCompanySummary {
    @AuraEnabled public String company { get; set; }
    @AuraEnabled public Integer employeeCount { get; set; }
    @AuraEnabled public Decimal totalWalkInRevenue { get; set; }
    @AuraEnabled public Decimal totalCorpRevenue { get; set; }
    @AuraEnabled public Decimal totalRevenue { get; set; }
    @AuraEnabled public Decimal totalCurrentFinalCommission { get; set; }
    @AuraEnabled public Decimal totalProjectedFinalCommission { get; set; }
    @AuraEnabled public Decimal avgProjectedWalkInRevAchPercent { get; set; }
    @AuraEnabled public Decimal avgCallRatePercent { get; set; }
    @AuraEnabled public Decimal walkInRevenueSharePercent { get; set; }
    @AuraEnabled public Decimal corpRevenueSharePercent { get; set; }
  }

  public class PaceTopPerformer {
    @AuraEnabled public String company { get; set; }
    @AuraEnabled public Integer rank { get; set; }
    @AuraEnabled public String employeeName { get; set; }
    @AuraEnabled public String metricLabel { get; set; }
    @AuraEnabled public String metricValue { get; set; }
  }

  public class PaceExecutiveReportModel {
    @AuraEnabled public Integer year { get; set; }
    @AuraEnabled public Integer month { get; set; }
    @AuraEnabled public String monthLabel { get; set; }
    @AuraEnabled public Datetime generatedAt { get; set; }
    @AuraEnabled public Integer totalEmployees { get; set; }
    @AuraEnabled public Decimal grandTotalWalkInRevenue { get; set; }
    @AuraEnabled public Decimal grandTotalCorpRevenue { get; set; }
    @AuraEnabled public Decimal grandTotalCurrentCommission { get; set; }
    @AuraEnabled public Decimal grandTotalProjectedCommission { get; set; }
    @AuraEnabled public List<PaceCompanySummary> companySummaries { get; set; }
    @AuraEnabled public List<PaceTopPerformer> topPerformers { get; set; }
    @AuraEnabled public List<PaceExportRow> employeeRows { get; set; }
  }

  public static List<PaceExportRow> loadExportRows(Integer year, Integer month) {
    EmployeeTimeCardPaceTeamQuery.MonthLoadResult loaded =
      EmployeeTimeCardPaceTeamQuery.loadAllCardsWithDayEntries(year, month);
    List<PaceExportRow> rows = new List<PaceExportRow>();
    Date asOfDate = Date.today();
    CommissionSchemeLookupService.SettingsCache settingsCache =
      CommissionSchemeLookupService.loadActiveSettings();

    for (Employee_Time_Card__c card : loaded.cards) {
      List<Employee_Time_Card_Day_Entry__c> entries = loaded.entriesByCard.containsKey(card.Id)
        ? loaded.entriesByCard.get(card.Id)
        : new List<Employee_Time_Card_Day_Entry__c>();
      EmployeeTimeCardPaceService.PaceDetailResult detail =
        EmployeeTimeCardPaceService.buildPaceDetailForExport(
          card,
          entries,
          asOfDate,
          settingsCache
        );
      rows.add(buildExportRow(card, detail));
    }
    return rows;
  }

  public static PaceExecutiveReportModel buildExecutiveReportModel(Integer year, Integer month) {
    List<PaceExportRow> rows = loadExportRows(year, month);
    PaceExecutiveReportModel model = new PaceExecutiveReportModel();
    model.year = year;
    model.month = month;
    model.monthLabel = formatMonthLabel(year, month);
    model.generatedAt = System.now();
    model.employeeRows = rows;
    model.totalEmployees = rows.size();
    model.companySummaries = buildCompanySummaries(rows);
    model.topPerformers = buildTopPerformersByCompany(rows, DEFAULT_TOP_PER_COMPANY);

    Decimal grandWi = 0;
    Decimal grandCorp = 0;
    Decimal grandCurrent = 0;
    Decimal grandProjected = 0;
    for (PaceCompanySummary summary : model.companySummaries) {
      grandWi += nvl(summary.totalWalkInRevenue);
      grandCorp += nvl(summary.totalCorpRevenue);
      grandCurrent += nvl(summary.totalCurrentFinalCommission);
      grandProjected += nvl(summary.totalProjectedFinalCommission);
    }
    model.grandTotalWalkInRevenue = grandWi;
    model.grandTotalCorpRevenue = grandCorp;
    model.grandTotalCurrentCommission = grandCurrent;
    model.grandTotalProjectedCommission = grandProjected;
    return model;
  }

  public static List<PaceCompanySummary> buildCompanySummaries(List<PaceExportRow> rows) {
    Map<String, PaceCompanySummary> byCompany = new Map<String, PaceCompanySummary>();
    for (PaceExportRow row : rows) {
      String companyKey = String.isNotBlank(row.company) ? row.company : 'Unknown';
      if (!byCompany.containsKey(companyKey)) {
        PaceCompanySummary summary = new PaceCompanySummary();
        summary.company = companyKey;
        summary.employeeCount = 0;
        byCompany.put(companyKey, summary);
      }
      PaceCompanySummary summary = byCompany.get(companyKey);
      summary.employeeCount++;
      summary.totalWalkInRevenue = nvl(summary.totalWalkInRevenue) + nvl(row.walkInRevenueActual);
      summary.totalCorpRevenue = nvl(summary.totalCorpRevenue) + nvl(row.corpRevenueActual);
      summary.totalCurrentFinalCommission =
        nvl(summary.totalCurrentFinalCommission) + nvl(row.currentFinalCommission);
      summary.totalProjectedFinalCommission =
        nvl(summary.totalProjectedFinalCommission) + nvl(row.projectedFinalCommission);
      summary.avgProjectedWalkInRevAchPercent =
        nvl(summary.avgProjectedWalkInRevAchPercent) + nvl(row.walkInRevenueProjectedAchPercent);
      summary.avgCallRatePercent = nvl(summary.avgCallRatePercent) + nvl(row.callRatePercent);
    }

    List<PaceCompanySummary> summaries = new List<PaceCompanySummary>();
    for (PaceCompanySummary summary : byCompany.values()) {
      if (summary.employeeCount > 0) {
        summary.avgProjectedWalkInRevAchPercent =
          summary.avgProjectedWalkInRevAchPercent / summary.employeeCount;
        summary.avgCallRatePercent = summary.avgCallRatePercent / summary.employeeCount;
      }
      summary.totalRevenue = nvl(summary.totalWalkInRevenue) + nvl(summary.totalCorpRevenue);
      Decimal totalRev = nvl(summary.totalRevenue);
      if (totalRev > 0) {
        summary.walkInRevenueSharePercent = (nvl(summary.totalWalkInRevenue) / totalRev) * 100;
        summary.corpRevenueSharePercent = (nvl(summary.totalCorpRevenue) / totalRev) * 100;
      }
      summaries.add(summary);
    }
    summaries.sort(new CompanySummaryComparator());
    return summaries;
  }

  public static List<PaceTopPerformer> buildTopPerformersByCompany(
    List<PaceExportRow> rows,
    Integer limitPerCompany
  ) {
    Integer safeLimit = limitPerCompany == null || limitPerCompany < 1 ? DEFAULT_TOP_PER_COMPANY : limitPerCompany;
    Map<String, List<PaceExportRow>> byCompany = new Map<String, List<PaceExportRow>>();
    for (PaceExportRow row : rows) {
      String companyKey = String.isNotBlank(row.company) ? row.company : 'Unknown';
      if (!byCompany.containsKey(companyKey)) {
        byCompany.put(companyKey, new List<PaceExportRow>());
      }
      byCompany.get(companyKey).add(row);
    }

    List<PaceTopPerformer> performers = new List<PaceTopPerformer>();
    for (String companyKey : byCompany.keySet()) {
      List<PaceExportRow> companyRows = byCompany.get(companyKey);
      List<PaceExportRow> byCommission = new List<PaceExportRow>(companyRows);
      byCommission.sort(new ProjectedCommissionComparator());
      addTopPerformers(performers, companyKey, byCommission, safeLimit, 'Projected commission', 'projectedCommission');
      List<PaceExportRow> byRev = new List<PaceExportRow>(companyRows);
      byRev.sort(new ProjectedRevComparator());
      addTopPerformers(performers, companyKey, byRev, safeLimit, 'Projected walk-in revenue %', 'projectedRev');
      List<PaceExportRow> byCallRate = new List<PaceExportRow>(companyRows);
      byCallRate.sort(new CallRateComparator());
      addTopPerformers(performers, companyKey, byCallRate, safeLimit, 'Call rate %', 'callRate');
    }
    return performers;
  }

  public static String buildCsv(List<PaceExportRow> rows) {
    List<String> headers = getCsvHeaders();
    List<String> lines = new List<String>();
    lines.add(String.join(headers, ','));
    for (PaceExportRow row : rows) {
      lines.add(String.join(getCsvValues(row), ','));
    }
    return String.join(lines, '\n');
  }

  private static PaceExportRow buildExportRow(
    Employee_Time_Card__c card,
    EmployeeTimeCardPaceService.PaceDetailResult detail
  ) {
    PaceExportRow row = new PaceExportRow();
    row.employeeUserId = card.Employee__c;
    row.employeeName = card.Employee__r != null ? card.Employee__r.Name : null;
    row.company = card.Employee__r != null ? card.Employee__r.Company__c : null;
    row.businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    row.externalId = card.Employee__r != null ? card.Employee__r.External_Id__c : null;
    row.timeCardId = card.Id;
    row.monthStart = card.Time_Card_Month_Start_Date__c;

    row.walkInRevenueActual = card.Walk_in_Revenue__c;
    row.walkInRevenueTarget = card.Walk_in_Revenue_Target__c;
    row.walkInRevenueAchPercent = card.Walk_in_Revenue_Ach__c;
    row.walkInRevenueProjectedAchPercent = metricProjectedPercent(detail.rollupWalkInRevenue);
    row.walkInVisitsActual = card.Walk_in_Visits__c;
    row.walkInVisitsTarget = card.Walk_in_Visits_Target__c;
    row.walkInVisitsAchPercent = card.Walk_in_Visits_Ach__c;
    row.walkInVisitsProjectedAchPercent = metricProjectedPercent(detail.rollupWalkInVisits);

    row.corpRevenueActual = sumDecimals(
      new List<Decimal>{
        card.Al_Mokhtabar_Corp_Revenue__c,
        card.Al_Borg_Corp_Revenue__c,
        card.Al_Borg_Scan_Corp_Revenue__c
      }
    );
    row.corpRevenueTarget = sumDecimals(
      new List<Decimal>{
        card.Al_Mokhtabar_Corp_Revenue_Target__c,
        card.Al_Borg_Corp_Revenue_Target__c,
        card.Al_Borg_Scan_Corp_Revenue_Target__c
      }
    );
    row.corpRevenueAchPercent = achPercent(row.corpRevenueActual, row.corpRevenueTarget);
    row.corpRevenueProjectedAchPercent = averageProjectedPercent(
      findBrand(detail.brands, 'mokhtabar'),
      findBrand(detail.brands, 'alborg'),
      findBrand(detail.brands, 'borgscan'),
      'corpRevenue'
    );
    row.corpVisitsActual = sumDecimals(
      new List<Decimal>{
        card.Al_Mokhtabar_Corp_Visits__c,
        card.Al_Borg_Corp_Visits__c,
        card.Al_Borg_Scan_Corp_Visits__c
      }
    );
    row.corpVisitsTarget = sumDecimals(
      new List<Decimal>{
        card.Al_Mokhtabar_Corp_Visits_Target__c,
        card.Al_Borg_Corp_Visits_Target__c,
        card.Al_Borg_Scan_Corp_Visits_Target__c
      }
    );
    row.corpVisitsAchPercent = achPercent(row.corpVisitsActual, row.corpVisitsTarget);
    row.corpVisitsProjectedAchPercent = averageProjectedPercent(
      findBrand(detail.brands, 'mokhtabar'),
      findBrand(detail.brands, 'alborg'),
      findBrand(detail.brands, 'borgscan'),
      'corpVisits'
    );

    mapBrandFields(row, findBrand(detail.brands, 'mokhtabar'), 'mokhtabar');
    mapBrandFields(row, findBrand(detail.brands, 'alborg'), 'alborg');
    mapBrandFields(row, findBrand(detail.brands, 'borgscan'), 'borgscan');

    row.walkInScore = card.Walk_In_Score__c;
    row.corporateScore = card.Corporate_Score__c;
    if (detail.commissions != null) {
      row.currentWalkInCommission = detail.commissions.currentWalkInScoreCommission;
      row.currentCorpCommission = detail.commissions.currentCorporateScoreCommission;
      row.currentFinalCommission = detail.commissions.currentFinalCommission;
      row.projectedWalkInCommission = detail.commissions.projectedWalkInScoreCommission;
      row.projectedCorpCommission = detail.commissions.projectedCorporateScoreCommission;
      row.projectedFinalCommission = detail.commissions.projectedFinalCommission;
      row.salary = detail.commissions.salaryThisMonth;
      row.commissionCap = detail.commissions.projectedCommissionCap;
    }
    row.callRatePercent = detail.activitySummary != null
      ? detail.activitySummary.callRatePercent
      : null;
    row.paceStatus = EmployeeTimeCardPaceService.worstStatus(
      new List<String>{
        detail.rollupWalkInRevenue != null
          ? detail.rollupWalkInRevenue.paceStatus
          : EmployeeTimeCardPaceService.STATUS_BEHIND,
        detail.rollupWalkInVisits != null
          ? detail.rollupWalkInVisits.paceStatus
          : EmployeeTimeCardPaceService.STATUS_BEHIND
      }
    );
    row.badgeCount = detail.badges != null
      ? EmployeeTimeCardPaceService.countEarnedBadges(detail.badges)
      : null;
    row.streakDays = detail.streakDays;
    row.timeOffDays = detail.activitySummary != null
      ? detail.activitySummary.timeOffDays
      : null;
    return row;
  }

  private static void mapBrandFields(
    PaceExportRow row,
    EmployeeTimeCardPaceService.PaceBrand brand,
    String prefix
  ) {
    if (brand == null) {
      return;
    }
    if (prefix == 'mokhtabar') {
      row.mokhtabarWiRevActual = brand.walkInRevenue != null ? brand.walkInRevenue.actual : null;
      row.mokhtabarWiRevTarget = brand.walkInRevenue != null ? brand.walkInRevenue.target : null;
      row.mokhtabarWiRevAchPercent = brand.walkInRevenue != null ? brand.walkInRevenue.currentAchPercent : null;
      row.mokhtabarWiVisActual = brand.walkInVisits != null ? brand.walkInVisits.actual : null;
      row.mokhtabarWiVisTarget = brand.walkInVisits != null ? brand.walkInVisits.target : null;
      row.mokhtabarWiVisAchPercent = brand.walkInVisits != null ? brand.walkInVisits.currentAchPercent : null;
      row.mokhtabarCorpRevActual = brand.corpRevenue != null ? brand.corpRevenue.actual : null;
      row.mokhtabarCorpRevTarget = brand.corpRevenue != null ? brand.corpRevenue.target : null;
      row.mokhtabarCorpRevAchPercent = brand.corpRevenue != null ? brand.corpRevenue.currentAchPercent : null;
      row.mokhtabarCorpVisActual = brand.corpVisits != null ? brand.corpVisits.actual : null;
      row.mokhtabarCorpVisTarget = brand.corpVisits != null ? brand.corpVisits.target : null;
      row.mokhtabarCorpVisAchPercent = brand.corpVisits != null ? brand.corpVisits.currentAchPercent : null;
    } else if (prefix == 'alborg') {
      row.alborgWiRevActual = brand.walkInRevenue != null ? brand.walkInRevenue.actual : null;
      row.alborgWiRevTarget = brand.walkInRevenue != null ? brand.walkInRevenue.target : null;
      row.alborgWiRevAchPercent = brand.walkInRevenue != null ? brand.walkInRevenue.currentAchPercent : null;
      row.alborgWiVisActual = brand.walkInVisits != null ? brand.walkInVisits.actual : null;
      row.alborgWiVisTarget = brand.walkInVisits != null ? brand.walkInVisits.target : null;
      row.alborgWiVisAchPercent = brand.walkInVisits != null ? brand.walkInVisits.currentAchPercent : null;
      row.alborgCorpRevActual = brand.corpRevenue != null ? brand.corpRevenue.actual : null;
      row.alborgCorpRevTarget = brand.corpRevenue != null ? brand.corpRevenue.target : null;
      row.alborgCorpRevAchPercent = brand.corpRevenue != null ? brand.corpRevenue.currentAchPercent : null;
      row.alborgCorpVisActual = brand.corpVisits != null ? brand.corpVisits.actual : null;
      row.alborgCorpVisTarget = brand.corpVisits != null ? brand.corpVisits.target : null;
      row.alborgCorpVisAchPercent = brand.corpVisits != null ? brand.corpVisits.currentAchPercent : null;
    } else if (prefix == 'borgscan') {
      row.borgscanWiRevActual = brand.walkInRevenue != null ? brand.walkInRevenue.actual : null;
      row.borgscanWiRevTarget = brand.walkInRevenue != null ? brand.walkInRevenue.target : null;
      row.borgscanWiRevAchPercent = brand.walkInRevenue != null ? brand.walkInRevenue.currentAchPercent : null;
      row.borgscanWiVisActual = brand.walkInVisits != null ? brand.walkInVisits.actual : null;
      row.borgscanWiVisTarget = brand.walkInVisits != null ? brand.walkInVisits.target : null;
      row.borgscanWiVisAchPercent = brand.walkInVisits != null ? brand.walkInVisits.currentAchPercent : null;
      row.borgscanCorpRevActual = brand.corpRevenue != null ? brand.corpRevenue.actual : null;
      row.borgscanCorpRevTarget = brand.corpRevenue != null ? brand.corpRevenue.target : null;
      row.borgscanCorpRevAchPercent = brand.corpRevenue != null ? brand.corpRevenue.currentAchPercent : null;
      row.borgscanCorpVisActual = brand.corpVisits != null ? brand.corpVisits.actual : null;
      row.borgscanCorpVisTarget = brand.corpVisits != null ? brand.corpVisits.target : null;
      row.borgscanCorpVisAchPercent = brand.corpVisits != null ? brand.corpVisits.currentAchPercent : null;
    }
  }

  private static EmployeeTimeCardPaceService.PaceBrand findBrand(
    List<EmployeeTimeCardPaceService.PaceBrand> brands,
    String brandKey
  ) {
    if (brands == null) {
      return null;
    }
    for (EmployeeTimeCardPaceService.PaceBrand brand : brands) {
      if (brand.brandKey == brandKey) {
        return brand;
      }
    }
    return null;
  }

  private static Decimal metricProjectedPercent(EmployeeTimeCardPaceService.PaceMetric metric) {
    return metric != null ? metric.projectedAchPercent : null;
  }

  private static Decimal averageProjectedPercent(
    EmployeeTimeCardPaceService.PaceBrand b1,
    EmployeeTimeCardPaceService.PaceBrand b2,
    EmployeeTimeCardPaceService.PaceBrand b3,
    String metricType
  ) {
    Decimal total = 0;
    Integer count = 0;
    for (EmployeeTimeCardPaceService.PaceBrand brand : new List<EmployeeTimeCardPaceService.PaceBrand>{ b1, b2, b3 }) {
      if (brand == null || brand.applicable == false) {
        continue;
      }
      EmployeeTimeCardPaceService.PaceMetric metric = metricType == 'corpRevenue'
        ? brand.corpRevenue
        : brand.corpVisits;
      if (metric != null && metric.projectedAchPercent != null) {
        total += metric.projectedAchPercent;
        count++;
      }
    }
    return count > 0 ? total / count : null;
  }

  private static void addTopPerformers(
    List<PaceTopPerformer> performers,
    String companyKey,
    List<PaceExportRow> companyRows,
    Integer safeLimit,
    String metricLabel,
    String metricType
  ) {
    Integer rank = 1;
    for (Integer i = 0; i < companyRows.size() && i < safeLimit; i++) {
      PaceExportRow row = companyRows[i];
      PaceTopPerformer performer = new PaceTopPerformer();
      performer.company = companyKey;
      performer.rank = rank++;
      performer.employeeName = row.employeeName;
      performer.metricLabel = metricLabel;
      if (metricType == 'projectedCommission') {
        performer.metricValue = formatCurrency(row.projectedFinalCommission);
      } else if (metricType == 'projectedRev') {
        performer.metricValue = formatPercent(row.walkInRevenueProjectedAchPercent);
      } else {
        performer.metricValue = formatPercent(row.callRatePercent);
      }
      performers.add(performer);
    }
  }

  private static List<String> getCsvHeaders() {
    return new List<String>{
      'EmployeeId',
      'EmployeeName',
      'Company',
      'BusinessSegment',
      'ExternalId',
      'TimeCardId',
      'MonthStart',
      'WalkInRevenueActual',
      'WalkInRevenueTarget',
      'WalkInRevenueAchPercent',
      'WalkInRevenueProjectedAchPercent',
      'WalkInVisitsActual',
      'WalkInVisitsTarget',
      'WalkInVisitsAchPercent',
      'WalkInVisitsProjectedAchPercent',
      'CorpRevenueActual',
      'CorpRevenueTarget',
      'CorpRevenueAchPercent',
      'CorpRevenueProjectedAchPercent',
      'CorpVisitsActual',
      'CorpVisitsTarget',
      'CorpVisitsAchPercent',
      'CorpVisitsProjectedAchPercent',
      'MokhtabarWIRevActual',
      'MokhtabarWIRevTarget',
      'MokhtabarWIRevAchPercent',
      'MokhtabarWIVisActual',
      'MokhtabarWIVisTarget',
      'MokhtabarWIVisAchPercent',
      'MokhtabarCorpRevActual',
      'MokhtabarCorpRevTarget',
      'MokhtabarCorpRevAchPercent',
      'MokhtabarCorpVisActual',
      'MokhtabarCorpVisTarget',
      'MokhtabarCorpVisAchPercent',
      'AlBorgWIRevActual',
      'AlBorgWIRevTarget',
      'AlBorgWIRevAchPercent',
      'AlBorgWIVisActual',
      'AlBorgWIVisTarget',
      'AlBorgWIVisAchPercent',
      'AlBorgCorpRevActual',
      'AlBorgCorpRevTarget',
      'AlBorgCorpRevAchPercent',
      'AlBorgCorpVisActual',
      'AlBorgCorpVisTarget',
      'AlBorgCorpVisAchPercent',
      'BorgScanWIRevActual',
      'BorgScanWIRevTarget',
      'BorgScanWIRevAchPercent',
      'BorgScanWIVisActual',
      'BorgScanWIVisTarget',
      'BorgScanWIVisAchPercent',
      'BorgScanCorpRevActual',
      'BorgScanCorpRevTarget',
      'BorgScanCorpRevAchPercent',
      'BorgScanCorpVisActual',
      'BorgScanCorpVisTarget',
      'BorgScanCorpVisAchPercent',
      'WalkInScore',
      'CorporateScore',
      'CurrentWalkInCommission',
      'CurrentCorpCommission',
      'CurrentFinalCommission',
      'ProjectedWalkInCommission',
      'ProjectedCorpCommission',
      'ProjectedFinalCommission',
      'Salary',
      'CommissionCap',
      'CallRatePercent',
      'PaceStatus',
      'BadgeCount',
      'StreakDays',
      'TimeOffDays'
    };
  }

  private static List<String> getCsvValues(PaceExportRow row) {
    return new List<String>{
      csvCell(row.employeeUserId),
      csvCell(row.employeeName),
      csvCell(row.company),
      csvCell(row.businessSegment),
      csvCell(row.externalId),
      csvCell(row.timeCardId),
      csvCell(row.monthStart),
      csvCell(row.walkInRevenueActual),
      csvCell(row.walkInRevenueTarget),
      csvCell(row.walkInRevenueAchPercent),
      csvCell(row.walkInRevenueProjectedAchPercent),
      csvCell(row.walkInVisitsActual),
      csvCell(row.walkInVisitsTarget),
      csvCell(row.walkInVisitsAchPercent),
      csvCell(row.walkInVisitsProjectedAchPercent),
      csvCell(row.corpRevenueActual),
      csvCell(row.corpRevenueTarget),
      csvCell(row.corpRevenueAchPercent),
      csvCell(row.corpRevenueProjectedAchPercent),
      csvCell(row.corpVisitsActual),
      csvCell(row.corpVisitsTarget),
      csvCell(row.corpVisitsAchPercent),
      csvCell(row.corpVisitsProjectedAchPercent),
      csvCell(row.mokhtabarWiRevActual),
      csvCell(row.mokhtabarWiRevTarget),
      csvCell(row.mokhtabarWiRevAchPercent),
      csvCell(row.mokhtabarWiVisActual),
      csvCell(row.mokhtabarWiVisTarget),
      csvCell(row.mokhtabarWiVisAchPercent),
      csvCell(row.mokhtabarCorpRevActual),
      csvCell(row.mokhtabarCorpRevTarget),
      csvCell(row.mokhtabarCorpRevAchPercent),
      csvCell(row.mokhtabarCorpVisActual),
      csvCell(row.mokhtabarCorpVisTarget),
      csvCell(row.mokhtabarCorpVisAchPercent),
      csvCell(row.alborgWiRevActual),
      csvCell(row.alborgWiRevTarget),
      csvCell(row.alborgWiRevAchPercent),
      csvCell(row.alborgWiVisActual),
      csvCell(row.alborgWiVisTarget),
      csvCell(row.alborgWiVisAchPercent),
      csvCell(row.alborgCorpRevActual),
      csvCell(row.alborgCorpRevTarget),
      csvCell(row.alborgCorpRevAchPercent),
      csvCell(row.alborgCorpVisActual),
      csvCell(row.alborgCorpVisTarget),
      csvCell(row.alborgCorpVisAchPercent),
      csvCell(row.borgscanWiRevActual),
      csvCell(row.borgscanWiRevTarget),
      csvCell(row.borgscanWiRevAchPercent),
      csvCell(row.borgscanWiVisActual),
      csvCell(row.borgscanWiVisTarget),
      csvCell(row.borgscanWiVisAchPercent),
      csvCell(row.borgscanCorpRevActual),
      csvCell(row.borgscanCorpRevTarget),
      csvCell(row.borgscanCorpRevAchPercent),
      csvCell(row.borgscanCorpVisActual),
      csvCell(row.borgscanCorpVisTarget),
      csvCell(row.borgscanCorpVisAchPercent),
      csvCell(row.walkInScore),
      csvCell(row.corporateScore),
      csvCell(row.currentWalkInCommission),
      csvCell(row.currentCorpCommission),
      csvCell(row.currentFinalCommission),
      csvCell(row.projectedWalkInCommission),
      csvCell(row.projectedCorpCommission),
      csvCell(row.projectedFinalCommission),
      csvCell(row.salary),
      csvCell(row.commissionCap),
      csvCell(row.callRatePercent),
      csvCell(row.paceStatus),
      csvCell(row.badgeCount),
      csvCell(row.streakDays),
      csvCell(row.timeOffDays)
    };
  }

  private static String csvCell(Object value) {
    if (value == null) {
      return '';
    }
    String text = String.valueOf(value);
    if (text.contains(',') || text.contains('"') || text.contains('\n')) {
      return '"' + text.replace('"', '""') + '"';
    }
    return text;
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }

  private static Decimal sumDecimals(List<Decimal> values) {
    Decimal total = 0;
    Boolean hasValue = false;
    for (Decimal value : values) {
      if (value != null) {
        total += value;
        hasValue = true;
      }
    }
    return hasValue ? total : null;
  }

  private static Decimal achPercent(Decimal actual, Decimal target) {
    if (target == null || target == 0) {
      return null;
    }
    return actual != null ? (actual / target) * 100 : null;
  }

  private static String formatMonthLabel(Integer year, Integer month) {
    return Datetime.newInstance(year, month, 1, 0, 0, 0).format('MMMM yyyy');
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

  private class CompanySummaryComparator implements Comparator<PaceCompanySummary> {
    public Integer compare(PaceCompanySummary a, PaceCompanySummary b) {
      String companyA = a.company != null ? a.company : '';
      String companyB = b.company != null ? b.company : '';
      return companyA.toLowerCase().compareTo(companyB.toLowerCase());
    }
  }

  private class ProjectedCommissionComparator implements Comparator<PaceExportRow> {
    public Integer compare(PaceExportRow a, PaceExportRow b) {
      Decimal commA = a.projectedFinalCommission != null ? a.projectedFinalCommission : 0;
      Decimal commB = b.projectedFinalCommission != null ? b.projectedFinalCommission : 0;
      if (commA == commB) {
        return 0;
      }
      return commA > commB ? -1 : 1;
    }
  }

  private class ProjectedRevComparator implements Comparator<PaceExportRow> {
    public Integer compare(PaceExportRow a, PaceExportRow b) {
      Decimal revA = a.walkInRevenueProjectedAchPercent != null ? a.walkInRevenueProjectedAchPercent : 0;
      Decimal revB = b.walkInRevenueProjectedAchPercent != null ? b.walkInRevenueProjectedAchPercent : 0;
      if (revA == revB) {
        return 0;
      }
      return revA > revB ? -1 : 1;
    }
  }

  private class CallRateComparator implements Comparator<PaceExportRow> {
    public Integer compare(PaceExportRow a, PaceExportRow b) {
      Decimal rateA = a.callRatePercent != null ? a.callRatePercent : 0;
      Decimal rateB = b.callRatePercent != null ? b.callRatePercent : 0;
      if (rateA == rateB) {
        return 0;
      }
      return rateA > rateB ? -1 : 1;
    }
  }
}