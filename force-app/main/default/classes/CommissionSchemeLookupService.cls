/**
 * Shared commission-scheme lookups for rate and growth tier selection.
 * Used by Employee Time Card commission; mirrors CommissionRateCalculationBatch logic
 * with revenue achievement % for growth tier matching and visits % vs CMDT for Yes/No/N/A.
 */
public without sharing class CommissionSchemeLookupService {

  public class SettingsCache {
    public Map<String, Commission_Settings__c> commissionSettingsByBusiness =
      new Map<String, Commission_Settings__c>();
    public Map<String, Decimal> companyVisitsThresholdRatio = new Map<String, Decimal>();
  }

  @TestVisible
  private static SettingsCache cachedSettings;

  public static SettingsCache loadActiveSettings() {
    if (cachedSettings != null && !Test.isRunningTest()) {
      return cachedSettings;
    }

    SettingsCache cache = new SettingsCache();

    for (Commission_Settings__c cs : [
      SELECT
        Id,
        Business__c,
        (
          SELECT
            Id,
            Role__c,
            AMCommissionRate__c,
            PMCommissionRate__c,
            Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
          ORDER BY Commission_Rate__r.Rate__c DESC
        ),
        (
          SELECT
            Id,
            AMGrowthPercentage__c,
            PMGrowthPercentage__c,
            VisitsAchieved__c,
            CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
          ORDER BY CommissionRate__r.Rate__c DESC
        )
      FROM Commission_Settings__c
      WHERE Active__c = TRUE
    ]) {
      cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    }

    for (CompanySettings__mdt setting : CompanySettings__mdt.getAll().values()) {
      if (setting.percentageAchieved__c != null) {
        cache.companyVisitsThresholdRatio.put(
          setting.UserCompany__c,
          setting.percentageAchieved__c / 100
        );
      }
    }

    cachedSettings = cache;
    return cache;
  }

  @TestVisible
  static void resetCacheForTest() {
    cachedSettings = null;
  }

  /**
   * @return Commission rate as decimal multiplier (0.0028 for a 0.28% scheme rate).
   */
  public static Decimal getCommissionRate(
    List<Commission_Scheme__c> schemes,
    Decimal achPercent,
    String role,
    Boolean isAM
  ) {
    if (schemes == null || String.isBlank(role)) {
      return 0;
    }

    Decimal ach = percentPointsToRatio(achPercent);
    Decimal highestQualifyingThreshold = -1;
    Decimal finalCommissionRate = 0;

    for (Commission_Scheme__c s : schemes) {
      if (
        s.Role__c == role &&
        s.Commission_Rate__r != null &&
        s.Commission_Rate__r.Rate__c != null
      ) {
        Decimal threshold = s.Commission_Rate__r.Rate__c / 100;

        if (threshold <= ach && threshold > highestQualifyingThreshold) {
          highestQualifyingThreshold = threshold;
          finalCommissionRate = isAM ? s.AMCommissionRate__c : s.PMCommissionRate__c;
        }
      }
    }

    return finalCommissionRate == null ? 0 : commissionSchemeToMultiplier(finalCommissionRate);
  }

  /**
   * Converts a commission scheme Percent value to percent points for UI display
   * (28 or 0.28 both mean 0.28%).
   */
  @TestVisible
  private static Decimal commissionSchemeValueToPercentPoints(Decimal rawValue) {
    if (rawValue == null) {
      return 0;
    }
    return Math.abs(rawValue) > 1 ? rawValue / 100 : rawValue;
  }

  /**
   * Commission scheme values are small percentages (0.28%): convert to calc multiplier (0.0028).
   */
  @TestVisible
  private static Decimal commissionSchemeToMultiplier(Decimal rawValue) {
    return commissionSchemeValueToPercentPoints(rawValue) / 100;
  }

  /**
   * Growth tier is matched on revenue achievement % vs CommissionRate__r.Rate__c.
   * N/A rows always qualify; Yes/No rows depend on visits Ach % vs Company Settings CMDT.
   *
   * @param revenueAchPercent Revenue achievement as percent points (91 for 91%).
   * @return Growth modifier as decimal (0.50 for 50%).
   */
  public static Decimal getGrowthRate(
    List<Growth_Rate_Scheme__c> schemes,
    Decimal revenueAchPercent,
    Boolean visitsAchievedMet,
    Boolean isAM
  ) {
    if (schemes == null) {
      return 0;
    }

    Decimal ach = percentPointsToRatio(revenueAchPercent);
    Decimal highestQualifyingThreshold = -1;
    Decimal finalGrowthRate = 0;

    for (Growth_Rate_Scheme__c s : schemes) {
      if (s.CommissionRate__r == null || s.CommissionRate__r.Rate__c == null) {
        continue;
      }

      Decimal threshold = s.CommissionRate__r.Rate__c / 100;
      Boolean match = false;

      if (s.VisitsAchieved__c == 'N/A') {
        match = true;
      } else if (visitsAchievedMet == true && s.VisitsAchieved__c == 'Yes') {
        match = true;
      } else if (visitsAchievedMet == false && s.VisitsAchieved__c == 'No') {
        match = true;
      }

      if (match && threshold <= ach && threshold > highestQualifyingThreshold) {
        highestQualifyingThreshold = threshold;
        finalGrowthRate = isAM ? s.AMGrowthPercentage__c : s.PMGrowthPercentage__c;
      }
    }

    return finalGrowthRate == null ? 0 : schemePercentToMultiplier(finalGrowthRate);
  }

  public static Boolean visitsAchievedMet(
    Decimal visitsAchPercent,
    String companyName,
    Map<String, Decimal> companyThresholdRatio
  ) {
    if (companyThresholdRatio == null || !companyThresholdRatio.containsKey(companyName)) {
      return false;
    }
    return percentPointsToRatio(visitsAchPercent) >= companyThresholdRatio.get(companyName);
  }

  /**
   * Converts achievement / threshold values expressed as percent points (91, 100, 90)
   * into a decimal ratio for comparison (0.91, 1.0, 0.90).
   */
  @TestVisible
  private static Decimal percentPointsToRatio(Decimal percentPoints) {
    return EmployeeTimeCardTargetCalculationService.roundAchievementPercent(percentPoints) / 100;
  }

  /**
   * Normalizes scheme rate/growth Percent fields to a decimal multiplier.
   * Org data uses two storage styles on Percent fields:
   *   - Decimal multiplier (e.g. PMCommissionRate__c = 0.24 for 24%)
   *   - Percent points (e.g. PMGrowthPercentage__c = 50 for 50%, or test inserts 24)
   * Values with absolute magnitude > 1 are treated as percent points.
   */
  @TestVisible
  private static Decimal schemePercentToMultiplier(Decimal rawValue) {
    if (rawValue == null) {
      return 0;
    }
    return Math.abs(rawValue) > 1 ? rawValue / 100 : rawValue;
  }

  /** @deprecated use percentPointsToRatio */
  @TestVisible
  private static Decimal percentToRatio(Decimal achPercent) {
    return percentPointsToRatio(achPercent);
  }
}