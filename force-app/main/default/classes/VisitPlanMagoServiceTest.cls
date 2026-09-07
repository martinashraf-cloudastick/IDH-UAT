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
}
