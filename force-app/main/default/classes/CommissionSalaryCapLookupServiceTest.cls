@IsTest
private class CommissionSalaryCapLookupServiceTest {

  @IsTest
  static void getCapMonths_returnsConfiguredRole() {
    CommissionSalaryCapLookupService.resetCacheForTest();
    CommissionSalaryCapLookupService.putCapMonthsForTest('Territory Manager', 4);

    Test.startTest();
    Decimal months = CommissionSalaryCapLookupService.getCapMonths('Territory Manager');
    Decimal amount = CommissionSalaryCapLookupService.getCapAmount('Territory Manager', 10000);
    Test.stopTest();

    System.assertEquals(4, months);
    System.assertEquals(40000, amount);
  }

  @IsTest
  static void getCapAmount_returnsNullWhenSalaryMissing() {
    CommissionSalaryCapLookupService.resetCacheForTest();
    CommissionSalaryCapLookupService.putCapMonthsForTest('Sales Director', 1);

    System.assertEquals(null, CommissionSalaryCapLookupService.getCapAmount('Sales Director', null));
    System.assertEquals(null, CommissionSalaryCapLookupService.getCapAmount('Sales Director', 0));
  }
}