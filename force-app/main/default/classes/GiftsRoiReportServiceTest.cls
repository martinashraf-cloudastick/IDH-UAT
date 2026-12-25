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
      Gift_Status__c = 'Delivered',
      Company__c = 'Al Mokhtabar'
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
  static void loadCompanyFilterOptions_readsActivityAndVisitCompany() {
    Test.startTest();
    List<GiftsRoiReportController.FilterOption> opts =
      GiftsRoiReportTeamQuery.loadCompanyFilterOptions();
    Test.stopTest();

    Assert.isFalse(opts.isEmpty());
    Assert.isTrue(
      opts[0].label <= opts[opts.size() - 1].label,
      'Company options should be sorted.'
    );
    Assert.isFalse(GiftsRoiReportRevenueFields.buildRevenueTypeOptions().isEmpty());
    Assert.isNotNull(GiftsRoiReportTeamQuery.loadBusinessSegmentFilterOptions());
    Account gifted = [SELECT Id FROM Account WHERE Name = 'Gift ROI Account' LIMIT 1];
    Assert.areEqual(
      1,
      GiftsRoiReportTeamQuery.loadAccountOptionsByIds(new Set<Id>{ gifted.Id }, 'Gift ROI').size()
    );
    Assert.isTrue(GiftsRoiReportTeamQuery.loadAccountOptionsByIds(new Set<Id>(), null).isEmpty());
    Assert.isFalse(GiftsRoiReportTeamQuery.loadAccountFilterOptions().isEmpty());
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
    req.revenueType = GiftsRoiReportRevenueFields.TYPE_ALL;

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
    req.revenueType = GiftsRoiReportRevenueFields.TYPE_WALK_IN;

    Test.startTest();
    GiftsRoiReportController.ReportResult result = GiftsRoiReportController.getReport(req);
    Test.stopTest();

    Assert.areEqual(1, result.accountCount);
    Assert.areEqual(0, result.cost);
  }

  @IsTest
  static void matchesBand_value2000UsesUpperBand() {
    Account acc = new Account(Name = 'Band Boundary ROI Account');
    insert acc;

    Date selected = Date.newInstance(2026, 6, 1);
    Datetime visitDt = Datetime.newInstance(selected.addDays(5), Time.newInstance(10, 0, 0, 0));
    insert new Visit__c(
      Account__c = acc.Id,
      OwnerId = UserInfo.getUserId(),
      Assigned_To__c = UserInfo.getUserId(),
      Visit_Date__c = visitDt,
      Gift_Type__c = 'Voucher',
      Voucher_Name__c = 'Amazon',
      total_voucher_value_of_Voucher__c = 2000,
      Activity_Type__c = 'None'
    );

    GiftsRoiReportController.ReportRequest req = new GiftsRoiReportController.ReportRequest();
    req.monthValue = '2026-06';
    req.category = 'VOUCHER';
    req.voucherName = 'Amazon';
    req.valueBand = 'B_2000_3000';

    Test.startTest();
    List<GiftsRoiReportController.FilterOption> options =
      GiftsRoiReportController.getAccountFilterOptions(req, 'Band Boundary');
    Test.stopTest();

    Assert.areEqual(1, options.size());
    Assert.areEqual(acc.Id, options[0].value);
  }

  @IsTest
  static void getAccountFilterOptions_searchWithinGiftPeriodAccounts() {
    Account gifted = [SELECT Id, Name FROM Account WHERE Name = 'Gift ROI Account' LIMIT 1];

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
    List<GiftsRoiReportController.FilterOption> options =
      GiftsRoiReportController.getAccountFilterOptions(req, 'Gift ROI');
    Test.stopTest();

    Assert.areEqual(1, options.size());
    Assert.areEqual(gifted.Id, options[0].value);
  }

  @IsTest
  static void getAccountFilterOptions_onlyGiftPeriodAccounts() {
    Account other = new Account(Name = 'Unrelated ROI Account');
    insert other;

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
    List<GiftsRoiReportController.FilterOption> options =
      GiftsRoiReportController.getAccountFilterOptions(req, null);
    Test.stopTest();

    Account gifted = [SELECT Id FROM Account WHERE Name = 'Gift ROI Account' LIMIT 1];
    Set<Id> ids = new Set<Id>();
    for (GiftsRoiReportController.FilterOption opt : options) {
      ids.add(opt.value);
    }
    Assert.isTrue(ids.contains(gifted.Id), 'Gifted account should appear for this gift type and month.');
    Assert.isFalse(ids.contains(other.Id), 'Unrelated accounts should not appear.');
  }

  @IsTest
  static void getReport_companyFilterUsesActivityCompanyNotOwner() {
    Date selected = Date.today().toStartOfMonth();
    String monthValue =
      String.valueOf(selected.year()) +
      '-' +
      (selected.month() < 10 ? '0' : '') +
      String.valueOf(selected.month());

    Account otherAcc = new Account(Name = 'Other Company Giveaway');
    insert otherAcc;
    insert new Account_Activity__c(
      Account__c = otherAcc.Id,
      OwnerId = UserInfo.getUserId(),
      Activity_Date__c = selected.addDays(7),
      Activity_Type__c = 'None',
      Gift_Type__c = 'Giveaway',
      Company__c = 'IDH'
    );

    GiftsRoiReportController.ReportRequest req = new GiftsRoiReportController.ReportRequest();
    req.monthValue = monthValue;
    req.category = 'GIVEAWAY';
    req.company = 'Al Mokhtabar';
    req.revenueType = GiftsRoiReportRevenueFields.TYPE_ALL;

    Test.startTest();
    GiftsRoiReportController.ReportResult result = GiftsRoiReportController.getReport(req);
    Test.stopTest();

    Assert.areEqual(1, result.accountCount, 'Only activities with matching Company__c should count.');
  }

  @IsTest
  static void getReport_rollsRevenueToCleanRegion() {
    Account gifted = [SELECT Id FROM Account WHERE Name = 'Gift ROI Account' LIMIT 1];
    gifted.AccountType__c = 'Dr Lead';
    gifted.External_Id__c = 'ROICLEAN_gift';
    update gifted;

    Account sibling = new Account(
      Name = 'Sibling ROI Account',
      AccountType__c = 'Dr Lead',
      External_Id__c = 'ROICLEAN_sib'
    );
    insert sibling;

    Date selected = Date.today().toStartOfMonth();
    List<AccountTargetRevenue__c> atrRows = new List<AccountTargetRevenue__c>();
    for (Integer offset = -3; offset <= -1; offset++) {
      Date m = selected.addMonths(offset);
      atrRows.add(
        new AccountTargetRevenue__c(
          Account__c = sibling.Id,
          Type__c = 'Month',
          Year__c = m.year(),
          Month__c = m.month(),
          Walkin_Revenue__c = 300,
          Corporate_Revenue__c = 0
        )
      );
    }
    insert atrRows;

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
    req.accountId = gifted.Id;
    req.revenueType = GiftsRoiReportRevenueFields.TYPE_WALK_IN;

    Test.startTest();
    GiftsRoiReportController.ReportResult result = GiftsRoiReportController.getReport(req);
    Test.stopTest();

    Assert.areEqual(1, result.accountCount);
    Assert.areEqual('ROICLEANDr Lead', result.selectedRegion);
    Assert.areEqual(1100, result.avgRevenueBefore);
  }
}