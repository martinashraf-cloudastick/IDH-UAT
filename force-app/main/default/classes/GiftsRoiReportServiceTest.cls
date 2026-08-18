@IsTest(SeeAllData=false)
private class GiftsRoiReportServiceTest {
  @TestSetup
  static void setup() {
    TestDataFactory.createCustomSettings(false);

    Account acc = new Account(Name = 'Gift ROI Account');
    insert acc;

    Date selected = Date.today().toStartOfMonth();
    Datetime visitDt = Datetime.newInstance(selected.addDays(5), Time.newInstance(10, 0, 0, 0));

    Id runningUserId = UserInfo.getUserId();
    Visit__c visit = new Visit__c(
      Account__c = acc.Id,
      OwnerId = runningUserId,
      Assigned_To__c = runningUserId,
      Visit_Date__c = visitDt,
      Gift_Type__c = 'Voucher',
      Voucher_Name__c = 'Amazon',
      total_voucher_value_of_Voucher__c = 1500,
      Activity_Type__c = 'None'
    );
    insert visit;

    Account_Activity__c activity = new Account_Activity__c(
      Account__c = acc.Id,
      OwnerId = runningUserId,
      Activity_Date__c = selected.addDays(6),
      Activity_Type__c = 'EDC',
      Gift_Type__c = 'Giveaway',
      Gift_Status__c = 'Delivered'
    );
    insert activity;

    List<AccountTargetRevenue__c> atrRows = new List<AccountTargetRevenue__c>();
    for (Integer offset = -3; offset <= 3; offset++) {
      Date m = selected.addMonths(offset);
      atrRows.add(
        new AccountTargetRevenue__c(
          Account__c = acc.Id,
          Type__c = 'Month',
          Year__c = m.year(),
          Month__c = m.month(),
          Walkin_Revenue__c = 1000 + (offset * 100),
          Corporate_Revenue__c = 500
        )
      );
    }
    Date ly = selected.addMonths(1).addYears(-1);
    for (Integer i = 0; i < 3; i++) {
      Date m = ly.addMonths(i);
      atrRows.add(
        new AccountTargetRevenue__c(
          Account__c = acc.Id,
          Type__c = 'Month',
          Year__c = m.year(),
          Month__c = m.month(),
          Walkin_Revenue__c = 800,
          Corporate_Revenue__c = 200
        )
      );
    }
    insert atrRows;
  }

  @IsTest
  static void getFilterOptions_returnsDefaults() {
    Test.startTest();
    GiftsRoiReportController.FilterOptionsResult opts = GiftsRoiReportController.getFilterOptions();
    Test.stopTest();

    Assert.isNotNull(opts);
    Assert.isFalse(opts.monthOptions.isEmpty());
    Assert.areEqual(8, opts.categoryOptions.size());
    Assert.isNotNull(opts.defaultMonthValue);
  }

  @IsTest
  static void getCascadeOptions_voucherShowsBands() {
    Test.startTest();
    GiftsRoiReportController.CascadeOptionsResult cascade =
      GiftsRoiReportController.getCascadeOptions('VOUCHER');
    GiftsRoiReportController.CascadeOptionsResult giveaway =
      GiftsRoiReportController.getCascadeOptions('GIVEAWAY');
    Test.stopTest();

    Assert.isTrue(cascade.showVoucherName);
    Assert.isTrue(cascade.showValueBand);
    Assert.areEqual(4, cascade.voucherNameOptions.size());
    Assert.areEqual(4, cascade.valueBandOptions.size());
    Assert.isFalse(giveaway.showVoucherName);
  }

  @IsTest
  static void getReport_voucherComputesKpis() {
    Date selected = Date.today().toStartOfMonth();
    String monthValue =
      String.valueOf(selected.year()) +
      '-' +
      (selected.month() < 10 ? '0' : '') +
      String.valueOf(selected.month());

    GiftsRoiReportController.ReportRequest req = new GiftsRoiReportController.ReportRequest();
    req.monthValue = monthValue;
    req.category = 'VOUCHER';
    req.voucherName = 'Amazon';
    req.valueBand = 'B_1000_2000';

    Test.startTest();
    GiftsRoiReportController.ReportResult result = GiftsRoiReportController.getReport(req);
    Test.stopTest();

    Assert.areEqual(1, result.accountCount);
    Assert.areEqual(1500, result.cost);
    Assert.isNotNull(result.avgRevenueBefore);
    Assert.isNotNull(result.avgRevenueAfter);
    Assert.isFalse(result.chartPoints.isEmpty());
  }

  @IsTest
  static void getReport_giveawayCostIsZero() {
    Date selected = Date.today().toStartOfMonth();
    String monthValue =
      String.valueOf(selected.year()) +
      '-' +
      (selected.month() < 10 ? '0' : '') +
      String.valueOf(selected.month());

    GiftsRoiReportController.ReportRequest req = new GiftsRoiReportController.ReportRequest();
    req.monthValue = monthValue;
    req.category = 'GIVEAWAY';

    Test.startTest();
    GiftsRoiReportController.ReportResult result = GiftsRoiReportController.getReport(req);
    Test.stopTest();

    Assert.areEqual(1, result.accountCount);
    Assert.areEqual(0, result.cost);
  }

  @IsTest
  static void searchAccounts_returnsNameMatch() {
    Account acc = new Account(Name = 'Test Search Account Alpha');
    insert acc;

    Test.startTest();
    List<GiftsRoiReportController.FilterOption> results =
      GiftsRoiReportController.searchAccounts('Search Account');
    Test.stopTest();

    Assert.isFalse(results.isEmpty());
    Assert.areEqual(acc.Id, results[0].value);
  }

  @IsTest
  static void searchAccounts_shortTermReturnsEmpty() {
    Test.startTest();
    List<GiftsRoiReportController.FilterOption> results =
      GiftsRoiReportController.searchAccounts('A');
    Test.stopTest();

    Assert.isTrue(results.isEmpty());
  }
}