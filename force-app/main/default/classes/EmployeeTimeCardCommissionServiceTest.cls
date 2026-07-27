@IsTest
private class EmployeeTimeCardCommissionServiceTest {

  private static final String ROLE = 'Standard User';

  @TestSetup
  static void seedSchemes() {
    Commission_Rate__c r90 = new Commission_Rate__c(Name = '90%', Rate__c = 90);
    insert r90;

    Commission_Settings__c cs = new Commission_Settings__c(
      Name = 'PM-Lab-ETC',
      Business__c = 'PM-Lab',
      Start_date__c = Date.today() - 10,
      End_date__c = Date.today() + 365
    );
    insert cs;

    insert new Commission_Scheme__c(
      Commission_Settings__c = cs.Id,
      Role__c = ROLE,
      AMCommissionRate__c = 20,
      PMCommissionRate__c = 24,
      Commission_Rate__c = r90.Id
    );

    insert new Growth_Rate_Scheme__c(
      Commission_Settings__c = cs.Id,
      CommissionRate__c = r90.Id,
      VisitsAchieved__c = 'No',
      AMGrowthPercentage__c = 40,
      PMGrowthPercentage__c = 50
    );
  }

  @IsTest
  static void applyCommissionFields_calculatesWalkInExample() {
    Profile p = [SELECT Id, Name FROM Profile WHERE Name = :ROLE LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etccom',
      Email = 'etccom@test.com',
      LastName = 'CommTest',
      ProfileId = p.Id,
      UserName = 'etc_comm@test.com.' + uniqueToken,
      External_Id__c = 'ETCCOMM_' + uniqueToken,
      Company__c = 'IDH',
      BusinessSegment__c = 'PM-Lab',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
    );
    insert etc;

    Commission_Settings__c cs = [
      SELECT
        Id,
        Business__c,
        (
          SELECT Role__c, AMCommissionRate__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        ),
        (
          SELECT AMGrowthPercentage__c, PMGrowthPercentage__c, VisitsAchieved__c, CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);

    Employee_Time_Card__c updateRec = new Employee_Time_Card__c(
      Id = etc.Id,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 91,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 91,
      Al_Mokhtabar_Walk_in_Revenue__c = 10000
    );

    Test.startTest();
    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'IDH',
      cache
    );
    update updateRec;
    Test.stopTest();

    Employee_Time_Card__c updated = [
      SELECT
        Al_Mokhtabar_Walk_in_Commission__c,
        Al_Mokhtabar_WI_Comm_Rate__c,
        Al_Mokhtabar_WI_Growth_Rate__c,
        Total_Walk_in_Commission__c,
        Commission_Last_Updated__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(12, updated.Al_Mokhtabar_Walk_in_Commission__c);
    System.assertEquals(0.24, updated.Al_Mokhtabar_WI_Comm_Rate__c);
    System.assertEquals(50, updated.Al_Mokhtabar_WI_Growth_Rate__c);
    System.assertEquals(12, updated.Total_Walk_in_Commission__c);
    System.assertNotEquals(null, updated.Commission_Last_Updated__c);
  }

  @IsTest
  static void applyAchievementsToTimeCard_writesZeroCommissionWithoutSettings() {
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etczro',
      Email = 'etczro@test.com',
      LastName = 'ZeroComm',
      ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
      UserName = 'etc_zero@test.com.' + uniqueToken,
      External_Id__c = 'ETCCOMM_' + uniqueToken,
      Company__c = 'IDH',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
    );
    insert etc;

    EmployeeTimeCardTargetAutrAggregator.Result totals = new EmployeeTimeCardTargetAutrAggregator.Result();
    totals.ACT_AlMokhtabarWalkInRev = 10000;
    totals.TRG_AlMokhtabarWalkInRev = 10000;
    totals.ACT_AlMokhtabarWalkInVis = 10;
    totals.TRG_AlMokhtabarWalkInVis = 10;

    CommissionSchemeLookupService.resetCacheForTest();
    CommissionSchemeLookupService.SettingsCache emptyCache = new CommissionSchemeLookupService.SettingsCache();

    Test.startTest();
    EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(etc.Id, totals, emptyCache);
    Test.stopTest();

    Employee_Time_Card__c updated = [
      SELECT Al_Mokhtabar_Walk_in_Commission__c, Total_Walk_in_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(0, updated.Al_Mokhtabar_Walk_in_Commission__c);
    System.assertEquals(0, updated.Total_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_zeroWhenRevenueTierNotAchieved() {
    Profile p = [SELECT Id, Name FROM Profile WHERE Name = :ROLE LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etcnr',
      Email = 'etcnr@test.com',
      LastName = 'NoRevTier',
      ProfileId = p.Id,
      UserName = 'etc_norev@test.com.' + uniqueToken,
      External_Id__c = 'ETCCOMM_' + uniqueToken,
      Company__c = 'IDH',
      BusinessSegment__c = 'PM-Lab',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
    );
    insert etc;

    Commission_Settings__c cs = [
      SELECT
        Id,
        Business__c,
        (
          SELECT Role__c, AMCommissionRate__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        ),
        (
          SELECT AMGrowthPercentage__c, PMGrowthPercentage__c, VisitsAchieved__c, CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);

    Employee_Time_Card__c updateRec = new Employee_Time_Card__c(
      Id = etc.Id,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 85,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 100,
      Al_Mokhtabar_Walk_in_Revenue__c = 10000
    );

    Test.startTest();
    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'IDH',
      cache
    );
    update updateRec;
    Test.stopTest();

    Employee_Time_Card__c updated = [
      SELECT Al_Mokhtabar_Walk_in_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(0, updated.Al_Mokhtabar_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_roundsRevenueAchToQualifyForCorporateRate() {
    Profile p = [SELECT Id, Name FROM Profile WHERE Name = :ROLE LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etcrnd',
      Email = 'etcrnd@test.com',
      LastName = 'RoundAch',
      ProfileId = p.Id,
      UserName = 'etc_round@test.com.' + uniqueToken,
      External_Id__c = 'ETCCOMM_' + uniqueToken,
      Company__c = 'IDH',
      BusinessSegment__c = 'PM-Lab',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
    );
    insert etc;

    Commission_Scheme__c scheme = [
      SELECT Id
      FROM Commission_Scheme__c
      WHERE Role__c = :ROLE
      LIMIT 1
    ];
    scheme.AMCommissionRate__c = 0.5;
    update scheme;

    Commission_Settings__c cs = [
      SELECT
        Id,
        Business__c,
        (
          SELECT Role__c, AMCommissionRate__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        ),
        (
          SELECT AMGrowthPercentage__c, PMGrowthPercentage__c, VisitsAchieved__c, CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);

    Employee_Time_Card__c updateRec = new Employee_Time_Card__c(
      Id = etc.Id,
      Al_Mokhtabar_Corp_Revenue_Ach__c = 89.82107,
      Al_Mokhtabar_Corp_Visits_Ach__c = 79.73235,
      Al_Mokhtabar_Corp_Revenue__c = 6906543
    );

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'IDH',
      cache
    );
    update updateRec;

    Employee_Time_Card__c updated = [
      SELECT Al_Mokhtabar_Corp_Comm_Rate__c, Al_Mokhtabar_Corporate_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(0.5, updated.Al_Mokhtabar_Corp_Comm_Rate__c);
    System.assert(updated.Al_Mokhtabar_Corporate_Commission__c > 0);
  }

  @IsTest
  static void applyCommissionFields_mostafaScenario_picksNAGrowthAt100Tier() {
    Profile p = [SELECT Id, Name FROM Profile WHERE Name = :ROLE LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'etcmf',
      Email = 'etcmf@test.com',
      LastName = 'MostafaTest',
      ProfileId = p.Id,
      UserName = 'etc_mostafa@test.com.' + uniqueToken,
      External_Id__c = 'ETCCOMM_' + uniqueToken,
      Company__c = 'IDH',
      BusinessSegment__c = 'PM-Lab',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
    );
    insert etc;

    Commission_Settings__c cs = [
      SELECT Id
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    Commission_Rate__c r95 = new Commission_Rate__c(Name = '95%-MF', Rate__c = 95);
    Commission_Rate__c r100 = new Commission_Rate__c(Name = '100%-MF', Rate__c = 100);
    insert new List<Commission_Rate__c>{ r95, r100 };

    insert new Commission_Scheme__c(
      Commission_Settings__c = cs.Id,
      Role__c = ROLE,
      PMCommissionRate__c = 28,
      Commission_Rate__c = r100.Id
    );

    insert new List<Growth_Rate_Scheme__c>{
      new Growth_Rate_Scheme__c(
        Commission_Settings__c = cs.Id,
        CommissionRate__c = r95.Id,
        VisitsAchieved__c = 'N/A',
        PMGrowthPercentage__c = 100
      ),
      new Growth_Rate_Scheme__c(
        Commission_Settings__c = cs.Id,
        CommissionRate__c = r100.Id,
        VisitsAchieved__c = 'N/A',
        PMGrowthPercentage__c = 110
      )
    };

    cs = [
      SELECT
        Id,
        Business__c,
        (
          SELECT Role__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        ),
        (
          SELECT PMGrowthPercentage__c, VisitsAchieved__c, CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Id = :cs.Id
    ];

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);

    Employee_Time_Card__c updateRec = new Employee_Time_Card__c(
      Id = etc.Id,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = 100.34,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 90.24,
      Al_Mokhtabar_Walk_in_Revenue__c = 10000
    );

    Test.startTest();
    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'IDH',
      cache
    );
    update updateRec;
    Test.stopTest();

    Employee_Time_Card__c updated = [
      SELECT
        Al_Mokhtabar_WI_Comm_Rate__c,
        Al_Mokhtabar_WI_Growth_Rate__c,
        Al_Mokhtabar_Walk_in_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    System.assertEquals(0.28, updated.Al_Mokhtabar_WI_Comm_Rate__c);
    System.assertEquals(110, updated.Al_Mokhtabar_WI_Growth_Rate__c);
    System.assertEquals(30.8, updated.Al_Mokhtabar_Walk_in_Commission__c);
  }

  private static CommissionSchemeLookupService.SettingsCache buildCacheWithSchemes() {
    Commission_Settings__c cs = [
      SELECT
        Id,
        Business__c,
        (
          SELECT Role__c, AMCommissionRate__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        ),
        (
          SELECT AMGrowthPercentage__c, PMGrowthPercentage__c, VisitsAchieved__c, CommissionRate__r.Rate__c
          FROM Growth_Rate_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.commissionSettingsByBusiness.put(cs.Business__c, cs);
    cache.commissionSettingsByBusiness.put('PM-Lab&Scan', cs);
    cache.companyVisitsThresholdRatio.put('Al Mokhtabar', 1.0);
    cache.companyVisitsThresholdRatio.put('Al Borg', 1.0);
    cache.companyVisitsThresholdRatio.put('Borgscan', 1.0);
    return cache;
  }

  private static Employee_Time_Card__c buildCommissionUpdateRec(
    Decimal mokhAch,
    Decimal borgAch,
    Decimal scanAch,
    Decimal mokhRev,
    Decimal borgRev,
    Decimal scanRev
  ) {
    return new Employee_Time_Card__c(
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = mokhAch,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 91,
      Al_Mokhtabar_Walk_in_Revenue__c = mokhRev,
      Al_Borg_Walk_in_Revenue_Ach__c = borgAch,
      Al_Borg_Walk_in_Visits_Ach__c = 91,
      Al_Borg_Walk_in_Revenue__c = borgRev,
      Al_Borg_Scan_Walk_in_Revenue_Ach__c = scanAch,
      Al_Borg_Scan_Walk_in_Visits_Ach__c = 91,
      Al_Borg_Scan_Walk_in_Revenue__c = scanRev
    );
  }

  @IsTest
  static void applyCommissionFields_totalCommission_nonIdhMokhtabarLabOnly() {
    CommissionSchemeLookupService.SettingsCache cache = buildCacheWithSchemes();
    Employee_Time_Card__c updateRec = buildCommissionUpdateRec(91, 91, 91, 10000, 10000, 10000);

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'Al Mokhtabar',
      cache
    );

    System.assertEquals(12, updateRec.Al_Mokhtabar_Walk_in_Commission__c);
    System.assertEquals(12, updateRec.Total_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_totalCommission_nonIdhBorgLabAndScan() {
    CommissionSchemeLookupService.SettingsCache cache = buildCacheWithSchemes();
    Employee_Time_Card__c updateRec = buildCommissionUpdateRec(91, 91, 91, 10000, 10000, 10000);

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab&Scan',
      ROLE,
      'Al Borg',
      cache
    );

    System.assertEquals(24, updateRec.Total_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_totalCommission_idhLabOnly() {
    CommissionSchemeLookupService.SettingsCache cache = buildCacheWithSchemes();
    Employee_Time_Card__c updateRec = buildCommissionUpdateRec(91, 91, 91, 10000, 10000, 10000);

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab',
      ROLE,
      'IDH',
      cache
    );

    System.assertEquals(24, updateRec.Total_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_totalCommission_idhLabAndScan() {
    CommissionSchemeLookupService.SettingsCache cache = buildCacheWithSchemes();
    Employee_Time_Card__c updateRec = buildCommissionUpdateRec(91, 91, 91, 10000, 10000, 10000);

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab&Scan',
      ROLE,
      'IDH',
      cache
    );

    System.assertEquals(36, updateRec.Total_Walk_in_Commission__c);
  }

  @IsTest
  static void applyCommissionFields_totalCommission_borgscanNoDoubleCount() {
    CommissionSchemeLookupService.SettingsCache cache = buildCacheWithSchemes();
    Employee_Time_Card__c updateRec = buildCommissionUpdateRec(91, 91, 91, 10000, 10000, 10000);

    EmployeeTimeCardCommissionService.applyCommissionFields(
      updateRec,
      'PM-Lab&Scan',
      ROLE,
      'Borgscan',
      cache
    );

    System.assertEquals(12, updateRec.Total_Walk_in_Commission__c);
  }
}