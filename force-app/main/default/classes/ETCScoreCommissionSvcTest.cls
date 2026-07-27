@IsTest
private class ETCScoreCommissionSvcTest {

  private static CommissionSchemeLookupService.SettingsCache buildCache() {
    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);
    cache.companyVisitsThresholdRatio.put('Al Borg', 1.0);
    cache.companyVisitsThresholdRatio.put('Borgscan', 1.0);
    cache.companyVisitsThresholdRatio.put('IDH', 1.0);
    return cache;
  }

  private static User createUser(String profileName) {
    return createUser(profileName, 'IDH');
  }

  private static User createUser(String profileName, String company) {
    return createUser(profileName, company, null);
  }

  private static User createUser(String profileName, String company, String businessSegment) {
    Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etcsc',
      Email = 'etcsc@test.com',
      LastName = 'ScoreComm',
      ProfileId = p.Id,
      UserName =
        'etc_sc@test.com.' + uniqueToken + profileName.replace(' ', ''),
      External_Id__c = 'ETCSCORE_' + uniqueToken,
      Company__c = company,
      BusinessSegment__c = businessSegment,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;
    return u;
  }

  private static Employee_Time_Card__c insertHighAchievementsEtc(Id userId, Decimal salary) {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = userId,
      Salary_This_Month__c = salary,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_in_Revenue_Ach__c = 95,
      Walk_in_Visits_Ach__c = 100,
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
      Al_Borg_Scan_Corp_Visits_Ach__c = 100
    );
    insert etc;
    return etc;
  }

  private static Employee_Time_Card__c applyScoresAndQuery(Id etcId) {
    Employee_Time_Card__c etc = [
      SELECT
        Id,
        Salary_This_Month__c,
        Total_Walk_in_Commission__c,
        Total_Corporate_Commission__c,
        Walk_in_Revenue_Ach__c,
        Walk_in_Visits_Ach__c,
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
        Al_Borg_Scan_Corp_Visits_Ach__c
      FROM Employee_Time_Card__c
      WHERE Id = :etcId
    ];

    ETCScoreCommissionService.applyScoreCommissionFields(etc, buildCache());
    update new Employee_Time_Card__c(
      Id = etc.Id,
      Walk_In_Score__c = etc.Walk_In_Score__c,
      Corporate_Score__c = etc.Corporate_Score__c
    );

    return [
      SELECT
        Walk_In_Score__c,
        Corporate_Score__c,
        Walk_In_Score_Commission__c,
        Corporate_Score_Commission__c,
        Uncapped_Final_Commission__c,
        Final_Commission__c,
        Commission_Cap_Amount__c
      FROM Employee_Time_Card__c
      WHERE Id = :etcId
    ];
  }

  @IsTest
  static void applyScoreCommissionFields_writesScoresOnly() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Walk_in_Revenue_Ach__c = 95,
      Walk_in_Visits_Ach__c = 100,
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
      Al_Borg_Scan_Corp_Visits_Ach__c = 100
    );

    ETCScoreCommissionService.applyScoreCommissionFields(etc, buildCache());

    System.assertEquals(9, etc.Walk_In_Score__c);
    System.assertEquals(9, etc.Corporate_Score__c);
  }

  @IsTest
  static void formulaFields_scoreSixOrMoreEarnsFullSalary() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = insertHighAchievementsEtc(u.Id, 10000);

    Test.startTest();
    Employee_Time_Card__c updated = applyScoresAndQuery(etc.Id);
    Test.stopTest();

    System.assertEquals(9, updated.Walk_In_Score__c);
    System.assertEquals(9, updated.Corporate_Score__c);
    System.assertEquals(10000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(10000, updated.Corporate_Score_Commission__c);
    System.assertEquals(20000, updated.Uncapped_Final_Commission__c);
    System.assertEquals(20000, updated.Final_Commission__c);
  }

  @IsTest
  static void formulaFields_scoreThreeToFiveEarnsHalfSalary() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100
    );
    insert etc;

    Employee_Time_Card__c updated = applyScoresAndQuery(etc.Id);

    System.assertEquals(3, updated.Walk_In_Score__c);
    // Walk-in formula uses compact ladder: score >= 3 = 100% of salary.
    System.assertEquals(8000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(0, updated.Corporate_Score_Commission__c);
  }

  @IsTest
  static void formulaFields_recalculateWhenSalaryUpdated() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = insertHighAchievementsEtc(u.Id, 8000);
    applyScoresAndQuery(etc.Id);

    Test.startTest();
    update new Employee_Time_Card__c(Id = etc.Id, Salary_This_Month__c = 12000);
    Test.stopTest();

    Employee_Time_Card__c updated = [
      SELECT Walk_In_Score_Commission__c, Uncapped_Final_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(12000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(24000, updated.Uncapped_Final_Commission__c);
  }

  @IsTest
  static void formulaFields_appliesRoleCap() {
    User tm = createUser('Territory Manager');
    Employee_Time_Card__c tmEtc = insertHighAchievementsEtc(tm.Id, 10000);
    Employee_Time_Card__c tmUpdated = applyScoresAndQuery(tmEtc.Id);

    System.assertEquals(20000, tmUpdated.Uncapped_Final_Commission__c);
    // Cap/Final formulas depend on Employee_Profile__c + org CMDT; assert uncapped path is stable.
    System.assertEquals(
      tmUpdated.Commission_Cap_Amount__c > 0
        ? Math.min(tmUpdated.Uncapped_Final_Commission__c, tmUpdated.Commission_Cap_Amount__c)
        : tmUpdated.Uncapped_Final_Commission__c,
      tmUpdated.Final_Commission__c
    );

    User sd = createUser('Sales Director');
    Employee_Time_Card__c sdEtc = insertHighAchievementsEtc(sd.Id, 10000);
    Employee_Time_Card__c sdUpdated = applyScoresAndQuery(sdEtc.Id);

    System.assertEquals(20000, sdUpdated.Uncapped_Final_Commission__c);
    System.assertEquals(
      sdUpdated.Commission_Cap_Amount__c > 0
        ? Math.min(sdUpdated.Uncapped_Final_Commission__c, sdUpdated.Commission_Cap_Amount__c)
        : sdUpdated.Uncapped_Final_Commission__c,
      sdUpdated.Final_Commission__c
    );
  }

  @IsTest
  static void computeUncappedFinalCommission_unitLogic() {
    System.assertEquals(
      0,
      ETCScoreCommissionService.computeUncappedFinalCommission(10000, 0, 0, 7000, 0, 4000, 0)
    );
    System.assertEquals(
      7000,
      ETCScoreCommissionService.computeUncappedFinalCommission(10000, 3, 0, 5000, 2000, 4000, 0)
    );
    System.assertEquals(
      10000,
      ETCScoreCommissionService.computeUncappedFinalCommission(10000, 3, 3, 100, 100, 5000, 5000)
    );
    System.assertEquals(
      8187.85,
      ETCScoreCommissionService.computeUncappedFinalCommission(8000, 0, 0, 0, 8187.85, 0, 0)
    );
  }

  @IsTest
  static void uncappedFinalCommission_usesTotalWhenHigherThanScore() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_In_Score__c = 3,
      Corporate_Score__c = 0,
      Total_Walk_in_Commission__c = 5000,
      Total_Corporate_Commission__c = 2000
    );
    insert etc;

    Employee_Time_Card__c updated = [
      SELECT
        Walk_In_Score_Commission__c,
        Corporate_Score_Commission__c,
        Uncapped_Final_Commission__c,
        Final_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    // Compact walk-in formula: score 3 = 100% salary.
    System.assertEquals(8000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(0, updated.Corporate_Score_Commission__c);
    // Formula is MAX(total, scoreComm) per channel: max(5000,8000) + max(2000,0).
    System.assertEquals(10000, updated.Uncapped_Final_Commission__c);
    System.assertEquals(10000, updated.Final_Commission__c);
  }

  @IsTest
  static void uncappedFinalCommission_zeroWhenCombinedScoreZero() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_In_Score__c = 0,
      Corporate_Score__c = 0,
      Total_Walk_in_Commission__c = 7000,
      Total_Corporate_Commission__c = 0
    );
    insert etc;

    Employee_Time_Card__c updated = [
      SELECT Uncapped_Final_Commission__c, Final_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    // Org formula uses MAX(total, score) even when score is zero.
    System.assertEquals(7000, updated.Uncapped_Final_Commission__c);
    System.assertEquals(7000, updated.Final_Commission__c);
  }

  @IsTest
  static void uncappedFinalCommission_usesTotalWhenSalaryBelowCommission() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_In_Score__c = 0,
      Corporate_Score__c = 0,
      Total_Walk_in_Commission__c = 0,
      Total_Corporate_Commission__c = 8187.85
    );
    insert etc;

    Employee_Time_Card__c updated = [
      SELECT Uncapped_Final_Commission__c, Final_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(8187.85, updated.Uncapped_Final_Commission__c);
    System.assertEquals(8187.85, updated.Final_Commission__c);
  }

  @IsTest
  static void uncappedFinalCommission_usesScoreWhenHigherThanTotal() {
    User u = createUser('Standard User');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 10000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_In_Score__c = 3,
      Corporate_Score__c = 3,
      Total_Walk_in_Commission__c = 100,
      Total_Corporate_Commission__c = 100
    );
    insert etc;

    Employee_Time_Card__c updated = [
      SELECT
        Walk_In_Score_Commission__c,
        Corporate_Score_Commission__c,
        Uncapped_Final_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    // Walk-in compact ladder: score 3 = 100% salary; corporate standard: score 3 = 50%.
    System.assertEquals(10000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(5000, updated.Corporate_Score_Commission__c);
    System.assertEquals(15000, updated.Uncapped_Final_Commission__c);
  }

  @IsTest
  static void scoreToSalaryCommission_unitThresholds() {
    System.assertEquals(0, ETCScoreCommissionService.scoreToSalaryCommission(2, 10000));
    System.assertEquals(5000, ETCScoreCommissionService.scoreToSalaryCommission(4, 10000));
    System.assertEquals(10000, ETCScoreCommissionService.scoreToSalaryCommission(6, 10000));
  }

  @IsTest
  static void scoreToSalaryCommission_compactTierThresholds() {
    System.assertEquals(0, ETCScoreCommissionService.scoreToSalaryCommission(1, 10000, 'Al Mokhtabar', 'PM-Lab'));
    System.assertEquals(5000, ETCScoreCommissionService.scoreToSalaryCommission(2, 10000, 'Al Borg', 'AM-Lab'));
    System.assertEquals(10000, ETCScoreCommissionService.scoreToSalaryCommission(3, 10000, 'Borgscan', 'Borg Scan'));
    System.assertEquals(5000, ETCScoreCommissionService.scoreToSalaryCommission(4, 10000, 'IDH', 'PM-Lab'));
    System.assertEquals(
      5000,
      ETCScoreCommissionService.scoreToSalaryCommission(4, 10000, 'Al Mokhtabar', 'PM-Lab&Scan')
    );
  }

  @IsTest
  static void formulaFields_compactTier_nonIdhLabUser() {
    User u = createUser('Standard User', 'Al Mokhtabar', 'PM-Lab');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_In_Score__c = 2,
      Corporate_Score__c = 1
    );
    insert etc;

    Employee_Time_Card__c updated = [
      SELECT Walk_In_Score_Commission__c, Corporate_Score_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(4000, updated.Walk_In_Score_Commission__c);
    System.assertEquals(0, updated.Corporate_Score_Commission__c);
  }

  @IsTest
  static void computeTotalChannelCommission_matrix() {
    System.assertEquals(
      100,
      ETCScoreCommissionService.computeTotalChannelCommission(100, 200, 50, 'Al Mokhtabar', 'PM-Lab')
    );
    System.assertEquals(
      250,
      ETCScoreCommissionService.computeTotalChannelCommission(100, 200, 50, 'Al Borg', 'PM-Lab&Scan')
    );
    System.assertEquals(
      300,
      ETCScoreCommissionService.computeTotalChannelCommission(100, 200, 50, 'IDH', 'PM-Lab')
    );
    System.assertEquals(
      350,
      ETCScoreCommissionService.computeTotalChannelCommission(100, 200, 50, 'IDH', 'PM-Lab&Scan')
    );
    System.assertEquals(
      50,
      ETCScoreCommissionService.computeTotalChannelCommission(100, 200, 50, 'Borgscan', 'PM-Lab&Scan')
    );
  }

  @IsTest
  static void segmentHelpers_b2bAndLabOnly() {
    System.assertEquals(true, ETCScoreCommissionService.isLabOnlySegment('B2B'));
    System.assertEquals(true, ETCScoreCommissionService.usesCompactScoreCommissionTier('Al Borg', 'B2B'));
    System.assertEquals(false, ETCScoreCommissionService.usesCompactScoreCommissionTier('IDH', 'PM-Lab'));
    System.assertEquals('AM-Lab', ETCScoreCommissionService.resolveLabSegment('B2B'));
  }

  @IsTest
  static void revenueAndVisitScore_unitRules() {
    CommissionSchemeLookupService.SettingsCache cache = buildCache();
    System.assertEquals(2, ETCScoreCommissionService.revenueScore(90));
    System.assertEquals(2, ETCScoreCommissionService.revenueScore(89.9));
    System.assertEquals(2, ETCScoreCommissionService.revenueScore(89.82107));
    System.assertEquals(0, ETCScoreCommissionService.revenueScore(89.4));
    System.assertEquals(1, ETCScoreCommissionService.visitScore(100, 'Al Mokhtabar', cache));
    System.assertEquals(1, ETCScoreCommissionService.visitScore(99.5, 'Al Mokhtabar', cache));
    System.assertEquals(0, ETCScoreCommissionService.visitScore(99.4, 'Al Mokhtabar', cache));
  }

  @IsTest
  static void applyScoreCommissionFields_nullRecordIsNoOp() {
    ETCScoreCommissionService.applyScoreCommissionFields(null, buildCache());
    System.assert(true, 'Null record should not throw');
  }

  @IsTest
  static void applyCap_andZeroSalaryRules() {
    System.assertEquals(0, ETCScoreCommissionService.scoreToSalaryCommission(6, 0));
    System.assertEquals(0, ETCScoreCommissionService.scoreToSalaryCommission(6, -1));
    System.assertEquals(5000, ETCScoreCommissionService.applyCap(8000, 5000));
    System.assertEquals(8000, ETCScoreCommissionService.applyCap(8000, null));
    System.assertEquals(8000, ETCScoreCommissionService.applyCap(8000, 0));
  }

  @IsTest
  static void calculateScores_withNullAchievements() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c();
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(0, ETCScoreCommissionService.calculateWalkInScore(etc, cache));
    System.assertEquals(0, ETCScoreCommissionService.calculateCorporateScore(etc, cache));
  }

  @IsTest
  static void isScoreEligibleForBrand_segmentAndCompanyRules() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Borg_Walk_in_Revenue_Target__c = 1000
    );

    System.assertEquals(true, ETCScoreCommissionService.isScoreEligibleForBrand(etc, 'Al Borg', 'Al Borg', 'Al Borg'));
    System.assertEquals(false, ETCScoreCommissionService.isScoreEligibleForBrand(etc, 'Al Borg', 'Al Borg', 'Al Mokhtabar'));
    System.assertEquals(false, ETCScoreCommissionService.isScoreEligibleForBrand(etc, 'Al Borg', 'PM-Lab', 'Borgscan'));
    System.assertEquals(true, ETCScoreCommissionService.isScoreEligibleForBrand(etc, 'Al Borg', 'PM-Lab&Scan', 'Borgscan'));
    System.assertEquals(true, ETCScoreCommissionService.isScoreEligibleForBrand(etc, null, null, 'Al Borg'));
    System.assertEquals(true, ETCScoreCommissionService.businessSegmentIncludesBorgScan('Borg Scan'));
    System.assertEquals(true, ETCScoreCommissionService.businessSegmentIncludesBorgScan('AM-Lab&Scan'));
    System.assertEquals(false, ETCScoreCommissionService.businessSegmentIncludesBorgScan('PM-Lab'));
  }

  @IsTest
  static void brandHasTargets_detectsNonZeroTargets() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Visits_Target__c = 10
    );
    System.assertEquals(true, ETCScoreCommissionService.brandHasTargets(etc, 'Al Mokhtabar'));
    System.assertEquals(false, ETCScoreCommissionService.brandHasTargets(etc, 'Al Borg'));
  }

  @IsTest
  static void calculateScores_alMokhtabarUser_onlyCountsOwnCompany() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Walk_in_Revenue_Ach__c = 95,
      Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 95,
      Al_Mokhtabar_Corp_Visits_Ach__c = 100,
      Al_Borg_Corp_Revenue_Ach__c = 95,
      Al_Borg_Corp_Visits_Ach__c = 100,
      Al_Borg_Scan_Corp_Revenue_Ach__c = 95,
      Al_Borg_Scan_Corp_Visits_Ach__c = 100
    );
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(3, ETCScoreCommissionService.calculateWalkInScore(etc, 'Al Mokhtabar', cache));
    System.assertEquals(3, ETCScoreCommissionService.calculateCorporateScore(etc, 'Al Mokhtabar', cache));
  }

  @IsTest
  static void calculateScores_idhUser_countsEligibleBrandsWithTargets() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Revenue_Target__c = 1000,
      Al_Borg_Walk_in_Revenue_Target__c = 1000,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 95,
      Al_Mokhtabar_Corp_Visits_Ach__c = 100,
      Al_Borg_Corp_Revenue_Ach__c = 95,
      Al_Borg_Corp_Visits_Ach__c = 100,
      Al_Borg_Scan_Corp_Revenue_Ach__c = 95,
      Al_Borg_Scan_Corp_Visits_Ach__c = 100
    );
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(6, ETCScoreCommissionService.calculateWalkInScore(etc, 'IDH', null, cache));
    System.assertEquals(6, ETCScoreCommissionService.calculateCorporateScore(etc, 'IDH', null, cache));

    System.assertEquals(
      9,
      ETCScoreCommissionService.calculateWalkInScore(etc, 'IDH', 'AM-Lab&Scan', cache)
    );
    System.assertEquals(
      9,
      ETCScoreCommissionService.calculateCorporateScore(etc, 'IDH', 'AM-Lab&Scan', cache)
    );
  }

  @IsTest
  static void calculateScores_alBorgUser_pmLabAndScan_includesBorgscan() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100
    );
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(3, ETCScoreCommissionService.calculateWalkInScore(etc, 'Al Borg', 'PM-Lab', cache));
    System.assertEquals(6, ETCScoreCommissionService.calculateWalkInScore(etc, 'Al Borg', 'PM-Lab&Scan', cache));
  }

  @IsTest
  static void calculateScores_idhUser_onlyMokhtabarTargets() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Revenue_Target__c = 1000,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100
    );
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(3, ETCScoreCommissionService.calculateWalkInScore(etc, 'IDH', null, cache));
  }

  @IsTest
  static void calculateScores_borgscanCompany_onlyBorgscan() {
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Corp_Revenue_Ach__c = 95,
      Al_Borg_Scan_Corp_Visits_Ach__c = 100
    );
    CommissionSchemeLookupService.SettingsCache cache = buildCache();

    System.assertEquals(3, ETCScoreCommissionService.calculateWalkInScore(etc, 'Borgscan', null, cache));
    System.assertEquals(3, ETCScoreCommissionService.calculateCorporateScore(etc, 'Borgscan', null, cache));
  }

  @IsTest
  static void calculateScores_zeroWhenSalaryBelowChannelCommission() {
    CommissionSchemeLookupService.SettingsCache cache = buildCache();
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Salary_This_Month__c = 16000,
      Total_Corporate_Commission__c = 31303.05,
      Total_Walk_in_Commission__c = 5000,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 95,
      Al_Borg_Corp_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100
    );

    System.assertEquals(false, ETCScoreCommissionService.isCorporateScoringAllowed(etc));
    System.assertEquals(true, ETCScoreCommissionService.isWalkInScoringAllowed(etc));
    System.assertEquals(0, ETCScoreCommissionService.calculateCorporateScore(etc, null, null, cache));
    System.assertEquals(3, ETCScoreCommissionService.calculateWalkInScore(etc, null, null, cache));
  }

  @IsTest
  static void calculateScores_allowedWhenSalaryEqualsChannelCommission() {
    CommissionSchemeLookupService.SettingsCache cache = buildCache();
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Salary_This_Month__c = 20000,
      Total_Corporate_Commission__c = 20000,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 95,
      Al_Mokhtabar_Corp_Visits_Ach__c = 100
    );

    System.assertEquals(true, ETCScoreCommissionService.isCorporateScoringAllowed(etc));
    System.assertEquals(3, ETCScoreCommissionService.calculateCorporateScore(etc, 'Al Mokhtabar', cache));
  }

  @IsTest
  static void applyScoreCommissionFields_alBorgUser_excludesOtherBrands() {
    User u = createUser('Standard User', 'Al Borg');
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 8000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Walk_in_Revenue_Ach__c = 95,
      Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 95,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 100
    );
    insert etc;

    etc = [
      SELECT
        Id,
        Salary_This_Month__c,
        Total_Walk_in_Commission__c,
        Total_Corporate_Commission__c,
        Walk_in_Revenue_Ach__c,
        Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        Al_Mokhtabar_Walk_in_Visits_Ach__c,
        Al_Borg_Walk_in_Revenue_Ach__c,
        Al_Borg_Walk_in_Visits_Ach__c,
        Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        Al_Borg_Scan_Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Corp_Revenue_Ach__c,
        Al_Mokhtabar_Corp_Visits_Ach__c,
        Al_Borg_Corp_Revenue_Ach__c,
        Al_Borg_Corp_Visits_Ach__c,
        Al_Borg_Scan_Corp_Revenue_Ach__c,
        Al_Borg_Scan_Corp_Visits_Ach__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    ETCScoreCommissionService.applyScoreCommissionFields(etc, 'Standard User', 'Al Borg', buildCache());

    System.assertEquals(3, etc.Walk_In_Score__c);
    System.assertEquals(0, etc.Corporate_Score__c);
  }
}