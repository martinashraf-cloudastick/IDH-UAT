@IsTest
private class VisitPlanMagoServiceTest {

  @IsTest
  static void growthRatio_handlesZeroPrior() {
    System.assertEquals(null, VisitPlanMagoService.growthRatio(100, 0));
    System.assertEquals(2, VisitPlanMagoService.growthRatio(200, 100));
  }

  @IsTest
  static void computePriorityGrowth_usesWalkInForDrLead() {
    VisitPlanMagoService.MagoGrowth growth = new VisitPlanMagoService.MagoGrowth();
    growth.mokhtabarWalkInGrowth = 0.8;
    growth.mokhtabarCorporateGrowth = 1.5;
    Decimal priority = VisitPlanMagoService.computePriorityGrowth(
      growth,
      'Al Mokhtabar',
      'Dr Lead'
    );
    System.assertEquals(0.8, priority);
  }

  @IsTest
  static void pickAtrField_usesLegacyWhenSplitFieldsMissing() {
    System.assertEquals(
      'AlMokhtabar_Revenue__c',
      VisitPlanMagoService.pickLegacyAtrFieldForTest('AlMokhtabar_Revenue__c')
    );
  }

  @IsTest
  static void normalizeExtId_treatsZeroAsNull() {
    System.assertEquals(null, VisitPlanMagoService.normalizeExtId('0'));
    System.assertEquals('ABC123', VisitPlanMagoService.normalizeExtId(' ABC123 '));
  }

  @IsTest
  static void aggregateByExtIdRegionForReview_usesSchemaFieldResolution() {
    Set<String> keys = new Set<String>{ 'REVIEWKEY' };
    Map<String, VisitPlanMagoService.BrandRevenueTotals> totals =
      VisitPlanMagoService.aggregateByExtIdRegionForReview(keys, 2026, 8);
    System.assertEquals(1, totals.size());
    System.assert(totals.containsKey('REVIEWKEY'));
  }

  @IsTest
  static void formatMagoDisplay_formatsGrowthRatio() {
    System.assertEquals('80.0%', VisitPlanMagoService.formatMagoDisplay(0.8));
    System.assertEquals(null, VisitPlanMagoService.formatMagoDisplay(999999));
    System.assertEquals(null, VisitPlanMagoService.formatMagoDisplay(null));
  }

  @IsTest
  static void getRepCompanyForMago_readsRepCompany() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User rep = new User(
      Alias = ('mag' + token).left(8),
      Email = 'magocomp' + token + '@test.com',
      LastName = 'MagoRep',
      ProfileId = p.Id,
      UserName = 'magocomp' + token + '@test.com',
      External_Id__c = 'MAGOCOMP_' + token,
      Company__c = 'Al Mokhtabar',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    System.assertEquals('Al Mokhtabar', VisitPlanMagoService.getRepCompanyForMago(rep.Id));
  }
}
