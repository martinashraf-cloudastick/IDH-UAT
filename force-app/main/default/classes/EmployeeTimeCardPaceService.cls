/**
 * Pace calculations, projections, next-best actions, and gamification for Employee Time Cards.
 */
public with sharing class EmployeeTimeCardPaceService {

  public static final String STATUS_AHEAD = 'ahead';
  public static final String STATUS_ON_TRACK = 'on_track';
  public static final String STATUS_BEHIND = 'behind';
  public static final String STATUS_CRITICAL = 'critical';
  public static final String STATUS_NOT_APPLICABLE = 'not_applicable';

  private static final Decimal REVENUE_ON_TRACK_THRESHOLD = 90;
  private static final Decimal CRITICAL_THRESHOLD = 50;

  public class PaceMetric {
    @AuraEnabled public String metricKey { get; set; }
    @AuraEnabled public String label { get; set; }
    @AuraEnabled public String channelType { get; set; }
    @AuraEnabled public Decimal actual { get; set; }
    @AuraEnabled public Decimal target { get; set; }
    @AuraEnabled public Decimal currentAchPercent { get; set; }
    @AuraEnabled public Decimal projectedActual { get; set; }
    @AuraEnabled public Decimal projectedAchPercent { get; set; }
    @AuraEnabled public String paceStatus { get; set; }
    @AuraEnabled public String valueType { get; set; }
  }

  public class PaceBrand {
    @AuraEnabled public String brandKey { get; set; }
    @AuraEnabled public String brandLabel { get; set; }
    @AuraEnabled public Boolean applicable { get; set; }
    @AuraEnabled public PaceMetric walkInRevenue { get; set; }
    @AuraEnabled public PaceMetric walkInVisits { get; set; }
    @AuraEnabled public PaceMetric corpRevenue { get; set; }
    @AuraEnabled public PaceMetric corpVisits { get; set; }
  }

  public class PaceCommissionSummary {
    @AuraEnabled public Decimal currentWalkInScoreCommission { get; set; }
    @AuraEnabled public Decimal currentCorporateScoreCommission { get; set; }
    @AuraEnabled public Decimal currentUncappedFinalCommission { get; set; }
    @AuraEnabled public Decimal currentFinalCommission { get; set; }
    @AuraEnabled public Decimal currentTotalWalkInChannel { get; set; }
    @AuraEnabled public Decimal currentTotalCorporateChannel { get; set; }
    @AuraEnabled public Decimal projectedWalkInScoreCommission { get; set; }
    @AuraEnabled public Decimal projectedCorporateScoreCommission { get; set; }
    @AuraEnabled public Decimal projectedUncappedFinalCommission { get; set; }
    @AuraEnabled public Decimal projectedFinalCommission { get; set; }
    @AuraEnabled public Decimal projectedTotalWalkInChannel { get; set; }
    @AuraEnabled public Decimal projectedTotalCorporateChannel { get; set; }
    @AuraEnabled public Decimal currentWalkInScore { get; set; }
    @AuraEnabled public Decimal currentCorporateScore { get; set; }
    @AuraEnabled public Decimal projectedWalkInScore { get; set; }
    @AuraEnabled public Decimal projectedCorporateScore { get; set; }
    @AuraEnabled public Decimal projectedCommissionCap { get; set; }
    @AuraEnabled public Decimal salaryThisMonth { get; set; }
    @AuraEnabled public List<String> projectedCommissionExplanationLines { get; set; }
  }

  public class PaceAction {
    @AuraEnabled public String title { get; set; }
    @AuraEnabled public String body { get; set; }
    @AuraEnabled public Integer priority { get; set; }
    @AuraEnabled public String iconName { get; set; }
  }

  public class PaceBadge {
    @AuraEnabled public String badgeKey { get; set; }
    @AuraEnabled public String label { get; set; }
    @AuraEnabled public String description { get; set; }
    @AuraEnabled public String earnedReason { get; set; }
    @AuraEnabled public String howToEarn { get; set; }
    @AuraEnabled public String criteria { get; set; }
    @AuraEnabled public Boolean earned { get; set; }
    @AuraEnabled public String iconName { get; set; }
  }

  public class PaceWorkingDays {
    @AuraEnabled public Integer elapsedWorkingDays { get; set; }
    @AuraEnabled public Integer totalWorkingDays { get; set; }
    @AuraEnabled public Decimal paceRatio { get; set; }
    @AuraEnabled public Integer dayOfMonth { get; set; }
    @AuraEnabled public Integer cumulativeVisits { get; set; }
    @AuraEnabled public Decimal visitsRunRateTarget { get; set; }
    @AuraEnabled public Decimal visitsRunRatePercent { get; set; }
  }

  /** Month-to-date visit and time-off totals from Employee Time Card Day Entry records. */
  public class PaceActivitySummary {
    @AuraEnabled public Integer visitStreakDays { get; set; }
    @AuraEnabled public Integer totalVisits { get; set; }
    @AuraEnabled public Integer amVisits { get; set; }
    @AuraEnabled public Integer pmVisits { get; set; }
    @AuraEnabled public Integer coachingVisits { get; set; }
    @AuraEnabled public Decimal timeOffDays { get; set; }
    @AuraEnabled public Decimal totDays { get; set; }
    @AuraEnabled public Decimal totDaysExcludingWeekends { get; set; }
    @AuraEnabled public Integer callRateActual { get; set; }
    @AuraEnabled public Decimal callRateTarget { get; set; }
    @AuraEnabled public Decimal callRatePercent { get; set; }
    @AuraEnabled public String callRateStatus { get; set; }
  }

  public class PaceDetailResult {
    @AuraEnabled public Id timeCardId { get; set; }
    @AuraEnabled public Id employeeUserId { get; set; }
    @AuraEnabled public String employeeName { get; set; }
    @AuraEnabled public String employeeCompany { get; set; }
    @AuraEnabled public String employeeReportDetails { get; set; }
    @AuraEnabled public Integer year { get; set; }
    @AuraEnabled public Integer month { get; set; }
    @AuraEnabled public Boolean targetCalculationPending { get; set; }
    @AuraEnabled public String targetCalculationError { get; set; }
    @AuraEnabled public Boolean revenueDataNotSynced { get; set; }
    @AuraEnabled public DateTime targetsLastUpdated { get; set; }
    @AuraEnabled public PaceWorkingDays workingDays { get; set; }
    @AuraEnabled public PaceMetric rollupWalkInRevenue { get; set; }
    @AuraEnabled public PaceMetric rollupTotalRevenue { get; set; }
    @AuraEnabled public PaceMetric rollupWalkInVisits { get; set; }
    @AuraEnabled public List<PaceBrand> brands { get; set; }
    @AuraEnabled public PaceCommissionSummary commissions { get; set; }
    @AuraEnabled public List<PaceAction> nextBestActions { get; set; }
    @AuraEnabled public List<PaceBadge> badges { get; set; }
    @AuraEnabled public Integer streakDays { get; set; }
    @AuraEnabled public PaceActivitySummary activitySummary { get; set; }
  }

  public class PaceTeamRow {
    @AuraEnabled public Id timeCardId { get; set; }
    @AuraEnabled public Id employeeUserId { get; set; }
    @AuraEnabled public String employeeName { get; set; }
    @AuraEnabled public String employeeCompany { get; set; }
    @AuraEnabled public String businessSegment { get; set; }
    @AuraEnabled public String overallPaceStatus { get; set; }
    @AuraEnabled public Decimal projectedWalkInRevenueAchPercent { get; set; }
    @AuraEnabled public Decimal projectedWalkInVisitsAchPercent { get; set; }
    @AuraEnabled public Decimal scopedRevenueAchPercent { get; set; }
    @AuraEnabled public Decimal scopedVisitsAchPercent { get; set; }
    @AuraEnabled public Decimal expectedCommissionPercent { get; set; }
    @AuraEnabled public Decimal projectedFinalCommission { get; set; }
    @AuraEnabled public Integer badgeCountEarned { get; set; }
    @AuraEnabled public Integer streakDays { get; set; }
    @AuraEnabled public Decimal callRatePercent { get; set; }
    @AuraEnabled public Decimal timeOffDays { get; set; }
  }

  public class PaceTeamGridResult {
    @AuraEnabled public List<PaceTeamRow> rows { get; set; }
    @AuraEnabled public Integer totalCount { get; set; }
    @AuraEnabled public Integer page { get; set; }
    @AuraEnabled public Integer pageSize { get; set; }
    @AuraEnabled public Boolean hasMore { get; set; }
  }

  public static PaceDetailResult buildPaceDetail(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate
  ) {
    return buildPaceDetailCore(card, dayEntries, asOfDate, null, true);
  }

  /** Lighter pace detail for bulk export — skips badges, actions, and report-details text. */
  public static PaceDetailResult buildPaceDetailForExport(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    return buildPaceDetailCore(card, dayEntries, asOfDate, cache, false);
  }

  private static PaceDetailResult buildPaceDetailCore(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate,
    CommissionSchemeLookupService.SettingsCache cache,
    Boolean includeGamification
  ) {
    PaceDetailResult result = new PaceDetailResult();
    if (card == null) {
      return result;
    }

    Date effectiveAsOf = asOfDate == null ? Date.today() : asOfDate;
    PaceWorkingDays wd = computeWorkingDays(card, dayEntries, effectiveAsOf);
    CommissionSchemeLookupService.SettingsCache settingsCache = cache != null
      ? cache
      : CommissionSchemeLookupService.loadActiveSettings();

    result.timeCardId = card.Id;
    result.employeeUserId = card.Employee__c;
    result.employeeName = card.Employee__r != null ? card.Employee__r.Name : null;
    String userCompany = card.Employee__r != null ? card.Employee__r.Company__c : null;
    String businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    result.employeeCompany = userCompany;
    if (includeGamification) {
      result.employeeReportDetails = getQueriedReportDetails(card);
    }
    result.year = card.Time_Card_Month_Start_Date__c != null
      ? card.Time_Card_Month_Start_Date__c.year()
      : effectiveAsOf.year();
    result.month = card.Time_Card_Month_Start_Date__c != null
      ? card.Time_Card_Month_Start_Date__c.month()
      : effectiveAsOf.month();
    result.targetCalculationPending = card.Target_Calculation_Pending__c == true;
    result.targetCalculationError = card.Target_Calculation_Error__c;
    result.targetsLastUpdated = card.Targets_Last_Updated__c;
    result.workingDays = wd;

    result.rollupWalkInRevenue = buildMetric(
      'rollup_walkin_rev',
      'Walk-in Revenue',
      'walkin',
      card.Walk_in_Revenue__c,
      card.Walk_in_Revenue_Target__c,
      card.Walk_in_Revenue_Ach__c,
      wd.paceRatio
    );
    result.rollupWalkInVisits = buildMetric(
      'rollup_walkin_vis',
      'Walk-in Visits',
      'walkin',
      card.Walk_in_Visits__c,
      card.Walk_in_Visits_Target__c,
      card.Walk_in_Visits_Ach__c,
      wd.paceRatio
    );

    result.brands = new List<PaceBrand>{
      buildBrand(
        'mokhtabar',
        'Al Mokhtabar',
        'Al Mokhtabar',
        card,
        userCompany,
        businessSegment,
        card.Al_Mokhtabar_Walk_in_Revenue__c,
        card.Al_Mokhtabar_Walk_in_Revenue_Target__c,
        card.Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        card.Al_Mokhtabar_Walk_in_Visits__c,
        card.Al_Mokhtabar_Walk_in_Visits_Target__c,
        card.Al_Mokhtabar_Walk_in_Visits_Ach__c,
        card.Al_Mokhtabar_Corp_Revenue__c,
        card.Al_Mokhtabar_Corp_Revenue_Target__c,
        card.Al_Mokhtabar_Corp_Revenue_Ach__c,
        card.Al_Mokhtabar_Corp_Visits__c,
        card.Al_Mokhtabar_Corp_Visits_Target__c,
        card.Al_Mokhtabar_Corp_Visits_Ach__c,
        wd.paceRatio
      ),
      buildBrand(
        'alborg',
        'Al Borg',
        'Al Borg',
        card,
        userCompany,
        businessSegment,
        card.Al_Borg_Walk_in_Revenue__c,
        card.Al_Borg_Walk_in_Revenue_Target__c,
        card.Al_Borg_Walk_in_Revenue_Ach__c,
        card.Al_Borg_Walk_in_Visits__c,
        card.Al_Borg_Walk_in_Visits_Target__c,
        card.Al_Borg_Walk_in_Visits_Ach__c,
        card.Al_Borg_Corp_Revenue__c,
        card.Al_Borg_Corp_Revenue_Target__c,
        card.Al_Borg_Corp_Revenue_Ach__c,
        card.Al_Borg_Corp_Visits__c,
        card.Al_Borg_Corp_Visits_Target__c,
        card.Al_Borg_Corp_Visits_Ach__c,
        wd.paceRatio
      ),
      buildBrand(
        'borgscan',
        'Borgscan',
        'Borgscan',
        card,
        userCompany,
        businessSegment,
        card.Al_Borg_Scan_Walk_in_Revenue__c,
        card.Al_Borg_Scan_Walk_in_Revenue_Target__c,
        card.Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        card.Al_Borg_Scan_Walk_in_Visits__c,
        card.Al_Borg_Scan_Walk_in_Visits_Target__c,
        card.Al_Borg_Scan_Walk_in_Visits_Ach__c,
        card.Al_Borg_Scan_Corp_Revenue__c,
        card.Al_Borg_Scan_Corp_Revenue_Target__c,
        card.Al_Borg_Scan_Corp_Revenue_Ach__c,
        card.Al_Borg_Scan_Corp_Visits__c,
        card.Al_Borg_Scan_Corp_Visits_Target__c,
        card.Al_Borg_Scan_Corp_Visits_Ach__c,
        wd.paceRatio
      )
    };

    if (includeGamification) {
      result.rollupTotalRevenue = buildRollupTotalRevenue(result.brands, wd.paceRatio);
      result.revenueDataNotSynced = isRevenueDataNotSynced(card, result);
    }

    result.commissions = buildCommissionSummary(card, wd.paceRatio, settingsCache);
    Date monthStart = card.Time_Card_Month_Start_Date__c;
    result.activitySummary = buildActivitySummary(dayEntries, effectiveAsOf, monthStart);
    applyCallRateFromWorkingDays(result.activitySummary, wd);
    result.streakDays = result.activitySummary != null
      ? result.activitySummary.visitStreakDays
      : 0;
    if (includeGamification) {
      result.badges = buildBadgesWithDayEntries(card, result, wd, dayEntries);
      result.nextBestActions = buildNextBestActions(card, result, wd);
    }
    return result;
  }

  public static PaceTeamRow buildTeamRow(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate
  ) {
    PaceDetailResult detail = buildPaceDetail(card, dayEntries, asOfDate);
    PaceTeamRow row = new PaceTeamRow();
    row.timeCardId = detail.timeCardId;
    row.employeeUserId = detail.employeeUserId;
    row.employeeName = detail.employeeName;
    row.employeeCompany = detail.employeeCompany;
    row.businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    row.projectedWalkInRevenueAchPercent = detail.rollupWalkInRevenue != null
      ? detail.rollupWalkInRevenue.projectedAchPercent
      : 0;
    row.projectedWalkInVisitsAchPercent = detail.rollupWalkInVisits != null
      ? detail.rollupWalkInVisits.projectedAchPercent
      : 0;
    Boolean corporate = isCorporateBusinessSegment(row.businessSegment);
    Decimal[] scoped = sumScopedProjectedAch(detail.brands, corporate);
    row.scopedRevenueAchPercent = scoped[0];
    row.scopedVisitsAchPercent = scoped[1];
    row.projectedFinalCommission = detail.commissions != null
      ? detail.commissions.projectedFinalCommission
      : 0;
    Decimal salary = detail.commissions != null ? nvl(detail.commissions.salaryThisMonth) : 0;
    row.expectedCommissionPercent = salary > 0
      ? (nvl(row.projectedFinalCommission) / salary) * 100
      : 0;
    row.streakDays = detail.streakDays;
    row.callRatePercent = detail.activitySummary != null
      ? detail.activitySummary.callRatePercent
      : 0;
    row.timeOffDays = detail.activitySummary != null
      ? detail.activitySummary.timeOffDays
      : 0;
    row.badgeCountEarned = countEarnedBadges(detail.badges);
    row.overallPaceStatus = worstStatus(
      new List<String>{
        paceStatusFromProjected(row.scopedRevenueAchPercent),
        paceStatusFromProjected(row.scopedVisitsAchPercent)
      }
    );
    return row;
  }

  @TestVisible
  private static Boolean isCorporateBusinessSegment(String businessSegment) {
    if (String.isBlank(businessSegment)) {
      return false;
    }
    return businessSegment == 'B2B' || businessSegment.startsWith('AM');
  }

  /**
   * Sum applicable brand projected actual/target for walk-in or corporate channel.
   * Returns [revenueAchPercent, visitsAchPercent].
   */
  @TestVisible
  private static Decimal[] sumScopedProjectedAch(List<PaceBrand> brands, Boolean corporate) {
    Decimal projRev = 0;
    Decimal tgtRev = 0;
    Decimal projVis = 0;
    Decimal tgtVis = 0;
    if (brands != null) {
      for (PaceBrand brand : brands) {
        if (brand == null || brand.applicable != true) {
          continue;
        }
        PaceMetric rev = corporate == true ? brand.corpRevenue : brand.walkInRevenue;
        PaceMetric vis = corporate == true ? brand.corpVisits : brand.walkInVisits;
        if (rev != null) {
          projRev += nvl(rev.projectedActual);
          tgtRev += nvl(rev.target);
        }
        if (vis != null) {
          projVis += nvl(vis.projectedActual);
          tgtVis += nvl(vis.target);
        }
      }
    }
    return new List<Decimal>{
      achievementPercent(projRev, tgtRev),
      achievementPercent(projVis, tgtVis)
    };
  }

  public static PaceWorkingDays computeWorkingDays(
    Employee_Time_Card__c card,
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate
  ) {
    PaceWorkingDays wd = new PaceWorkingDays();
    wd.elapsedWorkingDays = 0;
    wd.totalWorkingDays = 0;
    wd.cumulativeVisits = 0;
    Decimal dailyTarget = nvl(card.Target_Daily_Visits__c);
    Decimal runRateTargetSum = 0;

    if (dayEntries != null && !dayEntries.isEmpty()) {
      for (Employee_Time_Card_Day_Entry__c entry : dayEntries) {
        Decimal calDays = nvl(entry.Calendar_Working_Days__c);
        wd.totalWorkingDays += calDays.intValue();
        if (entry.Date__c != null && entry.Date__c <= asOfDate) {
          wd.elapsedWorkingDays += calDays.intValue();
          wd.cumulativeVisits += nvl(entry.Total_Visits__c).intValue();
          runRateTargetSum += nvl(entry.Target_Daily_Visits__c);
        }
      }
    } else if (card.Time_Card_Month_Start_Date__c != null && card.Time_Card_Month_End_Date__c != null) {
      String department = card.Employee__r != null ? card.Employee__r.Department : null;
      Date cursor = card.Time_Card_Month_Start_Date__c;
      while (cursor <= card.Time_Card_Month_End_Date__c) {
        if (!EmployeeTimeCardFlowHelper.isWeekendDay(cursor, department)) {
          wd.totalWorkingDays++;
          if (cursor <= asOfDate) {
            wd.elapsedWorkingDays++;
          }
        }
        cursor = cursor.addDays(1);
      }
    }

    if (wd.elapsedWorkingDays < 1) {
      wd.elapsedWorkingDays = 1;
    }
    if (wd.totalWorkingDays < wd.elapsedWorkingDays) {
      wd.totalWorkingDays = wd.elapsedWorkingDays;
    }

    wd.paceRatio = wd.totalWorkingDays > 0
      ? Decimal.valueOf(wd.elapsedWorkingDays) / Decimal.valueOf(wd.totalWorkingDays)
      : 1;
    if (asOfDate >= card.Time_Card_Month_End_Date__c && card.Time_Card_Month_End_Date__c != null) {
      wd.paceRatio = 1;
    }

    wd.dayOfMonth = asOfDate.day();
    wd.visitsRunRateTarget = runRateTargetSum > 0
      ? runRateTargetSum
      : dailyTarget * wd.elapsedWorkingDays;
    wd.visitsRunRatePercent = wd.visitsRunRateTarget > 0
      ? (nvl(wd.cumulativeVisits) / wd.visitsRunRateTarget) * 100
      : 0;
    return wd;
  }

  private static void applyCallRateFromWorkingDays(
    PaceActivitySummary summary,
    PaceWorkingDays wd
  ) {
    if (summary == null || wd == null) {
      return;
    }
    summary.callRateActual = wd.cumulativeVisits;
    summary.callRateTarget = wd.visitsRunRateTarget;
    summary.callRatePercent = wd.visitsRunRatePercent;
    summary.callRateStatus = paceStatusFromProjected(wd.visitsRunRatePercent);
  }

  public static PaceMetric buildMetric(
    String metricKey,
    String label,
    String channelType,
    Decimal actual,
    Decimal target,
    Decimal storedAch,
    Decimal paceRatio
  ) {
    return buildMetric(metricKey, label, channelType, actual, target, storedAch, paceRatio, true);
  }

  public static PaceMetric buildMetric(
    String metricKey,
    String label,
    String channelType,
    Decimal actual,
    Decimal target,
    Decimal storedAch,
    Decimal paceRatio,
    Boolean brandApplicable
  ) {
    PaceMetric m = new PaceMetric();
    m.metricKey = metricKey;
    m.label = label;
    m.channelType = channelType;
    m.actual = nvl(actual);
    m.target = nvl(target);
    m.currentAchPercent = storedAch != null ? nvl(storedAch) : achievementPercent(m.actual, m.target);
    Decimal safeRatio = paceRatio != null && paceRatio > 0 ? paceRatio : 1;
    m.projectedActual = safeRatio > 0 ? m.actual / safeRatio : m.actual;
    m.projectedAchPercent = achievementPercent(m.projectedActual, m.target);
    if (m.target > 0 && m.currentAchPercent > 0 && safeRatio > 0) {
      m.projectedAchPercent = m.currentAchPercent / safeRatio;
    }
    m.valueType = metricKey != null && metricKey.endsWith('_vis') ? 'count' : 'currency';
    if (brandApplicable == true) {
      m.paceStatus = paceStatusFromProjected(m.projectedAchPercent);
    } else {
      m.paceStatus = STATUS_NOT_APPLICABLE;
    }
    return m;
  }

  /** Walk-in + corporate revenue across score-eligible brands (hero total revenue). */
  public static PaceMetric buildRollupTotalRevenue(List<PaceBrand> brands, Decimal paceRatio) {
    Decimal actual = 0;
    Decimal target = 0;
    Boolean anyApplicable = false;
    if (brands != null) {
      for (PaceBrand b : brands) {
        if (b.applicable != true) {
          continue;
        }
        anyApplicable = true;
        if (b.walkInRevenue != null) {
          actual += nvl(b.walkInRevenue.actual);
          target += nvl(b.walkInRevenue.target);
        }
        if (b.corpRevenue != null) {
          actual += nvl(b.corpRevenue.actual);
          target += nvl(b.corpRevenue.target);
        }
      }
    }
    return buildMetric(
      'rollup_total_rev',
      'Total Revenue',
      'total',
      actual,
      target,
      null,
      paceRatio,
      anyApplicable
    );
  }

  /**
   * True when AUTR has not yet written revenue targets/actuals for this month
   * (no Targets_Last_Updated and no walk-in/corporate amounts on eligible brands).
   */
  public static Boolean isRevenueDataNotSynced(
    Employee_Time_Card__c card,
    PaceDetailResult detail
  ) {
    if (card == null || detail == null) {
      return false;
    }
    if (card.Target_Calculation_Pending__c == true) {
      return false;
    }
    if (String.isNotBlank(card.Target_Calculation_Error__c)) {
      return false;
    }
    if (card.Targets_Last_Updated__c != null) {
      return false;
    }
    if (hasRollupRevenueAmount(detail.rollupTotalRevenue)) {
      return false;
    }
    if (hasRollupRevenueAmount(detail.rollupWalkInRevenue)) {
      return false;
    }
    return true;
  }

  private static Boolean hasRollupRevenueAmount(PaceMetric metric) {
    return metric != null && (nvl(metric.actual) > 0 || nvl(metric.target) > 0);
  }

  private static PaceBrand buildBrand(
    String brandKey,
    String brandLabel,
    String brandCompany,
    Employee_Time_Card__c card,
    String userCompany,
    String businessSegment,
    Decimal wiRevAct,
    Decimal wiRevTgt,
    Decimal wiRevAch,
    Decimal wiVisAct,
    Decimal wiVisTgt,
    Decimal wiVisAch,
    Decimal corpRevAct,
    Decimal corpRevTgt,
    Decimal corpRevAch,
    Decimal corpVisAct,
    Decimal corpVisTgt,
    Decimal corpVisAch,
    Decimal paceRatio
  ) {
    Boolean applicable = ETCScoreCommissionService.isScoreEligibleForBrand(
      card,
      userCompany,
      businessSegment,
      brandCompany
    );
    PaceBrand b = new PaceBrand();
    b.brandKey = brandKey;
    b.brandLabel = brandLabel;
    b.applicable = applicable;
    b.walkInRevenue = buildMetric(
      brandKey + '_wi_rev',
      brandLabel + ' Walk-in Revenue',
      'walkin',
      wiRevAct,
      wiRevTgt,
      wiRevAch,
      paceRatio,
      applicable
    );
    b.walkInVisits = buildMetric(
      brandKey + '_wi_vis',
      brandLabel + ' Walk-in Visits',
      'walkin',
      wiVisAct,
      wiVisTgt,
      wiVisAch,
      paceRatio,
      applicable
    );
    b.corpRevenue = buildMetric(
      brandKey + '_corp_rev',
      brandLabel + ' Corporate Revenue',
      'corporate',
      corpRevAct,
      corpRevTgt,
      corpRevAch,
      paceRatio,
      applicable
    );
    b.corpVisits = buildMetric(
      brandKey + '_corp_vis',
      brandLabel + ' Corporate Visits',
      'corporate',
      corpVisAct,
      corpVisTgt,
      corpVisAch,
      paceRatio,
      applicable
    );
    return b;
  }

  public static PaceCommissionSummary buildCommissionSummary(
    Employee_Time_Card__c card,
    Decimal paceRatio,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    PaceCommissionSummary summary = new PaceCommissionSummary();
    summary.currentWalkInScore = nvl(card.Walk_In_Score__c);
    summary.currentCorporateScore = nvl(card.Corporate_Score__c);
    summary.currentWalkInScoreCommission = nvl(card.Walk_In_Score_Commission__c);
    summary.currentCorporateScoreCommission = nvl(card.Corporate_Score_Commission__c);
    summary.currentUncappedFinalCommission = nvl(card.Uncapped_Final_Commission__c);
    summary.currentFinalCommission = nvl(card.Final_Commission__c);
    summary.currentTotalWalkInChannel = nvl(card.Total_Walk_in_Commission__c);
    summary.currentTotalCorporateChannel = nvl(card.Total_Corporate_Commission__c);

    Employee_Time_Card__c projected = buildProjectedTimeCard(card, paceRatio);
    projected.Salary_This_Month__c = card.Salary_This_Month__c;
    projected.Total_Walk_in_Commission__c = projectChannelTotalAtPace(
      card,
      projected,
      cache,
      false,
      paceRatio
    );
    projected.Total_Corporate_Commission__c = projectChannelTotalAtPace(
      card,
      projected,
      cache,
      true,
      paceRatio
    );
    String userCompany = card.Employee__r != null ? card.Employee__r.Company__c : null;
    String businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    summary.projectedWalkInScore = ETCScoreCommissionService.calculateWalkInScore(
      projected,
      userCompany,
      businessSegment,
      cache
    );
    summary.projectedCorporateScore = ETCScoreCommissionService.calculateCorporateScore(
      projected,
      userCompany,
      businessSegment,
      cache
    );

    Decimal salary = nvl(card.Salary_This_Month__c);
    Decimal projectedWalkInComm = ETCScoreCommissionService.scoreToSalaryCommission(
      summary.projectedWalkInScore,
      salary,
      userCompany,
      businessSegment
    );
    Decimal projectedCorpComm = ETCScoreCommissionService.scoreToSalaryCommission(
      summary.projectedCorporateScore,
      salary,
      userCompany,
      businessSegment
    );
    summary.projectedWalkInScoreCommission = projectedWalkInComm;
    summary.projectedCorporateScoreCommission = projectedCorpComm;
    summary.projectedUncappedFinalCommission = ETCScoreCommissionService.computeUncappedFinalCommission(
      salary,
      summary.projectedWalkInScore,
      summary.projectedCorporateScore,
      nvl(projected.Total_Walk_in_Commission__c),
      nvl(projected.Total_Corporate_Commission__c),
      projectedWalkInComm,
      projectedCorpComm
    );
    Decimal pacedUncappedFinal = projectActual(card.Uncapped_Final_Commission__c, paceRatio);
    if (pacedUncappedFinal > summary.projectedUncappedFinalCommission) {
      summary.projectedUncappedFinalCommission = pacedUncappedFinal;
    }
    Decimal commissionCap = computeCommissionCap(card);
    summary.projectedCommissionCap = commissionCap;
    summary.projectedFinalCommission = ETCScoreCommissionService.applyCap(
      summary.projectedUncappedFinalCommission,
      commissionCap
    );

    summary.projectedTotalWalkInChannel = nvl(projected.Total_Walk_in_Commission__c);
    summary.projectedTotalCorporateChannel = nvl(projected.Total_Corporate_Commission__c);
    summary.salaryThisMonth = salary;
    summary.projectedCommissionExplanationLines = new List<String>();
    return summary;
  }

  private static String formatPercent(Decimal value) {
    return String.valueOf(nvl(value).setScale(0)) + '%';
  }

  private static Employee_Time_Card__c buildProjectedTimeCard(
    Employee_Time_Card__c card,
    Decimal paceRatio
  ) {
    Decimal ratio = paceRatio != null && paceRatio > 0 ? paceRatio : 1;
    Employee_Time_Card__c p = card.clone(false, true, false, false);
    p.Walk_in_Revenue_Ach__c = projectAch(card.Walk_in_Revenue_Ach__c, card.Walk_in_Revenue__c, card.Walk_in_Revenue_Target__c, ratio);
    p.Walk_in_Visits_Ach__c = projectAch(card.Walk_in_Visits_Ach__c, card.Walk_in_Visits__c, card.Walk_in_Visits_Target__c, ratio);
    p.Al_Mokhtabar_Walk_in_Revenue_Ach__c = projectAch(card.Al_Mokhtabar_Walk_in_Revenue_Ach__c, card.Al_Mokhtabar_Walk_in_Revenue__c, card.Al_Mokhtabar_Walk_in_Revenue_Target__c, ratio);
    p.Al_Mokhtabar_Walk_in_Visits_Ach__c = projectAch(card.Al_Mokhtabar_Walk_in_Visits_Ach__c, card.Al_Mokhtabar_Walk_in_Visits__c, card.Al_Mokhtabar_Walk_in_Visits_Target__c, ratio);
    p.Al_Borg_Walk_in_Revenue_Ach__c = projectAch(card.Al_Borg_Walk_in_Revenue_Ach__c, card.Al_Borg_Walk_in_Revenue__c, card.Al_Borg_Walk_in_Revenue_Target__c, ratio);
    p.Al_Borg_Walk_in_Visits_Ach__c = projectAch(card.Al_Borg_Walk_in_Visits_Ach__c, card.Al_Borg_Walk_in_Visits__c, card.Al_Borg_Walk_in_Visits_Target__c, ratio);
    p.Al_Borg_Scan_Walk_in_Revenue_Ach__c = projectAch(card.Al_Borg_Scan_Walk_in_Revenue_Ach__c, card.Al_Borg_Scan_Walk_in_Revenue__c, card.Al_Borg_Scan_Walk_in_Revenue_Target__c, ratio);
    p.Al_Borg_Scan_Walk_in_Visits_Ach__c = projectAch(card.Al_Borg_Scan_Walk_in_Visits_Ach__c, card.Al_Borg_Scan_Walk_in_Visits__c, card.Al_Borg_Scan_Walk_in_Visits_Target__c, ratio);
    p.Al_Mokhtabar_Corp_Revenue_Ach__c = projectAch(card.Al_Mokhtabar_Corp_Revenue_Ach__c, card.Al_Mokhtabar_Corp_Revenue__c, card.Al_Mokhtabar_Corp_Revenue_Target__c, ratio);
    p.Al_Mokhtabar_Corp_Visits_Ach__c = projectAch(card.Al_Mokhtabar_Corp_Visits_Ach__c, card.Al_Mokhtabar_Corp_Visits__c, card.Al_Mokhtabar_Corp_Visits_Target__c, ratio);
    p.Al_Borg_Corp_Revenue_Ach__c = projectAch(card.Al_Borg_Corp_Revenue_Ach__c, card.Al_Borg_Corp_Revenue__c, card.Al_Borg_Corp_Revenue_Target__c, ratio);
    p.Al_Borg_Corp_Visits_Ach__c = projectAch(card.Al_Borg_Corp_Visits_Ach__c, card.Al_Borg_Corp_Visits__c, card.Al_Borg_Corp_Visits_Target__c, ratio);
    p.Al_Borg_Scan_Corp_Revenue_Ach__c = projectAch(card.Al_Borg_Scan_Corp_Revenue_Ach__c, card.Al_Borg_Scan_Corp_Revenue__c, card.Al_Borg_Scan_Corp_Revenue_Target__c, ratio);
    p.Al_Borg_Scan_Corp_Visits_Ach__c = projectAch(card.Al_Borg_Scan_Corp_Visits_Ach__c, card.Al_Borg_Scan_Corp_Visits__c, card.Al_Borg_Scan_Corp_Visits_Target__c, ratio);

    p.Walk_in_Revenue__c = projectActual(card.Walk_in_Revenue__c, ratio);
    p.Al_Mokhtabar_Walk_in_Revenue__c = projectActual(card.Al_Mokhtabar_Walk_in_Revenue__c, ratio);
    p.Al_Borg_Walk_in_Revenue__c = projectActual(card.Al_Borg_Walk_in_Revenue__c, ratio);
    p.Al_Borg_Scan_Walk_in_Revenue__c = projectActual(card.Al_Borg_Scan_Walk_in_Revenue__c, ratio);
    p.Al_Mokhtabar_Corp_Revenue__c = projectActual(card.Al_Mokhtabar_Corp_Revenue__c, ratio);
    p.Al_Borg_Corp_Revenue__c = projectActual(card.Al_Borg_Corp_Revenue__c, ratio);
    p.Al_Borg_Scan_Corp_Revenue__c = projectActual(card.Al_Borg_Scan_Corp_Revenue__c, ratio);
    return p;
  }

  private static Decimal projectAch(Decimal storedAch, Decimal actual, Decimal target, Decimal ratio) {
    if (storedAch != null && ratio > 0) {
      return storedAch / ratio;
    }
    Decimal projectedActual = projectActual(actual, ratio);
    return achievementPercent(projectedActual, target);
  }

  private static Decimal projectActual(Decimal actual, Decimal ratio) {
    if (ratio == null || ratio <= 0) {
      return nvl(actual);
    }
    return nvl(actual) / ratio;
  }

  /**
   * Project scheme channel commission to month-end. Uses the higher of
   * achievement-based recalculation and pace-linear extrapolation of stored totals
   * so projections align with Final_Commission__c on the time card.
   */
  private static Decimal projectChannelTotalAtPace(
    Employee_Time_Card__c card,
    Employee_Time_Card__c projected,
    CommissionSchemeLookupService.SettingsCache cache,
    Boolean corporate,
    Decimal paceRatio
  ) {
    Decimal recalculated = projectChannelTotal(card, projected, cache, corporate);
    Decimal stored = corporate
      ? card.Total_Corporate_Commission__c
      : card.Total_Walk_in_Commission__c;
    return Math.max(recalculated, projectActual(stored, paceRatio));
  }

  private static Decimal projectChannelTotal(
    Employee_Time_Card__c card,
    Employee_Time_Card__c projected,
    CommissionSchemeLookupService.SettingsCache cache,
    Boolean corporate
  ) {
    String businessSegment = card.Employee__r != null ? card.Employee__r.BusinessSegment__c : null;
    String userCompany = card.Employee__r != null ? card.Employee__r.Company__c : null;
    String profileName = card.Employee__r != null ? card.Employee__r.Profile.Name : null;
    Commission_Settings__c settings = ETCScoreCommissionService.resolveCommissionSettings(
      businessSegment,
      cache
    );
    if (settings == null) {
      return 0;
    }

    Decimal mokhAmount;
    Decimal borgAmount;
    Decimal scanAmount;
    if (!corporate) {
      mokhAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Al Mokhtabar',
        projected.Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        projected.Al_Mokhtabar_Walk_in_Visits_Ach__c,
        projected.Al_Mokhtabar_Walk_in_Revenue__c,
        false
      ).amount;
      borgAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Al Borg',
        projected.Al_Borg_Walk_in_Revenue_Ach__c,
        projected.Al_Borg_Walk_in_Visits_Ach__c,
        projected.Al_Borg_Walk_in_Revenue__c,
        false
      ).amount;
      scanAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Borgscan',
        projected.Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        projected.Al_Borg_Scan_Walk_in_Visits_Ach__c,
        projected.Al_Borg_Scan_Walk_in_Revenue__c,
        false
      ).amount;
    } else {
      mokhAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Al Mokhtabar',
        projected.Al_Mokhtabar_Corp_Revenue_Ach__c,
        projected.Al_Mokhtabar_Corp_Visits_Ach__c,
        projected.Al_Mokhtabar_Corp_Revenue__c,
        true
      ).amount;
      borgAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Al Borg',
        projected.Al_Borg_Corp_Revenue_Ach__c,
        projected.Al_Borg_Corp_Visits_Ach__c,
        projected.Al_Borg_Corp_Revenue__c,
        true
      ).amount;
      scanAmount = EmployeeTimeCardCommissionService.computeChannelCommission(
        settings,
        cache,
        profileName,
        'Borgscan',
        projected.Al_Borg_Scan_Corp_Revenue_Ach__c,
        projected.Al_Borg_Scan_Corp_Visits_Ach__c,
        projected.Al_Borg_Scan_Corp_Revenue__c,
        true
      ).amount;
    }
    return ETCScoreCommissionService.computeTotalChannelCommission(
      mokhAmount,
      borgAmount,
      scanAmount,
      userCompany,
      businessSegment
    );
  }

  public static Decimal computeCommissionCap(Employee_Time_Card__c card) {
    Decimal salary = nvl(card.Salary_This_Month__c);
    if (salary <= 0) {
      return 0;
    }
    String profile = card.Employee_Profile__c;
    Decimal multiplier = 0;
    if (profile == 'Territory Manager') {
      multiplier = 4;
    } else if (profile == 'Sales Director') {
      multiplier = 1;
    } else if (profile == 'Sales Manager') {
      multiplier = 2;
    } else if (profile == 'Chief Corporate Sales Officer') {
      multiplier = 0.5;
    } else if (profile == 'Account Manager' || profile == 'Head Client Relationship') {
      multiplier = 3;
    }
    return salary * multiplier;
  }

  public static PaceActivitySummary buildActivitySummary(
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate,
    Date monthStart
  ) {
    PaceActivitySummary summary = new PaceActivitySummary();
    summary.visitStreakDays = 0;
    summary.totalVisits = 0;
    summary.amVisits = 0;
    summary.pmVisits = 0;
    summary.coachingVisits = 0;
    summary.timeOffDays = 0;
    summary.totDays = 0;
    summary.totDaysExcludingWeekends = 0;

    if (dayEntries == null || dayEntries.isEmpty() || asOfDate == null) {
      return summary;
    }

    Map<Date, Employee_Time_Card_Day_Entry__c> byDate = indexDayEntriesByDate(dayEntries);
    Date earliest = monthStart != null ? monthStart : minEntryDate(byDate);
    if (earliest == null) {
      return summary;
    }

    for (Employee_Time_Card_Day_Entry__c entry : dayEntries) {
      if (entry.Date__c == null || entry.Date__c > asOfDate) {
        continue;
      }
      summary.amVisits += visitCount(entry.Planned_AM_Visits__c, entry.Unplanned_AM_Visits__c);
      summary.pmVisits += visitCount(entry.Planned_PM_Visits__c, entry.Unplanned_PM_Visits__c);
      summary.coachingVisits += visitCount(
        entry.Planned_Coaching_Visits__c,
        entry.Unplanned_Coaching_Visits__c
      );
      summary.timeOffDays += nvl(entry.Time_off_Days__c);
    }
    summary.totalVisits = summary.amVisits + summary.pmVisits + summary.coachingVisits;

    Employee_Time_Card_Day_Entry__c asOfEntry = findLatestEntryOnOrBefore(byDate, asOfDate);
    if (asOfEntry != null) {
      summary.totDays = nvl(asOfEntry.TOT_Days__c);
      summary.totDaysExcludingWeekends = nvl(asOfEntry.TOT_Days_Excluding_Weekends__c);
    }

    summary.visitStreakDays = computeVisitStreak(byDate, asOfDate, earliest);
    return summary;
  }

  public static Integer computeStreak(
    List<Employee_Time_Card_Day_Entry__c> dayEntries,
    Date asOfDate
  ) {
    Date monthStart = null;
    if (dayEntries != null && !dayEntries.isEmpty()) {
      monthStart = minEntryDate(indexDayEntriesByDate(dayEntries));
    }
    return computeVisitStreak(indexDayEntriesByDate(dayEntries), asOfDate, monthStart);
  }

  private static Integer computeVisitStreak(
    Map<Date, Employee_Time_Card_Day_Entry__c> byDate,
    Date asOfDate,
    Date monthStart
  ) {
    if (byDate == null || byDate.isEmpty() || asOfDate == null) {
      return 0;
    }

    Date earliest = monthStart != null ? monthStart : minEntryDate(byDate);
    if (earliest == null) {
      return 0;
    }

    Date cursor = asOfDate;
    while (cursor >= earliest && !byDate.containsKey(cursor)) {
      cursor = cursor.addDays(-1);
    }
    if (cursor < earliest) {
      return 0;
    }

    Integer streak = 0;
    while (cursor >= earliest) {
      if (!byDate.containsKey(cursor)) {
        break;
      }
      Employee_Time_Card_Day_Entry__c entry = byDate.get(cursor);
      if (entry.Day_Definition__c == 'Weekend Day') {
        cursor = cursor.addDays(-1);
        continue;
      }
      if (isVisitActivityDay(entry)) {
        streak++;
        cursor = cursor.addDays(-1);
      } else {
        break;
      }
    }
    return streak;
  }

  private static Boolean isVisitActivityDay(Employee_Time_Card_Day_Entry__c entry) {
    if (entry == null) {
      return false;
    }
    if (nvl(entry.Days_with_Activities__c) >= 1) {
      return true;
    }
    return nvl(entry.Total_Visits__c) >= 1 &&
      nvl(entry.Time_off_Days__c) == 0 &&
      entry.Day_Definition__c == 'Weekday';
  }

  private static Integer visitCount(Decimal planned, Decimal unplanned) {
    return nvl(planned).intValue() + nvl(unplanned).intValue();
  }

  private static Map<Date, Employee_Time_Card_Day_Entry__c> indexDayEntriesByDate(
    List<Employee_Time_Card_Day_Entry__c> dayEntries
  ) {
    Map<Date, Employee_Time_Card_Day_Entry__c> byDate = new Map<Date, Employee_Time_Card_Day_Entry__c>();
    if (dayEntries == null) {
      return byDate;
    }
    for (Employee_Time_Card_Day_Entry__c entry : dayEntries) {
      if (entry.Date__c != null) {
        byDate.put(entry.Date__c, entry);
      }
    }
    return byDate;
  }

  private static Date minEntryDate(Map<Date, Employee_Time_Card_Day_Entry__c> byDate) {
    Date earliest = null;
    for (Date d : byDate.keySet()) {
      if (earliest == null || d < earliest) {
        earliest = d;
      }
    }
    return earliest;
  }

  private static Employee_Time_Card_Day_Entry__c findLatestEntryOnOrBefore(
    Map<Date, Employee_Time_Card_Day_Entry__c> byDate,
    Date asOfDate
  ) {
    Employee_Time_Card_Day_Entry__c latest = null;
    for (Date d : byDate.keySet()) {
      if (d > asOfDate) {
        continue;
      }
      if (latest == null || d > latest.Date__c) {
        latest = byDate.get(d);
      }
    }
    return latest;
  }

  private static final Integer ON_FIRE_STREAK_DAYS = 5;
  private static final Integer AM_PM_STRONG_VISITS = 15;
  private static final Integer AM_PM_MIN_VISITS = 8;

  public static List<PaceBadge> buildBadges(
    Employee_Time_Card__c card,
    PaceDetailResult detail,
    PaceWorkingDays wd
  ) {
    List<PaceBadge> badges = new List<PaceBadge>();
    Integer streak = detail.streakDays != null ? detail.streakDays : 0;
    Boolean onFire = streak >= ON_FIRE_STREAK_DAYS;
    badges.add(
      buildBadge(
        'on_fire',
        'On Fire',
        'utility:trending',
        onFire,
        ON_FIRE_STREAK_DAYS + '+ consecutive working days with visits',
        'You\'re on fire! ' + streak + '-day visit streak — visits logged every working day without a gap.',
        streak == 0
          ? 'Log visits today to start a streak — you need ' + ON_FIRE_STREAK_DAYS + ' consecutive working days with visits.'
          : 'Nice momentum — ' + streak + '-day streak so far. Keep visiting every working day until you hit ' + ON_FIRE_STREAK_DAYS + '.'
      )
    );

    Boolean visitWarrior = isVisitWarrior(detail);
    String visitPace = detail.rollupWalkInVisits != null ? detail.rollupWalkInVisits.paceStatus : 'behind';
    String revPace = detail.rollupWalkInRevenue != null ? detail.rollupWalkInRevenue.paceStatus : 'behind';
    Decimal callRate = detail.activitySummary != null ? nvl(detail.activitySummary.callRatePercent) : 0;
    Decimal revProj = detail.rollupWalkInRevenue != null
      ? nvl(detail.rollupWalkInRevenue.projectedAchPercent)
      : 0;
    badges.add(
      buildBadge(
        'visit_warrior',
        'Visit Warrior',
        'utility:trail',
        visitWarrior,
        'Call rate on track while walk-in revenue trails',
        'Visit warrior mode — call rate is ' + humanizePaceStatus(visitPace) + ' (' + formatPercent(callRate) + ') while revenue is ' + humanizePaceStatus(revPace) + '. Your visits are carrying the month.',
        'Stay ahead on calls while revenue catches up — call rate needs to be on track or ahead with revenue still behind (now ' + formatPercent(revProj) + ' projected).'
      )
    );

    badges.add(
      buildBadge(
        'revenue_rocket',
        'Revenue Rocket',
        'utility:jump_to_top',
        revProj >= 100,
        '100%+ projected walk-in revenue for the month',
        'Revenue rocket unlocked — projected walk-in revenue is ' + formatPercent(revProj) + ' of target.',
        'Close the gap on walk-in revenue — projected ' + formatPercent(revProj) + ', need 100% by month end.'
      )
    );

    Boolean tripleThreat = allBrandsVisitOnTrack(detail);
    badges.add(
      buildBadge(
        'triple_threat',
        'Triple Threat',
        'utility:matrix',
        tripleThreat,
        '90%+ projected walk-in visits on every eligible brand',
        'Triple threat! Every eligible brand is projected at 90%+ on walk-in visits.',
        'Lift walk-in visit projections to 90%+ on each eligible brand tab — all must qualify.'
      )
    );

    Decimal projWiScore = detail.commissions != null
      ? nvl(detail.commissions.projectedWalkInScore)
      : 0;
    badges.add(
      buildBadge(
        'score_hunter',
        'Score Hunter',
        'utility:ribbon',
        projWiScore >= 6,
        'Projected walk-in score of 6+ (full salary tier)',
        'Score hunter! Projected walk-in score is ' + projWiScore.intValue() + ' — on track for full salary commission.',
        'Stack walk-in score points on eligible brands — projected ' + projWiScore.intValue() + ' today, need 6+ for full salary tier.'
      )
    );

    badges.add(
      buildBadge(
        'consistency',
        'Consistency',
        'utility:check',
        false,
        'Activities on 80%+ of elapsed weekdays',
        'Consistency champion — you logged activities on 80%+ of elapsed weekdays.',
        'Show up consistently — log at least one activity on 80% of elapsed weekdays this month.'
      )
    );

    Integer amVisits = detail.activitySummary != null ? nvlInt(detail.activitySummary.amVisits) : 0;
    Integer pmVisits = detail.activitySummary != null ? nvlInt(detail.activitySummary.pmVisits) : 0;
    Boolean amEarned = amVisits >= AM_PM_STRONG_VISITS || (amVisits >= AM_PM_MIN_VISITS && amVisits >= pmVisits && amVisits > 0);
    badges.add(
      buildBadge(
        'am_corporate',
        'Corporate Caller',
        'utility:company',
        amEarned,
        AM_PM_STRONG_VISITS + '+ AM visits, or ' + AM_PM_MIN_VISITS + '+ AM visits leading PM (corporate mornings)',
        'Corporate caller — ' + amVisits + ' AM visits logged. Morning corporate route is working.',
        amVisits == 0
          ? 'Book morning corporate calls — aim for ' + AM_PM_STRONG_VISITS + '+ AM visits or lead PM with at least ' + AM_PM_MIN_VISITS + ' AM visits.'
          : 'You have ' + amVisits + ' AM visits — push to ' + AM_PM_STRONG_VISITS + '+ or stay ahead of PM with ' + AM_PM_MIN_VISITS + '+ AM corporate calls.'
      )
    );

    Boolean pmEarned = pmVisits >= AM_PM_STRONG_VISITS || (pmVisits >= AM_PM_MIN_VISITS && pmVisits > amVisits);
    badges.add(
      buildBadge(
        'pm_doctor',
        'Doctor Route',
        'utility:user',
        pmEarned,
        AM_PM_STRONG_VISITS + '+ PM visits, or ' + AM_PM_MIN_VISITS + '+ PM visits leading AM (clinics & polyclinics)',
        'Doctor route mastered — ' + pmVisits + ' PM visits to medical professionals and clinics.',
        pmVisits == 0
          ? 'Plan evening clinic runs — target ' + AM_PM_STRONG_VISITS + '+ PM visits to doctors, or ' + AM_PM_MIN_VISITS + '+ PM visits ahead of AM.'
          : 'You have ' + pmVisits + ' PM visits — reach ' + AM_PM_STRONG_VISITS + '+ or stay ahead of AM with ' + AM_PM_MIN_VISITS + '+ PM clinic calls.'
      )
    );

    Boolean walkInHero = allApplicableBrandsMeet(detail, 'walkInRevenue', REVENUE_ON_TRACK_THRESHOLD);
    badges.add(
      buildBadge(
        'walk_in_hero',
        'Walk-in Hero',
        'utility:money',
        walkInHero,
        '90%+ projected walk-in revenue on every eligible brand',
        'Walk-in hero — every eligible brand is projected at 90%+ walk-in revenue.',
        'Drive each eligible brand tab to 90%+ projected walk-in revenue to unlock this badge.'
      )
    );

    Boolean corpChampion = allApplicableBrandsMeet(detail, 'corpRevenue', REVENUE_ON_TRACK_THRESHOLD);
    badges.add(
      buildBadge(
        'corp_champion',
        'Corporate Champion',
        'utility:opportunity',
        corpChampion,
        '90%+ projected corporate revenue on every eligible brand',
        'Corporate champion — every eligible brand is projected at 90%+ corporate revenue.',
        'Grow corporate revenue projections to 90%+ on each eligible brand tab to earn this badge.'
      )
    );

    return badges;
  }

  private static Boolean allApplicableBrandsMeet(
    PaceDetailResult detail,
    String metricKey,
    Decimal threshold
  ) {
    if (detail.brands == null) {
      return false;
    }
    Integer applicableCount = 0;
    for (PaceBrand b : detail.brands) {
      if (b.applicable != true) {
        continue;
      }
      applicableCount++;
      PaceMetric m = brandMetric(b, metricKey);
      if (m == null || nvl(m.projectedAchPercent) < threshold) {
        return false;
      }
    }
    return applicableCount > 0;
  }

  private static PaceMetric brandMetric(PaceBrand brand, String metricKey) {
    if (brand == null) {
      return null;
    }
    if (metricKey == 'walkInRevenue') {
      return brand.walkInRevenue;
    }
    if (metricKey == 'walkInVisits') {
      return brand.walkInVisits;
    }
    if (metricKey == 'corpRevenue') {
      return brand.corpRevenue;
    }
    if (metricKey == 'corpVisits') {
      return brand.corpVisits;
    }
    return null;
  }

  private static String humanizePaceStatus(String status) {
    if (status == STATUS_AHEAD) {
      return 'ahead';
    }
    if (status == STATUS_ON_TRACK) {
      return 'on track';
    }
    if (status == STATUS_BEHIND) {
      return 'behind';
    }
    if (status == STATUS_CRITICAL) {
      return 'critical';
    }
    return 'not on pace';
  }

  private static Integer nvlInt(Integer value) {
    return value == null ? 0 : value;
  }

  public static List<PaceBadge> buildBadgesWithDayEntries(
    Employee_Time_Card__c card,
    PaceDetailResult detail,
    PaceWorkingDays wd,
    List<Employee_Time_Card_Day_Entry__c> dayEntries
  ) {
    List<PaceBadge> badges = buildBadges(card, detail, wd);
    ConsistencyStats stats = consistencyStats(dayEntries);
    for (Integer i = 0; i < badges.size(); i++) {
      if (badges[i].badgeKey == 'consistency') {
        Boolean earned = consistencyEarned(stats);
        badges[i].earned = earned;
        if (earned) {
          badges[i].earnedReason =
            'Consistency champion — activities on ' +
            stats.activeDays +
            ' of ' +
            stats.elapsedWeekdays +
            ' weekdays (' +
            formatPercent(stats.ratio * 100) +
            ').';
        } else if (stats.elapsedWeekdays > 0) {
          badges[i].howToEarn =
            'Keep showing up — activities on ' +
            stats.activeDays +
            ' of ' +
            stats.elapsedWeekdays +
            ' weekdays (' +
            formatPercent(stats.ratio * 100) +
            '). Hit 80% to unlock.';
        }
        badges[i].description = earned ? badges[i].earnedReason : badges[i].howToEarn;
      }
    }
    return badges;
  }

  private class ConsistencyStats {
    Integer activeDays;
    Integer elapsedWeekdays;
    Decimal ratio;
  }

  private static ConsistencyStats consistencyStats(List<Employee_Time_Card_Day_Entry__c> dayEntries) {
    ConsistencyStats stats = new ConsistencyStats();
    stats.activeDays = 0;
    stats.elapsedWeekdays = 0;
    stats.ratio = 0;
    if (dayEntries == null || dayEntries.isEmpty()) {
      return stats;
    }
    Date asOf = Date.today();
    for (Employee_Time_Card_Day_Entry__c e : dayEntries) {
      if (e.Date__c == null || e.Date__c > asOf) {
        continue;
      }
      if (e.Day_Definition__c == 'Weekend Day') {
        continue;
      }
      stats.elapsedWeekdays++;
      if (nvl(e.Days_with_Activities__c) >= 1) {
        stats.activeDays++;
      }
    }
    if (stats.elapsedWeekdays > 0) {
      stats.ratio = Decimal.valueOf(stats.activeDays) / Decimal.valueOf(stats.elapsedWeekdays);
    }
    return stats;
  }

  private static Boolean consistencyEarned(ConsistencyStats stats) {
    if (stats == null || stats.elapsedWeekdays == 0) {
      return false;
    }
    return stats.ratio >= 0.8;
  }

  private static PaceBadge buildBadge(
    String key,
    String label,
    String icon,
    Boolean earned,
    String criteria,
    String earnedReason,
    String howToEarn
  ) {
    PaceBadge b = new PaceBadge();
    b.badgeKey = key;
    b.label = label;
    b.iconName = icon;
    b.earned = earned;
    b.criteria = criteria;
    b.earnedReason = earnedReason;
    b.howToEarn = howToEarn;
    b.description = earned ? earnedReason : howToEarn;
    return b;
  }

  private static Boolean isVisitWarrior(PaceDetailResult detail) {
    if (detail.rollupWalkInRevenue == null || detail.rollupWalkInVisits == null) {
      return false;
    }
    Set<String> visitAhead = new Set<String>{ STATUS_AHEAD, STATUS_ON_TRACK };
    Set<String> revBehind = new Set<String>{ STATUS_BEHIND, STATUS_CRITICAL };
    return visitAhead.contains(detail.rollupWalkInVisits.paceStatus) &&
      revBehind.contains(detail.rollupWalkInRevenue.paceStatus);
  }

  private static Boolean allBrandsVisitOnTrack(PaceDetailResult detail) {
    if (detail.brands == null) {
      return false;
    }
    Integer applicableCount = 0;
    for (PaceBrand b : detail.brands) {
      if (b.applicable != true) {
        continue;
      }
      applicableCount++;
      if (b.walkInVisits == null || b.walkInVisits.projectedAchPercent < REVENUE_ON_TRACK_THRESHOLD) {
        return false;
      }
    }
    return applicableCount > 0;
  }

  public static List<PaceAction> buildNextBestActions(
    Employee_Time_Card__c card,
    PaceDetailResult detail,
    PaceWorkingDays wd
  ) {
    List<PaceAction> actions = new List<PaceAction>();
    if (detail.rollupWalkInRevenue != null && detail.rollupWalkInVisits != null) {
      if (
        paceRank(detail.rollupWalkInVisits.paceStatus) < paceRank(detail.rollupWalkInRevenue.paceStatus)
      ) {
        actions.add(
          action(
            1,
            'Boost visit pace',
            'Visits are lagging revenue — book 2 AM calls today to stay on track.',
            'utility:event'
          )
        );
      }
    }

    if (detail.brands != null) {
      for (PaceBrand b : detail.brands) {
        if (b.applicable != true) {
          continue;
        }
        if (
          b.walkInRevenue != null &&
          b.walkInRevenue.projectedAchPercent < REVENUE_ON_TRACK_THRESHOLD &&
          b.walkInRevenue.target > 0
        ) {
          Decimal gap = b.walkInRevenue.target - b.walkInRevenue.projectedActual;
          if (gap > 0) {
            actions.add(
              action(
                2,
                b.brandLabel + ' walk-in revenue',
                'Trending below 90% — close roughly ' +
                  gap.setScale(0).format() +
                  ' more walk-in revenue this month.',
                'utility:money'
              )
            );
          }
        }
      }
    }

    if (detail.streakDays == 0) {
      actions.add(
        action(
          3,
          'Rebuild your streak',
          'Complete planned visits today to start a new activity streak.',
          'utility:refresh'
        )
      );
    }

    if (detail.commissions != null) {
      Decimal projScore = detail.commissions.projectedWalkInScore;
      if (projScore >= 2 && projScore < 3) {
        actions.add(
          action(
            4,
            'Unlock 50% salary commission',
            'Earn 1 more visit achievement (any brand) to reach walk-in score 3.',
            'utility:unlock'
          )
        );
      }
    }

    if (detail.rollupWalkInRevenue != null && detail.rollupWalkInRevenue.paceStatus == STATUS_CRITICAL) {
      actions.add(
        action(
          5,
          'Critical pace alert',
          'Walk-in revenue pace is below 50% projected — prioritize top accounts this week.',
          'utility:warning'
        )
      );
    }

    if (wd.visitsRunRatePercent < 80 && wd.visitsRunRateTarget > 0) {
      actions.add(
        action(
          6,
          'Daily visits behind',
          'You are at ' +
            wd.visitsRunRatePercent.setScale(0) +
            '% of expected visits for days elapsed — add calls today.',
          'utility:call'
        )
      );
    }

    return sortActionsByPriority(actions);
  }

  private static List<PaceAction> sortActionsByPriority(List<PaceAction> actions) {
    List<PaceAction> sorted = new List<PaceAction>(actions);
    for (Integer i = 0; i < sorted.size(); i++) {
      for (Integer j = i + 1; j < sorted.size(); j++) {
        Integer pi = sorted[i].priority != null ? sorted[i].priority : 99;
        Integer pj = sorted[j].priority != null ? sorted[j].priority : 99;
        if (pj < pi) {
          PaceAction tmp = sorted[i];
          sorted[i] = sorted[j];
          sorted[j] = tmp;
        }
      }
    }
    return sorted;
  }

  private static PaceAction action(Integer priority, String title, String body, String icon) {
    PaceAction a = new PaceAction();
    a.priority = priority;
    a.title = title;
    a.body = body;
    a.iconName = icon;
    return a;
  }

  public static Decimal achievementPercent(Decimal actual, Decimal target) {
    return EmployeeTimeCardTargetCalculationService.achievementPercent(actual, target);
  }

  public static String paceStatusFromProjected(Decimal projectedAch) {
    if (projectedAch >= 100) {
      return STATUS_AHEAD;
    }
    if (projectedAch >= REVENUE_ON_TRACK_THRESHOLD) {
      return STATUS_ON_TRACK;
    }
    if (projectedAch >= CRITICAL_THRESHOLD) {
      return STATUS_BEHIND;
    }
    return STATUS_CRITICAL;
  }

  private static Integer paceRank(String status) {
    if (status == STATUS_AHEAD) {
      return 4;
    }
    if (status == STATUS_ON_TRACK) {
      return 3;
    }
    if (status == STATUS_BEHIND) {
      return 2;
    }
    return 1;
  }

  public static String worstStatus(List<String> statuses) {
    String worst = STATUS_AHEAD;
    for (String s : statuses) {
      if (paceRank(s) < paceRank(worst)) {
        worst = s;
      }
    }
    return worst;
  }

  public static Integer countEarnedBadges(List<PaceBadge> badges) {
    Integer count = 0;
    if (badges == null) {
      return 0;
    }
    for (PaceBadge b : badges) {
      if (b.earned == true) {
        count++;
      }
    }
    return count;
  }

  private static String getQueriedReportDetails(Employee_Time_Card__c card) {
    if (card == null) {
      return null;
    }
    Map<String, Object> populated = card.getPopulatedFieldsAsMap();
    return populated.containsKey('Employee_Report_Details__c')
      ? (String) card.get('Employee_Report_Details__c')
      : null;
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}