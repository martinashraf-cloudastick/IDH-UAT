/**
 * Computes per-brand walk-in and corporate commission amounts on Employee_Time_Card__c
 * using achievement %, ACT revenue, and commission/growth scheme tables.
 */
public without sharing class EmployeeTimeCardCommissionService {

  public class ChannelCommissionResult {
    public Decimal amount;
    public Decimal commissionSchemeRatePct;
    public Decimal growthSchemeRatePct;

    public ChannelCommissionResult(Decimal amount, Decimal commissionSchemeRatePct, Decimal growthSchemeRatePct) {
      this.amount = amount;
      this.commissionSchemeRatePct = commissionSchemeRatePct;
      this.growthSchemeRatePct = growthSchemeRatePct;
    }
  }

  public static void applyCommissionFields(
    Employee_Time_Card__c etc,
    String businessSegment,
    String profileName,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    applyCommissionFields(etc, businessSegment, profileName, null, settingsCache);
  }

  public static void applyCommissionFields(
    Employee_Time_Card__c etc,
    String businessSegment,
    String profileName,
    String userCompany,
    CommissionSchemeLookupService.SettingsCache settingsCache
  ) {
    if (etc == null) {
      return;
    }

    CommissionSchemeLookupService.SettingsCache cache = settingsCache;
    if (cache == null) {
      cache = CommissionSchemeLookupService.loadActiveSettings();
    }

    Commission_Settings__c settings = ETCScoreCommissionService.resolveCommissionSettings(
      businessSegment,
      cache
    );

    ChannelCommissionResult mokhWalkIn = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Al Mokhtabar',
      etc.Al_Mokhtabar_Walk_in_Revenue_Ach__c,
      etc.Al_Mokhtabar_Walk_in_Visits_Ach__c,
      etc.Al_Mokhtabar_Walk_in_Revenue__c,
      false
    );
    ChannelCommissionResult borgWalkIn = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Al Borg',
      etc.Al_Borg_Walk_in_Revenue_Ach__c,
      etc.Al_Borg_Walk_in_Visits_Ach__c,
      etc.Al_Borg_Walk_in_Revenue__c,
      false
    );
    ChannelCommissionResult scanWalkIn = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Borgscan',
      etc.Al_Borg_Scan_Walk_in_Revenue_Ach__c,
      etc.Al_Borg_Scan_Walk_in_Visits_Ach__c,
      etc.Al_Borg_Scan_Walk_in_Revenue__c,
      false
    );

    ChannelCommissionResult mokhCorp = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Al Mokhtabar',
      etc.Al_Mokhtabar_Corp_Revenue_Ach__c,
      etc.Al_Mokhtabar_Corp_Visits_Ach__c,
      etc.Al_Mokhtabar_Corp_Revenue__c,
      true
    );
    ChannelCommissionResult borgCorp = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Al Borg',
      etc.Al_Borg_Corp_Revenue_Ach__c,
      etc.Al_Borg_Corp_Visits_Ach__c,
      etc.Al_Borg_Corp_Revenue__c,
      true
    );
    ChannelCommissionResult scanCorp = computeChannelCommission(
      settings,
      cache,
      profileName,
      'Borgscan',
      etc.Al_Borg_Scan_Corp_Revenue_Ach__c,
      etc.Al_Borg_Scan_Corp_Visits_Ach__c,
      etc.Al_Borg_Scan_Corp_Revenue__c,
      true
    );

    etc.Al_Mokhtabar_Walk_in_Commission__c = mokhWalkIn.amount;
    etc.Al_Mokhtabar_WI_Comm_Rate__c = mokhWalkIn.commissionSchemeRatePct;
    etc.Al_Mokhtabar_WI_Growth_Rate__c = mokhWalkIn.growthSchemeRatePct;

    etc.Al_Borg_Walk_in_Commission__c = borgWalkIn.amount;
    etc.Al_Borg_WI_Comm_Rate__c = borgWalkIn.commissionSchemeRatePct;
    etc.Al_Borg_WI_Growth_Rate__c = borgWalkIn.growthSchemeRatePct;

    etc.Al_Borg_Scan_Walk_in_Commission__c = scanWalkIn.amount;
    etc.Al_Borg_Scan_WI_Comm_Rate__c = scanWalkIn.commissionSchemeRatePct;
    etc.Al_Borg_Scan_WI_Growth_Rate__c = scanWalkIn.growthSchemeRatePct;

    etc.Total_Walk_in_Commission__c = ETCScoreCommissionService.computeTotalChannelCommission(
      mokhWalkIn.amount,
      borgWalkIn.amount,
      scanWalkIn.amount,
      userCompany,
      businessSegment
    );

    etc.Al_Mokhtabar_Corporate_Commission__c = mokhCorp.amount;
    etc.Al_Mokhtabar_Corp_Comm_Rate__c = mokhCorp.commissionSchemeRatePct;
    etc.Al_Mokhtabar_Corp_Growth_Rate__c = mokhCorp.growthSchemeRatePct;

    etc.Al_Borg_Corporate_Commission__c = borgCorp.amount;
    etc.Al_Borg_Corp_Comm_Rate__c = borgCorp.commissionSchemeRatePct;
    etc.Al_Borg_Corp_Growth_Rate__c = borgCorp.growthSchemeRatePct;

    etc.Al_Borg_Scan_Corporate_Commission__c = scanCorp.amount;
    etc.Al_Borg_Scan_Corp_Comm_Rate__c = scanCorp.commissionSchemeRatePct;
    etc.Al_Borg_Scan_Corp_Growth_Rate__c = scanCorp.growthSchemeRatePct;

    etc.Total_Corporate_Commission__c = ETCScoreCommissionService.computeTotalChannelCommission(
      mokhCorp.amount,
      borgCorp.amount,
      scanCorp.amount,
      userCompany,
      businessSegment
    );

    etc.Commission_Last_Updated__c = System.now();
  }

  public static void applyCommissionToTimeCard(Id employeeTimeCardId) {
    if (employeeTimeCardId == null) {
      return;
    }

    List<Employee_Time_Card__c> cards = [
      SELECT
        Id,
        Employee__r.Company__c,
        Employee__r.BusinessSegment__c,
        Employee__r.Profile.Name,
        Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        Al_Borg_Walk_in_Revenue_Ach__c,
        Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        Al_Mokhtabar_Walk_in_Visits_Ach__c,
        Al_Borg_Walk_in_Visits_Ach__c,
        Al_Borg_Scan_Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Corp_Revenue_Ach__c,
        Al_Borg_Corp_Revenue_Ach__c,
        Al_Borg_Scan_Corp_Revenue_Ach__c,
        Al_Mokhtabar_Corp_Visits_Ach__c,
        Al_Borg_Corp_Visits_Ach__c,
        Al_Borg_Scan_Corp_Visits_Ach__c,
        Al_Mokhtabar_Walk_in_Revenue__c,
        Al_Borg_Walk_in_Revenue__c,
        Al_Borg_Scan_Walk_in_Revenue__c,
        Al_Mokhtabar_Corp_Revenue__c,
        Al_Borg_Corp_Revenue__c,
        Al_Borg_Scan_Corp_Revenue__c
      FROM Employee_Time_Card__c
      WHERE Id = :employeeTimeCardId
      LIMIT 1
    ];

    if (cards.isEmpty()) {
      return;
    }

    Employee_Time_Card__c etc = cards[0];
    applyCommissionFields(
      etc,
      etc.Employee__r.BusinessSegment__c,
      etc.Employee__r.Profile.Name,
      etc.Employee__r.Company__c,
      null
    );
    update etc;
  }

  public static ChannelCommissionResult computeChannelCommission(
    Commission_Settings__c settings,
    CommissionSchemeLookupService.SettingsCache cache,
    String profileName,
    String companyName,
    Decimal revenueAchPercent,
    Decimal visitsAchPercent,
    Decimal revenueAct,
    Boolean isAM
  ) {
    if (settings == null || String.isBlank(profileName)) {
      return zeroResult();
    }

    Decimal rateMultiplier = CommissionSchemeLookupService.getCommissionRate(
      settings.Commission_Schemes__r,
      revenueAchPercent,
      profileName,
      isAM
    );
    Decimal ratePct = calcMultiplierToPercentField(rateMultiplier);
    if (rateMultiplier == 0) {
      return new ChannelCommissionResult(0, ratePct, 0);
    }

    Boolean visitsMet = CommissionSchemeLookupService.visitsAchievedMet(
      visitsAchPercent,
      companyName,
      cache.companyVisitsThresholdRatio
    );
    Decimal growthMultiplier = CommissionSchemeLookupService.getGrowthRate(
      settings.Growth_Rate_Schemes__r,
      revenueAchPercent,
      visitsMet,
      isAM
    );
    Decimal growthPct = calcMultiplierToPercentField(growthMultiplier);

    return new ChannelCommissionResult(
      rateMultiplier * growthMultiplier * nvl(revenueAct),
      ratePct,
      growthPct
    );
  }

  /**
   * Stores calc multipliers on Percent fields for literal UI display
   * (0.0028 -> 0.28%, 1.10 -> 110%).
   */
  @TestVisible
  private static Decimal calcMultiplierToPercentField(Decimal multiplier) {
    if (multiplier == null) {
      return 0;
    }
    return multiplier * 100;
  }

  private static ChannelCommissionResult zeroResult() {
    return new ChannelCommissionResult(0, 0, 0);
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}