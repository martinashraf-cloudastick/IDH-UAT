@IsTest
private class CommissionSchemeLookupServiceTest {

  private static final String ROLE = 'Standard User';

  @TestSetup
  static void seedSchemes() {
    Commission_Rate__c r90 = new Commission_Rate__c(Name = '90%', Rate__c = 90);
    Commission_Rate__c r95 = new Commission_Rate__c(Name = '95%', Rate__c = 95);
    insert new List<Commission_Rate__c>{ r90, r95 };

    Commission_Settings__c cs = new Commission_Settings__c(
      Name = 'PM-Lab-Test',
      Business__c = 'PM-Lab',
      Start_date__c = Date.today() - 10,
      End_date__c = Date.today() + 365
    );
    insert cs;

    insert new List<Commission_Scheme__c>{
      new Commission_Scheme__c(
        Commission_Settings__c = cs.Id,
        Role__c = ROLE,
        AMCommissionRate__c = 20,
        PMCommissionRate__c = 24,
        Commission_Rate__c = r90.Id
      ),
      new Commission_Scheme__c(
        Commission_Settings__c = cs.Id,
        Role__c = ROLE,
        AMCommissionRate__c = 22,
        PMCommissionRate__c = 28,
        Commission_Rate__c = r95.Id
      )
    };

    insert new List<Growth_Rate_Scheme__c>{
      new Growth_Rate_Scheme__c(
        Commission_Settings__c = cs.Id,
        CommissionRate__c = r90.Id,
        VisitsAchieved__c = 'No',
        AMGrowthPercentage__c = 40,
        PMGrowthPercentage__c = 50
      ),
      new Growth_Rate_Scheme__c(
        Commission_Settings__c = cs.Id,
        CommissionRate__c = r90.Id,
        VisitsAchieved__c = 'Yes',
        AMGrowthPercentage__c = 60,
        PMGrowthPercentage__c = 70
      ),
      new Growth_Rate_Scheme__c(
        Commission_Settings__c = cs.Id,
        CommissionRate__c = r90.Id,
        VisitsAchieved__c = 'N/A',
        AMGrowthPercentage__c = 80,
        PMGrowthPercentage__c = 90
      )
    };
  }

  @IsTest
  static void getCommissionRate_picksHighestQualifyingTier() {
    Commission_Settings__c cs = [
      SELECT
        Id,
        (
          SELECT Role__c, AMCommissionRate__c, PMCommissionRate__c, Commission_Rate__r.Rate__c
          FROM Commission_Schemes__r
        )
      FROM Commission_Settings__c
      WHERE Business__c = 'PM-Lab'
      LIMIT 1
    ];

    Test.startTest();
    Decimal pmRate = CommissionSchemeLookupService.getCommissionRate(
      cs.Commission_Schemes__r,
      91,
      ROLE,
      false
    );
    Decimal amRate = CommissionSchemeLookupService.getCommissionRate(
      cs.Commission_Schemes__r,
      91,
      ROLE,
      true
    );
    Test.stopTest();

    System.assertEquals(0.0024, pmRate);
    System.assertEquals(0.0020, amRate);
  }

  @IsTest
  static void getCommissionRate_roundsAchievementBeforeTierMatch() {
    List<Commission_Scheme__c> schemes = new List<Commission_Scheme__c>{
      new Commission_Scheme__c(
        Role__c = ROLE,
        AMCommissionRate__c = 0.5,
        Commission_Rate__r = new Commission_Rate__c(Rate__c = 90)
      )
    };

    Decimal amRate = CommissionSchemeLookupService.getCommissionRate(
      schemes,
      89.82107,
      ROLE,
      true
    );

    System.assertEquals(0.005, amRate);
  }

  @IsTest
  static void getCommissionRate_handlesOrgDecimalMultiplier() {
    List<Commission_Scheme__c> schemes = new List<Commission_Scheme__c>{
      new Commission_Scheme__c(
        Role__c = ROLE,
        PMCommissionRate__c = 0.24,
        Commission_Rate__r = new Commission_Rate__c(Rate__c = 90)
      )
    };

    Test.startTest();
    Decimal pmRate = CommissionSchemeLookupService.getCommissionRate(schemes, 91, ROLE, false);
    Test.stopTest();

    System.assertEquals(0.0024, pmRate);
  }

  @IsTest
  static void commissionSchemeToMultiplier_handlesBothStorageStyles() {
    System.assertEquals(0.0024, CommissionSchemeLookupService.commissionSchemeToMultiplier(0.24));
    System.assertEquals(0.0024, CommissionSchemeLookupService.commissionSchemeToMultiplier(24));
    System.assertEquals(0.0028, CommissionSchemeLookupService.commissionSchemeToMultiplier(28));
    System.assertEquals(0.0028, CommissionSchemeLookupService.commissionSchemeToMultiplier(0.28));
  }

  @IsTest
  static void schemePercentToMultiplier_handlesBothStorageStyles() {
    System.assertEquals(0.24, CommissionSchemeLookupService.schemePercentToMultiplier(0.24));
    System.assertEquals(0.24, CommissionSchemeLookupService.schemePercentToMultiplier(24));
    System.assertEquals(0.50, CommissionSchemeLookupService.schemePercentToMultiplier(50));
    System.assertEquals(1.00, CommissionSchemeLookupService.schemePercentToMultiplier(100));
  }

  @IsTest
  static void getGrowthRate_usesRevenueTierAndVisitsYesNoGate() {
    List<Growth_Rate_Scheme__c> schemes = new List<Growth_Rate_Scheme__c>{
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'No',
        PMGrowthPercentage__c = 50,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 90)
      ),
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'Yes',
        PMGrowthPercentage__c = 70,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 90)
      ),
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'N/A',
        PMGrowthPercentage__c = 90,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 95)
      )
    };

    Map<String, Decimal> thresholds = new Map<String, Decimal>{ 'Al Mokhtabar' => 1.0 };

    Test.startTest();
    Decimal growthNo = CommissionSchemeLookupService.getGrowthRate(schemes, 91, false, false);
    Decimal growthYes = CommissionSchemeLookupService.getGrowthRate(schemes, 91, true, false);
    Decimal growthBelowRevenueTier = CommissionSchemeLookupService.getGrowthRate(schemes, 85, false, false);
    Test.stopTest();

    System.assertEquals(false, CommissionSchemeLookupService.visitsAchievedMet(91, 'Al Mokhtabar', thresholds));
    System.assertEquals(0.50, growthNo);
    System.assertEquals(0.70, growthYes);
    System.assertEquals(0, growthBelowRevenueTier);
    System.assertEquals(
      0.90,
      CommissionSchemeLookupService.getGrowthRate(schemes, 96, false, false)
    );
  }

  @IsTest
  static void getGrowthRate_mostafaScenario_visitsNotMet_picksHighestNA() {
    List<Growth_Rate_Scheme__c> schemes = new List<Growth_Rate_Scheme__c>{
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'No',
        PMGrowthPercentage__c = 50,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 90)
      ),
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'N/A',
        PMGrowthPercentage__c = 100,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 95)
      ),
      new Growth_Rate_Scheme__c(
        VisitsAchieved__c = 'N/A',
        PMGrowthPercentage__c = 110,
        CommissionRate__r = new Commission_Rate__c(Rate__c = 100)
      )
    };

    Test.startTest();
    Decimal growth = CommissionSchemeLookupService.getGrowthRate(schemes, 100.34, false, false);
    Test.stopTest();

    System.assertEquals(1.10, growth);
  }

  @IsTest
  static void loadActiveSettings_indexesByBusinessSegment() {
    CommissionSchemeLookupService.resetCacheForTest();

    Test.startTest();
    CommissionSchemeLookupService.SettingsCache cache = CommissionSchemeLookupService.loadActiveSettings();
    Test.stopTest();

    System.assert(cache.commissionSettingsByBusiness.containsKey('PM-Lab'));
  }
}