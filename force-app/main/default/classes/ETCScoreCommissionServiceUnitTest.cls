@IsTest
private class ETCScoreCommissionServiceUnitTest {

  private static CommissionSchemeLookupService.SettingsCache buildCache() {
    CommissionSchemeLookupService.SettingsCache cache =
      new CommissionSchemeLookupService.SettingsCache();
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);
    cache.companyVisitsThresholdRatio.put('Al Borg', 1.0);
    cache.companyVisitsThresholdRatio.put('Borgscan', 1.0);
    return cache;
  }

  private static Employee_Time_Card__c buildAchievements() {
    return new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 95,
      Al_Borg_Corp_Revenue_Ach__c = 95,
      Al_Borg_Scan_Corp_Revenue_Ach__c = 95,
      Al_Mokhtabar_Corp_Visits_Ach__c = 100,
      Al_Borg_Corp_Visits_Ach__c = 100,
      Al_Borg_Scan_Corp_Visits_Ach__c = 100,
      Al_Mokhtabar_Walk_in_Revenue_Target__c = 1,
      Al_Borg_Walk_in_Revenue_Target__c = 1,
      Al_Borg_Scan_Walk_in_Revenue_Target__c = 1
    );
  }

  @IsTest
  static void applyScores_usesFieldAchievementsAndEligibility() {
    CommissionSchemeLookupService.SettingsCache cache = buildCache();
    Employee_Time_Card__c idh = buildAchievements();
    Employee_Time_Card__c alBorg = buildAchievements();
    Employee_Time_Card__c borgscan = buildAchievements();

    ETCScoreCommissionService.applyScoreCommissionFields(
      idh,
      'Standard User',
      'IDH',
      'PM-Lab&Scan',
      cache
    );
    ETCScoreCommissionService.applyScoreCommissionFields(
      alBorg,
      'Standard User',
      'Al Borg',
      'PM-Lab',
      cache
    );
    ETCScoreCommissionService.applyScoreCommissionFields(
      borgscan,
      'Standard User',
      'Borgscan',
      'Borg Scan',
      cache
    );

    Assert.areEqual(9, idh.Walk_In_Score__c);
    Assert.areEqual(9, idh.Corporate_Score__c);
    Assert.areEqual(3, alBorg.Walk_In_Score__c);
    Assert.areEqual(3, alBorg.Corporate_Score__c);
    Assert.areEqual(3, borgscan.Walk_In_Score__c);
    Assert.areEqual(3, borgscan.Corporate_Score__c);
  }

  @IsTest
  static void scoreCalculation_handlesSkipAndNullPaths() {
    CommissionSchemeLookupService.SettingsCache cache = buildCache();
    Employee_Time_Card__c skipped = buildAchievements();
    skipped.Salary_This_Month__c = 1000;
    skipped.Total_Walk_in_Commission__c = 800;
    skipped.Total_Corporate_Commission__c = 500;

    ETCScoreCommissionService.applyScoreCommissionFields(skipped, cache);
    ETCScoreCommissionService.applyScoreCommissionFields(null, cache);

    Assert.areEqual(0, skipped.Walk_In_Score__c);
    Assert.areEqual(0, skipped.Corporate_Score__c);
    Assert.isTrue(ETCScoreCommissionService.shouldSkipScoreCalculation(skipped));
    Assert.isFalse(ETCScoreCommissionService.shouldSkipScoreCalculation(null));
    Assert.areEqual(
      0,
      ETCScoreCommissionService.calculateWalkInScore(skipped, 'Al Mokhtabar', cache)
    );
    Assert.areEqual(
      0,
      ETCScoreCommissionService.calculateCorporateScore(skipped, 'Al Mokhtabar', cache)
    );
  }

  @IsTest
  static void helperRules_coverBrandAndThresholdBranches() {
    Employee_Time_Card__c etc = buildAchievements();
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    Assert.isTrue(ETCScoreCommissionService.brandHasTargets(etc, 'Al Mokhtabar'));
    Assert.isTrue(ETCScoreCommissionService.brandHasTargets(etc, 'Al Borg'));
    Assert.isTrue(ETCScoreCommissionService.brandHasTargets(etc, 'Borgscan'));
    Assert.isFalse(ETCScoreCommissionService.brandHasTargets(etc, 'Unknown'));
    Assert.isFalse(ETCScoreCommissionService.brandHasTargets(null, 'Al Borg'));
    Assert.isTrue(
      ETCScoreCommissionService.isScoreEligibleForBrand(etc, null, null, 'Al Borg')
    );
    Assert.isTrue(
      ETCScoreCommissionService.isScoreEligibleForBrand(
        etc,
        'Al Borg',
        'PM-Lab&Scan',
        'Borgscan'
      )
    );
    Assert.isFalse(
      ETCScoreCommissionService.isScoreEligibleForBrand(
        etc,
        'Al Mokhtabar',
        'PM-Lab',
        'Al Borg'
      )
    );
    Assert.isTrue(ETCScoreCommissionService.businessSegmentIncludesBorgScan('Borg Scan'));
    Assert.isTrue(ETCScoreCommissionService.businessSegmentIncludesBorgScan('PM-Lab&Scan'));
    Assert.isFalse(ETCScoreCommissionService.businessSegmentIncludesBorgScan(null));
    Assert.areEqual(2, ETCScoreCommissionService.revenueScore(90));
    Assert.areEqual(0, ETCScoreCommissionService.revenueScore(89.9));
    Assert.areEqual(1, ETCScoreCommissionService.visitScore(100, 'Al Borg', cache));
    Assert.areEqual(0, ETCScoreCommissionService.visitScore(99, 'Al Borg', cache));
    Assert.areEqual(0, ETCScoreCommissionService.scoreToSalaryCommission(2, 10000));
    Assert.areEqual(5000, ETCScoreCommissionService.scoreToSalaryCommission(4, 10000));
    Assert.areEqual(10000, ETCScoreCommissionService.scoreToSalaryCommission(6, 10000));
    Assert.areEqual(5000, ETCScoreCommissionService.applyCap(10000, 5000));
    Assert.areEqual(10000, ETCScoreCommissionService.applyCap(10000, null));
  }
}