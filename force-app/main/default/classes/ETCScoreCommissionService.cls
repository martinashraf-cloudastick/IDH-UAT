/**
 * Scores Employee Time Card achievements. Salary-based commission amounts are
 * formula fields on Employee_Time_Card__c so they recalculate when salary changes.
 */
public without sharing class ETCScoreCommissionService {

  private static final Decimal REVENUE_ACH_THRESHOLD = 90;
  private static final Decimal REVENUE_SCORE = 2;
  private static final Decimal VISIT_SCORE = 1;

  public static void applyScoreCommissionFields(
    Employee_Time_Card__c etc,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    applyScoreCommissionFields(etc, null, null, null, settingsCache);
  }

  public static void applyScoreCommissionFields(
    Employee_Time_Card__c etc,
    String profileName,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    applyScoreCommissionFields(etc, profileName, null, null, settingsCache);
  }

  public static void applyScoreCommissionFields(
    Employee_Time_Card__c etc,
    String profileName,
    String userCompany,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    applyScoreCommissionFields(etc, profileName, userCompany, null, settingsCache);
  }

  public static void applyScoreCommissionFields(
    Employee_Time_Card__c etc,
    String profileName,
    String userCompany,
    String businessSegment,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    if (etc == null) {
      return;
    }

    CommissionSchemeLookupService.SettingsCache cache = settingsCache;
    if (cache == null) {
      cache = CommissionSchemeLookupService.loadActiveSettings();
    }

    etc.Walk_In_Score__c = calculateWalkInScore(etc, userCompany, businessSegment, cache);
    etc.Corporate_Score__c = calculateCorporateScore(etc, userCompany, businessSegment, cache);
  }

  public static Decimal calculateWalkInScore(
    Employee_Time_Card__c etc,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    return calculateWalkInScore(etc, null, null, cache);
  }

  public static Decimal calculateWalkInScore(
    Employee_Time_Card__c etc,
    String userCompany,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    return calculateWalkInScore(etc, userCompany, null, cache);
  }

  /**
   * Walk-in scoring is allowed only when monthly salary is at least scheme walk-in commission.
   */
  public static Boolean isWalkInScoringAllowed(Employee_Time_Card__c etc) {
    return nvl(etc.Salary_This_Month__c) >= nvl(etc.Total_Walk_in_Commission__c);
  }

  /**
   * Corporate scoring is allowed only when monthly salary is at least scheme corporate commission.
   */
  public static Boolean isCorporateScoringAllowed(Employee_Time_Card__c etc) {
    return nvl(etc.Salary_This_Month__c) >= nvl(etc.Total_Corporate_Commission__c);
  }

  public static Decimal calculateWalkInScore(
    Employee_Time_Card__c etc,
    String userCompany,
    String businessSegment,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    if (!isWalkInScoringAllowed(etc)) {
      return 0;
    }

    Decimal score = 0;
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Al Mokhtabar')) {
      score += revenueScore(etc.Al_Mokhtabar_Walk_in_Revenue_Ach__c);
      score += visitScore(etc.Al_Mokhtabar_Walk_in_Visits_Ach__c, 'Al Mokhtabar', cache);
    }
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Al Borg')) {
      score += revenueScore(etc.Al_Borg_Walk_in_Revenue_Ach__c);
      score += visitScore(etc.Al_Borg_Walk_in_Visits_Ach__c, 'Al Borg', cache);
    }
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Borgscan')) {
      score += revenueScore(etc.Al_Borg_Scan_Walk_in_Revenue_Ach__c);
      score += visitScore(etc.Al_Borg_Scan_Walk_in_Visits_Ach__c, 'Borgscan', cache);
    }
    return score;
  }

  public static Decimal calculateCorporateScore(
    Employee_Time_Card__c etc,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    return calculateCorporateScore(etc, null, null, cache);
  }

  public static Decimal calculateCorporateScore(
    Employee_Time_Card__c etc,
    String userCompany,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    return calculateCorporateScore(etc, userCompany, null, cache);
  }

  public static Decimal calculateCorporateScore(
    Employee_Time_Card__c etc,
    String userCompany,
    String businessSegment,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    if (!isCorporateScoringAllowed(etc)) {
      return 0;
    }

    Decimal score = 0;
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Al Mokhtabar')) {
      score += revenueScore(etc.Al_Mokhtabar_Corp_Revenue_Ach__c);
      score += visitScore(etc.Al_Mokhtabar_Corp_Visits_Ach__c, 'Al Mokhtabar', cache);
    }
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Al Borg')) {
      score += revenueScore(etc.Al_Borg_Corp_Revenue_Ach__c);
      score += visitScore(etc.Al_Borg_Corp_Visits_Ach__c, 'Al Borg', cache);
    }
    if (isScoreEligibleForBrand(etc, userCompany, businessSegment, 'Borgscan')) {
      score += revenueScore(etc.Al_Borg_Scan_Corp_Revenue_Ach__c);
      score += visitScore(etc.Al_Borg_Scan_Corp_Visits_Ach__c, 'Borgscan', cache);
    }
    return score;
  }

  public static Boolean businessSegmentIncludesBorgScan(String businessSegment) {
    if (String.isBlank(businessSegment)) {
      return false;
    }
    return businessSegment == 'Borg Scan' || businessSegment.endsWith('&Scan');
  }

  /**
   * B2B is classified like AM-Lab for commission tier and total-brand selection.
   */
  public static String resolveLabSegment(String businessSegment) {
    if (businessSegment == 'B2B') {
      return 'AM-Lab';
    }
    return businessSegment;
  }

  public static Boolean isLabOnlySegment(String businessSegment) {
    if (String.isBlank(businessSegment)) {
      return false;
    }
    String segment = resolveLabSegment(businessSegment);
    return segment == 'PM-Lab' ||
      segment == 'AM-Lab' ||
      businessSegment == 'Borg Scan';
  }

  /**
   * Non-IDH users on lab-only segments use compact score commission tiers (0-1=0%, 2=50%, 3+=100%).
   */
  public static Boolean usesCompactScoreCommissionTier(String userCompany, String businessSegment) {
    return !String.isBlank(userCompany) &&
      userCompany != 'IDH' &&
      isLabOnlySegment(businessSegment);
  }

  /**
   * Resolves commission settings business key; B2B falls back to AM-Lab when no B2B row exists.
   */
  public static Commission_Settings__c resolveCommissionSettings(
    String businessSegment,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    if (cache == null || String.isBlank(businessSegment)) {
      return null;
    }
    Commission_Settings__c settings = cache.commissionSettingsByBusiness.get(businessSegment);
    if (settings == null && businessSegment == 'B2B') {
      settings = cache.commissionSettingsByBusiness.get('AM-Lab');
    }
    return settings;
  }

  /**
   * Sums brand channel commissions based on user company and business segment.
   */
  public static Decimal computeTotalChannelCommission(
    Decimal mokhAmount,
    Decimal borgAmount,
    Decimal scanAmount,
    String userCompany,
    String businessSegment
  ) {
    mokhAmount = nvl(mokhAmount);
    borgAmount = nvl(borgAmount);
    scanAmount = nvl(scanAmount);

    if (String.isBlank(userCompany)) {
      return mokhAmount + borgAmount + scanAmount;
    }

    if (userCompany == 'IDH') {
      if (businessSegmentIncludesBorgScan(businessSegment)) {
        return mokhAmount + borgAmount + scanAmount;
      }
      if (isLabOnlySegment(businessSegment)) {
        return mokhAmount + borgAmount;
      }
      return mokhAmount + borgAmount + scanAmount;
    }

    Decimal ownBrand = ownBrandCommission(userCompany, mokhAmount, borgAmount, scanAmount);
    if (businessSegmentIncludesBorgScan(businessSegment) && userCompany != 'Borgscan') {
      return ownBrand + scanAmount;
    }
    return ownBrand;
  }

  @TestVisible
  private static Decimal ownBrandCommission(
    String userCompany,
    Decimal mokhAmount,
    Decimal borgAmount,
    Decimal scanAmount
  ) {
    if (userCompany == 'Al Mokhtabar') {
      return mokhAmount;
    }
    if (userCompany == 'Al Borg') {
      return borgAmount;
    }
    if (userCompany == 'Borgscan') {
      return scanAmount;
    }
    return 0;
  }

  public static Boolean brandHasTargets(Employee_Time_Card__c etc, String brandCompany) {
    if (etc == null || String.isBlank(brandCompany)) {
      return false;
    }
    if (brandCompany == 'Al Mokhtabar') {
      return hasPositiveTarget(
        etc.Al_Mokhtabar_Walk_in_Revenue_Target__c,
        etc.Al_Mokhtabar_Walk_in_Visits_Target__c,
        etc.Al_Mokhtabar_Corp_Revenue_Target__c,
        etc.Al_Mokhtabar_Corp_Visits_Target__c
      );
    }
    if (brandCompany == 'Al Borg') {
      return hasPositiveTarget(
        etc.Al_Borg_Walk_in_Revenue_Target__c,
        etc.Al_Borg_Walk_in_Visits_Target__c,
        etc.Al_Borg_Corp_Revenue_Target__c,
        etc.Al_Borg_Corp_Visits_Target__c
      );
    }
    if (brandCompany == 'Borgscan') {
      return hasPositiveTarget(
        etc.Al_Borg_Scan_Walk_in_Revenue_Target__c,
        etc.Al_Borg_Scan_Walk_in_Visits_Target__c,
        etc.Al_Borg_Scan_Corp_Revenue_Target__c,
        etc.Al_Borg_Scan_Corp_Visits_Target__c
      );
    }
    return false;
  }

  public static Boolean isScoreEligibleForBrand(
    Employee_Time_Card__c etc,
    String userCompany,
    String businessSegment,
    String brandCompany
  ) {
    if (String.isBlank(brandCompany)) {
      return true;
    }
    if (String.isBlank(userCompany)) {
      return true;
    }

    if (brandCompany == 'Borgscan') {
      return userCompany == 'Borgscan' || businessSegmentIncludesBorgScan(businessSegment);
    }

    if (userCompany == 'IDH') {
      if (brandCompany == 'Al Borg' || brandCompany == 'Al Mokhtabar') {
        return brandHasTargets(etc, brandCompany);
      }
      return false;
    }

    return userCompany == brandCompany;
  }

  @TestVisible
  private static Boolean hasPositiveTarget(Decimal t1, Decimal t2, Decimal t3, Decimal t4) {
    return nvl(t1) > 0 || nvl(t2) > 0 || nvl(t3) > 0 || nvl(t4) > 0;
  }

  @TestVisible
  private static Decimal revenueScore(Decimal achievementPercent) {
    return EmployeeTimeCardTargetCalculationService.roundAchievementPercent(achievementPercent) >= REVENUE_ACH_THRESHOLD
      ? REVENUE_SCORE
      : 0;
  }

  @TestVisible
  private static Decimal visitScore(
    Decimal visitsAchPercent,
    String companyName,
    CommissionSchemeLookupService.SettingsCache cache
  ) {
    if (
      CommissionSchemeLookupService.visitsAchievedMet(
        visitsAchPercent,
        companyName,
        cache.companyVisitsThresholdRatio
      )
    ) {
      return VISIT_SCORE;
    }
    return 0;
  }

  /**
   * Standard tier: score 3-5 earns 50% of salary; score 6+ earns 100% of salary.
   * Mirrors Walk_In_Score_Commission__c / Corporate_Score_Commission__c formulas for IDH and Lab&Scan.
   */
  public static Decimal scoreToSalaryCommission(Decimal score, Decimal salary) {
    return scoreToSalaryCommissionStandard(score, salary);
  }

  /**
   * Compact tier (non-IDH lab-only): score 2 = 50%, score 3+ = 100%.
   * Standard tier otherwise: score 3-5 = 50%, score 6+ = 100%.
   */
  public static Decimal scoreToSalaryCommission(
    Decimal score,
    Decimal salary,
    String userCompany,
    String businessSegment
  ) {
    if (salary == null || salary <= 0) {
      return 0;
    }
    if (usesCompactScoreCommissionTier(userCompany, businessSegment)) {
      return scoreToSalaryCommissionCompact(score, salary);
    }
    return scoreToSalaryCommissionStandard(score, salary);
  }

  @TestVisible
  private static Decimal scoreToSalaryCommissionStandard(Decimal score, Decimal salary) {
    if (salary == null || salary <= 0) {
      return 0;
    }
    if (score >= 6) {
      return salary;
    }
    if (score >= 3) {
      return salary * 0.5;
    }
    return 0;
  }

  @TestVisible
  private static Decimal scoreToSalaryCommissionCompact(Decimal score, Decimal salary) {
    if (salary == null || salary <= 0) {
      return 0;
    }
    if (score >= 3) {
      return salary;
    }
    if (score >= 2) {
      return salary * 0.5;
    }
    return 0;
  }

  public static Decimal applyCap(Decimal uncappedAmount, Decimal capAmount) {
    if (capAmount == null || capAmount <= 0) {
      return uncappedAmount;
    }
    return Math.min(uncappedAmount, capAmount);
  }

  /**
   * When salary is below total scheme commission, scoring is bypassed and scheme totals are paid.
   * Otherwise pays the higher of scheme totals vs salary-based score commission when combined score is positive.
   */
  public static Decimal computeUncappedFinalCommission(
    Decimal salary,
    Decimal walkInScore,
    Decimal corporateScore,
    Decimal totalWalkInCommission,
    Decimal totalCorporateCommission,
    Decimal walkInScoreCommission,
    Decimal corporateScoreCommission
  ) {
    Decimal totalChannel = nvl(totalWalkInCommission) + nvl(totalCorporateCommission);
    if (nvl(salary) < totalChannel) {
      return totalChannel;
    }
    if (nvl(walkInScore) + nvl(corporateScore) <= 0) {
      return 0;
    }
    Decimal totalScoreCommission = nvl(walkInScoreCommission) + nvl(corporateScoreCommission);
    return Math.max(totalChannel, totalScoreCommission);
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}