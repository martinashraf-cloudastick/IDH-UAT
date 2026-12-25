@IsTest
private class CustomerPerformanceServiceTest {
  private static final Integer YEAR = 2026;
  private static final Integer MONTH = 5;
  private static final String PERIOD = '2026-05';
  private static final String DIRECTOR_ROLE = 'CP_Test_Director';

  @TestSetup
  static void setup() {
    disableTriggers();

    System.runAs(new User(Id = UserInfo.getUserId())) {
      UserRole directorRole = new UserRole(Name = 'CP Test Director', DeveloperName = DIRECTOR_ROLE);
      insert directorRole;

      User manager = newUser('cpMgr', 'PM-Lab', null);
      insert manager;
      User territoryRep = newUser('cpTm', 'PM-Lab', manager.Id);
      territoryRep.CompanyName = 'Al Mokhtabar';
      User accountRep = newUser('cpAm', 'AM-Lab', null);
      accountRep.CompanyName = 'IDH';
      // Full access: System Administrator is in Customer_Performance_Full_Access_Profiles.
      User viewer = newUser('cpView', null, null, 'System Administrator');
      // Restricted: sees shared accounts plus Categories mapped to its role.
      User limited = newUser('cpLimited', null, null, 'Standard User');
      limited.UserRoleId = directorRole.Id;
      insert new List<User>{ territoryRep, accountRep, viewer, limited };

      PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Customer_Performance_Report' LIMIT 1];
      insert new List<PermissionSetAssignment>{
        new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = ps.Id),
        new PermissionSetAssignment(AssigneeId = limited.Id, PermissionSetId = ps.Id)
      };
    }

    System.runAs(new User(Id = UserInfo.getUserId())) {
      User territoryRep = [SELECT Id FROM User WHERE Alias LIKE 'cpTm%' ORDER BY CreatedDate DESC LIMIT 1];
      User accountRep = [SELECT Id FROM User WHERE Alias LIKE 'cpAm%' ORDER BY CreatedDate DESC LIMIT 1];

      // Clean Region formula = text before the first "_" in External_Id__c + Region (blank here).
      Account a1 = new Account(
        Name = 'CP Alpha North', External_Id__c = 'CPCR1_A', AccountType__c = 'Dr Lead', Category__c = 'Private Insurance',
        Contact_Person__c = 'Dr Hany', Contact_Person_Title__c = 'Head of Lab', Contact_Person_Mobile__c = '01000000000'
      );
      Account a2 = new Account(Name = 'CP Alpha South', External_Id__c = 'CPCR1_B', AccountType__c = 'Dr Lead');
      Account a3 = new Account(
        Name = 'CP Beta', External_Id__c = 'CPCR2_A', BillingCity = 'Cairo', Region__c = 'Cairo', Category__c = 'B2B'
      );
      insert new List<Account>{ a1, a2, a3 };

      // Restricted user: A1 via Private Insurance category, A3 via B2B (no manual share — prod OWD rejects low AccountShare levels).
      insert new List<Director_Category_Mapping__c>{
        new Director_Category_Mapping__c(Director_Role__c = DIRECTOR_ROLE, Category__c = 'Private Insurance', Active__c = true),
        new Director_Category_Mapping__c(Director_Role__c = DIRECTOR_ROLE, Category__c = 'B2B', Active__c = true)
      };

      Datetime inPeriod = Datetime.newInstance(Date.newInstance(YEAR, MONTH, 10), Time.newInstance(10, 0, 0, 0));
      insert new List<Visit__c>{
        new Visit__c(Account__c = a1.Id, Assigned_To__c = territoryRep.Id, OwnerId = territoryRep.Id, Visit_Date__c = inPeriod, Start_Date__c = inPeriod, Status__c = 'Completed',
          Questionnaire_Filled__c = true, Bypass_Visit_Validation__c = true),
        new Visit__c(Account__c = a1.Id, Assigned_To__c = territoryRep.Id, OwnerId = territoryRep.Id, Visit_Date__c = inPeriod.addDays(3), Status__c = 'Not started',
          Bypass_Visit_Validation__c = true),
        new Visit__c(Account__c = a1.Id, Assigned_To__c = territoryRep.Id, OwnerId = territoryRep.Id, Visit_Date__c = inPeriod.addMonths(2), Start_Date__c = inPeriod.addMonths(2), Status__c = 'Completed',
          Questionnaire_Filled__c = true, Bypass_Visit_Validation__c = true)
      };

      Assigned_User__c auTm = new Assigned_User__c(User__c = territoryRep.Id, Account__c = a1.Id, Type__c = 'Territory Manager');
      // auTm has no Company__c, so it takes the user's CompanyName (Al Mokhtabar); auAm1 is IDH.
      Assigned_User__c auAm1 = new Assigned_User__c(User__c = accountRep.Id, Account__c = a1.Id, Type__c = 'Account Manager', Company__c = 'IDH');
      Assigned_User__c auAm3 = new Assigned_User__c(User__c = accountRep.Id, Account__c = a3.Id, Type__c = 'Account Manager');
      insert new List<Assigned_User__c>{ auTm, auAm1, auAm3 };

      List<AssignedUserTargetRevenue__c> autrs = new List<AssignedUserTargetRevenue__c>();
      for (Assigned_User__c au : new List<Assigned_User__c>{ auTm, auAm1, auAm3 }) {
        autrs.add(new AssignedUserTargetRevenue__c(Assigned_User__c = au.Id, Year__c = YEAR, Month__c = MONTH, Type__c = 'Month'));
      }
      insert autrs;

      insert new List<AccountTargetRevenue__c>{
        // A1 this year: walk-in + corporate with brand targets
        new AccountTargetRevenue__c(
          Account__c = a1.Id, Type__c = 'Month', Year__c = YEAR, Month__c = MONTH,
          Walkin_Revenue__c = 1000, Corporate_Revenue__c = 500,
          AlMokhtabarWalkInRevenueTarget__c = 900, AlBorgWalkInRevenueTarget__c = 300,
          AlBorgCorporateRevenueTarget__c = 400,
          TotalWalkInVisits__c = 10, TotalCorporateVisits__c = 4,
          AlMokhtabarWalkInVisitsTarget__c = 12, AlBorgCorporateVisitsTarget__c = 5,
          TotalWalkInTests__c = 30, TotalCorporateTests__c = 8,
          AlMokhtabarWalkInTestsTarget__c = 40, AlBorgCorporateTestsTarget__c = 10,
          AlMokhtabarWalkInRevenue__c = 600, AlMokhtabarCorporateRevenue__c = 100,
          AlMokhtabarWalkInVisits__c = 6
        ),
        // A1 last year: no walk-in/corporate split for visits/tests (or per company), so ALL falls back to totals
        new AccountTargetRevenue__c(
          Account__c = a1.Id, Type__c = 'Month', Year__c = YEAR - 1, Month__c = MONTH,
          Walkin_Revenue__c = 800, Corporate_Revenue__c = 400,
          AlBorgNumberofVisits__c = 7, Number_of_Tests__c = 20,
          AlMokhtabar_Revenue__c = 500, AlMokhtabarNumberofvisits__c = 3
        ),
        // A2: corporate only
        new AccountTargetRevenue__c(
          Account__c = a2.Id, Type__c = 'Month', Year__c = YEAR, Month__c = MONTH,
          Corporate_Revenue__c = 300
        ),
        // A3: walk-in, plus a month outside the period that must be ignored
        new AccountTargetRevenue__c(
          Account__c = a3.Id, Type__c = 'Month', Year__c = YEAR, Month__c = MONTH,
          Walkin_Revenue__c = 200
        ),
        new AccountTargetRevenue__c(
          Account__c = a3.Id, Type__c = 'Month', Year__c = YEAR, Month__c = MONTH + 1,
          Walkin_Revenue__c = 99999
        )
      };
    }
  }

  @IsTest
  static void filterOptions_buildAmAndPmTeams() {
    CustomerPerformanceController.FilterOptionsResult opts;
    System.runAs(viewer()) {
      Test.startTest();
      opts = CustomerPerformanceController.getFilterOptions(PERIOD, PERIOD);
      Test.stopTest();
    }
    Assert.areEqual(24, opts.monthOptions.size());
    Assert.areEqual(3, opts.customerTypeOptions.size());

    Map<String, CustomerPerformanceController.FilterOption> pm = byLabel(opts.pmOptions);
    Assert.isTrue(pm.containsKey('cpTm Test'), 'Territory rep listed on PM side');
    Assert.isTrue(pm.containsKey('cpMgr Test'), 'PM manager listed via PM_Manager__c');
    Assert.areEqual('Manager · 1 rep', pm.get('cpMgr Test').subLabel);

    Map<String, CustomerPerformanceController.FilterOption> am = byLabel(opts.amOptions);
    Assert.isTrue(am.containsKey('cpAm Test'), 'AM-Lab rep listed on AM side');
    Assert.isFalse(am.containsKey('cpTm Test'), 'PM rep not on AM side');
  }

  @IsTest
  static void report_allCustomers_aggregatesCurrentAndLastYear() {
    Report result = run(request('ALL', null, null));

    Assert.areEqual(3, result.rows.size());
    Assert.areEqual('May 2026', result.periodLabel);
    Assert.areEqual('May 2025', result.lastYearPeriodLabel);

    TestRow a1 = rowByName(result, 'CP Alpha North');
    Assert.areEqual('CPCR1Dr Lead', a1.cleanRegion, 'Clean Region formula adds the Dr Lead type');
    Assert.areEqual(a1.cleanRegion, rowByName(result, 'CP Alpha South').cleanRegion, 'Same Clean Region');
    Assert.areEqual(1500, a1.current.revenue);
    Assert.areEqual(1600, a1.current.revenueTarget, '900 + 300 walk-in + 400 corporate');
    Assert.areEqual(14, a1.current.visits);
    Assert.areEqual(17, a1.current.visitTarget);
    Assert.areEqual(38, a1.current.tests);
    Assert.areEqual(50, a1.current.testTarget);
    Assert.areEqual(1200, a1.lastYear.revenue);
    Assert.areEqual(10, a1.lastYear.visits, 'Falls back to the brand NumberofVisits fields (7 Al Borg + 3 Al Mokhtabar)');
    Assert.areEqual(20, a1.lastYear.tests, 'Falls back to Number_of_Tests__c');
    Assert.areEqual(1, a1.territoryManagerIds.size());
    Assert.areEqual(1, a1.accountManagerIds.size());

    TestRow a3 = rowByName(result, 'CP Beta');
    Assert.areEqual(200, a3.current.revenue, 'Month outside the period is ignored');
    Assert.areEqual('Cairo', a3.address);
    Assert.areEqual(0, a3.territoryManagerIds.size());
    Assert.areEqual(1, a3.accountManagerIds.size());
  }

  @IsTest
  static void report_walkIn_dropsCorporateOnlyAccounts() {
    Report result = run(request('WALK_IN', null, null));

    Assert.isNull(rowByName(result, 'CP Alpha South'), 'Corporate-only account hidden');
    TestRow a1 = rowByName(result, 'CP Alpha North');
    Assert.areEqual(1000, a1.current.revenue);
    Assert.areEqual(1200, a1.current.revenueTarget);
    Assert.areEqual(10, a1.current.visits);
    Assert.areEqual(800, a1.lastYear.revenue);
  }

  @IsTest
  static void report_pmManager_includesTeamAccounts() {
    Id managerId = [SELECT Id FROM User WHERE LastName = 'Test' AND FirstName = 'cpMgr' LIMIT 1].Id;
    Report result = run(request('ALL', null, managerId));

    Assert.areEqual(1, result.rows.size());
    Assert.areEqual('CP Alpha North', result.rows[0].accountName);
    Assert.areEqual('PM: cpMgr Test', result.scopeLabel);
  }

  @IsTest
  static void report_amAndPm_intersect() {
    Id amId = [SELECT Id FROM User WHERE FirstName = 'cpAm' LIMIT 1].Id;
    Id tmId = [SELECT Id FROM User WHERE FirstName = 'cpTm' LIMIT 1].Id;

    Report amOnly = run(request('ALL', amId, null));
    Assert.areEqual(2, amOnly.rows.size(), 'AM rep covers A1 and A3');

    Report both = run(request('ALL', amId, tmId));
    Assert.areEqual(1, both.rows.size());
    Assert.areEqual('CP Alpha North', both.rows[0].accountName);
  }

  @IsTest
  static void report_multiMonthChunksMerge() {
    CustomerPerformanceController.ReportRequest req = request('WALK_IN', null, null);
    req.toMonth = '2026-06';
    Report result = run(req);
    TestRow a3 = rowByName(result, 'CP Beta');
    Assert.areEqual(100199, a3.current.revenue, 'May 200 + June 99999');
    Assert.areEqual('May 2026 – Jun 2026', result.periodLabel);
  }

  @IsTest
  static void report_validatesPeriodAndChunk() {
    assertReportError('2026-05', '2026-04', new List<String>{ '2026-05' }, 'on or before');
    assertReportError('2025-01', '2026-05', new List<String>{ '2026-05' }, '12 months');
    assertReportError('2026/05', '2026-05', new List<String>{ '2026-05' }, 'YYYY-MM');
    assertReportError('2026-05', '2026-05', new List<String>{ '2026-07' }, 'outside the selected range');
    assertReportError(
      '2026-01', '2026-12', new List<String>{ '2026-01', '2026-02', '2026-03', '2026-04' }, 'at most'
    );
    assertReportError('2026-05', '2026-05', new List<String>(), 'No months');
  }

  @IsTest
  static void report_requiresPermission() {
    User noAccess = [SELECT Id FROM User WHERE FirstName = 'cpTm' LIMIT 1];
    Integer blocked = 0;
    System.runAs(noAccess) {
      try {
        CustomerPerformanceController.getReportChunk(request('ALL', null, null), new List<String>{ PERIOD });
      } catch (AuraHandledException e) {
        blocked++;
      }
      try {
        CustomerPerformanceController.getReportDetails(request('ALL', null, null), new List<Id>());
      } catch (AuraHandledException e) {
        blocked++;
      }
      try {
        CustomerPerformanceController.getFilterOptions(PERIOD, PERIOD);
      } catch (AuraHandledException e) {
        blocked++;
      }
    }
    Assert.areEqual(3, blocked, 'Users without the custom permission are blocked');
  }

  @IsTest
  static void report_company_usesThatCompanysFields() {
    CustomerPerformanceController.ReportRequest req = request('ALL', null, null);
    req.company = 'AL_MOKHTABAR';
    Report result = run(req);

    Assert.areEqual(1, result.rows.size(), 'Only A1 has Al Mokhtabar figures');
    TestRow a1 = result.rows[0];
    Assert.areEqual(700, a1.current.revenue, '600 walk-in + 100 corporate');
    Assert.areEqual(900, a1.current.revenueTarget, 'Al Mokhtabar walk-in target only');
    Assert.areEqual(6, a1.current.visits);
    Assert.areEqual(500, a1.lastYear.revenue, 'No split last year: falls back to AlMokhtabar_Revenue__c');
    Assert.areEqual(3, a1.lastYear.visits, 'Falls back to AlMokhtabarNumberofvisits__c');
    Assert.areEqual('Al Mokhtabar', result.companyLabel);
    Assert.areEqual(2, a1.totalVisits, 'Visits by the Al Mokhtabar rep count');
    Assert.areEqual(1, a1.territoryManagerIds.size(), 'TM assignment falls back to the user company');
    Assert.areEqual(1, a1.accountManagerIds.size(), 'IDH reps count under every company');
  }

  @IsTest
  static void report_company_otherCompanyKeepsOnlyIdhReps() {
    CustomerPerformanceController.ReportRequest req = request('ALL', null, null);
    req.company = 'AL_BORG';
    Report result = run(req);

    TestRow a1 = rowByName(result, 'CP Alpha North');
    Assert.areEqual(0, a1.totalVisits, 'Visits by the Al Mokhtabar rep do not count under Al Borg');
    Assert.areEqual(0, a1.territoryManagerIds.size(), 'Al Mokhtabar TM is not an Al Borg rep');
    Assert.areEqual(1, a1.accountManagerIds.size(), 'IDH AM counts under Al Borg');
  }

  @IsTest
  static void report_accountFilters() {
    CustomerPerformanceController.ReportRequest pm = request('ALL', null, null);
    pm.accountType = 'PM';
    Report pmResult = run(pm);
    Assert.areEqual(2, pmResult.rows.size(), 'The two Dr Lead accounts');
    Assert.isNull(rowByName(pmResult, 'CP Beta'));

    CustomerPerformanceController.ReportRequest am = request('ALL', null, null);
    am.accountType = 'AM';
    Report amResult = run(am);
    Assert.areEqual(1, amResult.rows.size(), 'Every account that is not Dr Lead (blank type included)');
    Assert.areEqual('CP Beta', amResult.rows[0].accountName);

    CustomerPerformanceController.ReportRequest region = request('ALL', null, null);
    region.region = 'Cairo';
    region.category = 'B2B';
    region.mokhtabarListed = 'NO';
    Report regionResult = run(region);
    Assert.areEqual(1, regionResult.rows.size());
    Assert.areEqual('CP Beta', regionResult.rows[0].accountName);
    Assert.isTrue(regionResult.filterLabels.contains('Region: Cairo'), String.valueOf(regionResult.filterLabels));
  }

  @IsTest
  static void report_visitsAndContacts() {
    Report result = run(request('ALL', null, null));
    TestRow a1 = rowByName(result, 'CP Alpha North');
    Assert.areEqual(2, a1.totalVisits, 'Two visits in May; the July one is outside the period. ');
    Assert.areEqual(1, a1.completedVisits);
    Assert.areEqual('Dr Hany', a1.contactPerson);
    Assert.areEqual('Head of Lab', a1.contactTitle);
    Assert.areEqual('01000000000', a1.contactMobile);
    Assert.areEqual(0, rowByName(result, 'CP Beta').totalVisits);
  }

  @IsTest
  static void report_restrictedUser_seesSharedAndCategoryAccounts() {
    User limited = [SELECT Id FROM User WHERE FirstName = 'cpLimited' LIMIT 1];
    Map<String, Id> accts = new Map<String, Id>();
    for (Account a : [SELECT Id, Name FROM Account WHERE Name LIKE 'CP %']) {
      accts.put(a.Name, a.Id);
    }
    CustomerPerformanceVisibility.Scope vis = new CustomerPerformanceVisibility.Scope();
    vis.categories = new Set<String>{ 'Private Insurance', 'B2B' };
    CustomerPerformanceVisibility.scopeOverride = vis;
    Report result;
    try {
      result = run(request('ALL', null, null), limited);
    } finally {
      CustomerPerformanceVisibility.scopeOverride = null;
    }

    Set<String> names = new Set<String>();
    for (TestRow r : result.rows) {
      names.add(r.accountName);
    }
    Assert.isTrue(names.contains('CP Alpha North'), 'Private Insurance category is mapped to the user role');
    Assert.isTrue(names.contains('CP Beta'), 'Category B2B is mapped to the user role');
    Assert.isFalse(names.contains('CP Alpha South'), 'Neither shared nor mapped');
    Assert.isFalse(vis.allows(accts.get('CP Alpha South'), null), 'Scope must exclude unmapped accounts');

    CustomerPerformanceController.FilterOptionsResult opts;
    System.runAs(limited) {
      opts = CustomerPerformanceController.getFilterOptions(PERIOD, PERIOD);
    }
    Assert.isFalse(opts.fullAccess);
  }

  @IsTest
  static void visibility_fullAccessProfilesFromLabel() {
    CustomerPerformanceVisibility.fullAccessProfilesOverride = new Set<String>{ ' Commercial Planning ' };
    Assert.isTrue(CustomerPerformanceVisibility.fullAccessProfiles().contains('commercial planning'));
    CustomerPerformanceVisibility.fullAccessProfilesOverride = null;
    Assert.isTrue(CustomerPerformanceVisibility.fullAccessProfiles().contains('system administrator'));
  }

  // ---------------------------------------------------------------- helpers

  /** Chunk + details merged the way the LWC does it. */
  private class Report {
    List<TestRow> rows = new List<TestRow>();
    String periodLabel;
    String lastYearPeriodLabel;
    String scopeLabel;
    String companyLabel;
    List<String> filterLabels;
  }

  private class TestRow {
    String accountName;
    String cleanRegion;
    String address;
    String contactPerson;
    String contactTitle;
    String contactMobile;
    Integer totalVisits;
    Integer completedVisits;
    List<Id> territoryManagerIds;
    List<Id> accountManagerIds;
    CustomerPerformanceController.Metrics current;
    CustomerPerformanceController.Metrics lastYear;
  }

  private static Report run(CustomerPerformanceController.ReportRequest req) {
    return run(req, viewer());
  }

  private static Report run(CustomerPerformanceController.ReportRequest req, User runAsUser) {
    Report report = new Report();
    System.runAs(runAsUser) {
      List<String> months = new List<String>();
      Date d = Date.newInstance(Integer.valueOf(req.fromMonth.left(4)), Integer.valueOf(req.fromMonth.right(2)), 1);
      Date last = Date.newInstance(Integer.valueOf(req.toMonth.left(4)), Integer.valueOf(req.toMonth.right(2)), 1);
      Map<Id, CustomerPerformanceController.AccountMetrics> merged = new Map<Id, CustomerPerformanceController.AccountMetrics>();
      for (; d <= last; d = d.addMonths(1)) {
        String m = String.valueOf(d.year()) + '-' + (d.month() < 10 ? '0' : '') + String.valueOf(d.month());
        for (CustomerPerformanceController.AccountMetrics am : CustomerPerformanceController.getReportChunk(
          req, new List<String>{ m }
        )) {
          CustomerPerformanceController.AccountMetrics existing = merged.get(am.accountId);
          if (existing == null) {
            merged.put(am.accountId, am);
          } else {
            addInto(existing.current, am.current);
            addInto(existing.lastYear, am.lastYear);
          }
        }
      }
      CustomerPerformanceController.ReportResult details =
        CustomerPerformanceController.getReportDetails(req, new List<Id>(merged.keySet()));
      report.periodLabel = details.periodLabel;
      report.lastYearPeriodLabel = details.lastYearPeriodLabel;
      report.scopeLabel = details.scopeLabel;
      report.companyLabel = details.companyLabel;
      report.filterLabels = details.filterLabels;
      for (CustomerPerformanceController.AccountRow d2 : details.rows) {
        TestRow row = new TestRow();
        row.accountName = d2.accountName;
        row.cleanRegion = d2.cleanRegion;
        row.address = d2.address;
        row.contactPerson = d2.contactPerson;
        row.contactTitle = d2.contactTitle;
        row.contactMobile = d2.contactMobile;
        row.totalVisits = d2.totalVisits;
        row.completedVisits = d2.completedVisits;
        row.territoryManagerIds = d2.territoryManagerIds;
        row.accountManagerIds = d2.accountManagerIds;
        row.current = merged.get(d2.accountId).current;
        row.lastYear = merged.get(d2.accountId).lastYear;
        report.rows.add(row);
      }
    }
    return report;
  }

  private static void addInto(CustomerPerformanceController.Metrics target, CustomerPerformanceController.Metrics m) {
    target.revenue += m.revenue;
    target.revenueTarget += m.revenueTarget;
    target.visits += m.visits;
    target.visitTarget += m.visitTarget;
    target.tests += m.tests;
    target.testTarget += m.testTarget;
  }

  private static void assertReportError(String fromMonth, String toMonth, List<String> months, String expected) {
    CustomerPerformanceController.ReportRequest req = request('ALL', null, null);
    req.fromMonth = fromMonth;
    req.toMonth = toMonth;
    String message;
    System.runAs(viewer()) {
      try {
        CustomerPerformanceController.getReportChunk(req, months);
      } catch (AuraHandledException e) {
        message = e.getMessage();
      }
    }
    Assert.isNotNull(message, 'Expected an error for ' + fromMonth + ' – ' + toMonth + ' ' + months);
    Assert.isTrue(message.contains(expected), message);
  }

  private static CustomerPerformanceController.ReportRequest request(String customerType, Id amUserId, Id pmUserId) {
    CustomerPerformanceController.ReportRequest req = new CustomerPerformanceController.ReportRequest();
    req.fromMonth = PERIOD;
    req.toMonth = PERIOD;
    req.customerType = customerType;
    req.amUserId = amUserId;
    req.pmUserId = pmUserId;
    return req;
  }

  private static TestRow rowByName(
    Report result,
    String name
  ) {
    for (TestRow row : result.rows) {
      if (row.accountName == name) {
        return row;
      }
    }
    return null;
  }

  private static Map<String, CustomerPerformanceController.FilterOption> byLabel(
    List<CustomerPerformanceController.FilterOption> options
  ) {
    Map<String, CustomerPerformanceController.FilterOption> out = new Map<String, CustomerPerformanceController.FilterOption>();
    for (CustomerPerformanceController.FilterOption o : options) {
      out.put(o.label, o);
    }
    return out;
  }

  private static User viewer() {
    return [SELECT Id FROM User WHERE FirstName = 'cpView' LIMIT 1];
  }

  private static User newUser(String firstName, String businessSegment, Id pmManagerId) {
    return newUser(firstName, businessSegment, pmManagerId, 'Standard User');
  }

  private static User newUser(String firstName, String businessSegment, Id pmManagerId, String profileName) {
    Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
    return new User(
      FirstName = firstName,
      LastName = 'Test',
      Alias = (firstName + token).left(8),
      Email = firstName + token + '@cp.test',
      UserName = firstName + token + '@cp.test.idh',
      External_Id__c = 'CP_' + firstName + token,
      ProfileId = p.Id,
      BusinessSegment__c = businessSegment,
      PM_Manager__c = pmManagerId,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'Africa/Cairo'
    );
  }

  private static void disableTriggers() {
    List<Trigger_Enabler__c> toInsert = new List<Trigger_Enabler__c>();
    List<Trigger_Enabler__c> toUpdate = new List<Trigger_Enabler__c>();
    for (String objName : new List<String>{
      'Account', 'Assigned_User__c', 'AssignedUserTargetRevenue__c', 'AccountTargetRevenue__c', 'Visit__c'
    }) {
      Trigger_Enabler__c e = Trigger_Enabler__c.getInstance(objName);
      if (e == null) {
        e = new Trigger_Enabler__c(Name = objName);
        toInsert.add(e);
      } else {
        toUpdate.add(e);
      }
      e.Is_Before_Insert__c = false;
      e.Is_After_Insert__c = false;
      e.Is_Before_Update__c = false;
      e.Is_After_Update__c = false;
    }
    if (!toInsert.isEmpty()) {
      insert toInsert;
    }
    if (!toUpdate.isEmpty()) {
      update toUpdate;
    }
  }
}