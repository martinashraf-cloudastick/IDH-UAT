/**
 * Customer Performance report: monthly AccountTargetRevenue__c (ATR) summed per account for a
 * month range and the same months last year. Rows are grouped by Clean Region in the LWC.
 *
 * Volume: every monthly ATR row carries a target, so a year-to-date window is ~75k rows
 * (this year + last year). One synchronous transaction can read 50k rows, so the LWC asks for
 * the range in chunks of up to CHUNK_MONTHS months (getChunk) and merges the sums per account,
 * then fetches account details, visits (Visit__c) and assigned reps (Assigned_User__c) once
 * (getDetails). Sums are done by SOQL
 * aggregates (GROUP BY Account__c), which keeps Apex CPU near zero.
 *
 * Fields summed (ATR, Type__c = 'Month'), per Company filter:
 *   All companies  walk-in: Walkin_Revenue__c, TotalWalkInVisits__c, TotalWalkInTests__c;
 *                  corporate: Corporate_Revenue__c, TotalCorporateVisits__c, TotalCorporateTests__c;
 *                  targets = Al Mokhtabar + Al Borg + Al Borg Scan *WalkIn* / *Corporate* targets.
 *   One company    that company's <Brand>WalkIn* / <Brand>Corporate* actual and target fields.
 *   "All" customer type = walk-in + corporate. When an account has no walk-in/corporate split in
 *   the window (2025 data), it falls back to the totals: brand NumberofVisits / Number_of_Tests__c
 *   (and, for one company, that company's revenue total, e.g. AlMokhtabar_Revenue__c).
 *
 * Account filters (Account Type, Region, Area, Category, Specialty, classes, Listed flags) and
 * the user's visibility (CustomerPerformanceVisibility) are applied in every query.
 *
 * Runs without sharing because it aggregates across accounts; visibility is applied explicitly
 * and CustomerPerformanceController gates access to the report.
 */
public without sharing class CustomerPerformanceService {
  public static final String TYPE_ALL = 'ALL';
  public static final String TYPE_WALK_IN = 'WALK_IN';
  public static final String TYPE_CORPORATE = 'CORPORATE';

  public static final String COMPANY_ALL = 'ALL';
  public static final String COMPANY_MOKHTABAR = 'AL_MOKHTABAR';
  public static final String COMPANY_BORG = 'AL_BORG';
  public static final String COMPANY_BORG_SCAN = 'AL_BORG_SCAN';

  public static final String ACCOUNT_TYPE_PM = 'PM';
  public static final String ACCOUNT_TYPE_AM = 'AM';
  public static final String DR_LEAD = 'Dr Lead';

  public static final String LISTED_YES = 'YES';
  public static final String LISTED_NO = 'NO';

  public static final Integer MAX_RANGE_MONTHS = 12;
  public static final Integer CHUNK_MONTHS = 3;

  private static final Map<String, String> TYPE_LABELS = new Map<String, String>{
    TYPE_ALL => 'All customers',
    TYPE_WALK_IN => 'Walk-in',
    TYPE_CORPORATE => 'Corporate'
  };

  private static final Map<String, String> COMPANY_LABELS = new Map<String, String>{
    COMPANY_ALL => 'All companies',
    COMPANY_MOKHTABAR => 'Al Mokhtabar',
    COMPANY_BORG => 'Al Borg',
    COMPANY_BORG_SCAN => 'Al Borg Scan'
  };

  /**
   * How each company is spelled on Assigned_User__c.Company__c, Visit__c.Company__c and
   * User.CompanyName (Borg Scan is "Al Borgscan" on the picklist, "Al Borg Scan" on User).
   * Used to count only that company's visits and reps when a company is selected.
   * IDH (group) reps work for every company, so they count under each one (client, 2026-11-22).
   */
  private static final String COMPANY_IDH = 'IDH';
  private static final Map<String, Set<String>> COMPANY_NAMES = new Map<String, Set<String>>{
    COMPANY_MOKHTABAR => new Set<String>{ 'Al Mokhtabar', COMPANY_IDH },
    COMPANY_BORG => new Set<String>{ 'Al Borg', COMPANY_IDH },
    COMPANY_BORG_SCAN => new Set<String>{ 'Al Borgscan', 'Al Borg Scan', COMPANY_IDH }
  };

  /** Prefix of each company's walk-in / corporate ATR fields, e.g. AlBorgWalkInRevenue__c. */
  private static final Map<String, String> BRAND_PREFIX = new Map<String, String>{
    COMPANY_MOKHTABAR => 'AlMokhtabar',
    COMPANY_BORG => 'AlBorg',
    COMPANY_BORG_SCAN => 'AlBorgScan'
  };
  private static final Map<String, String> BRAND_TOTAL_REVENUE = new Map<String, String>{
    COMPANY_MOKHTABAR => 'AlMokhtabar_Revenue__c',
    COMPANY_BORG => 'AlBorg_Revenue__c',
    COMPANY_BORG_SCAN => 'AlBorgscan_Revenue__c'
  };
  private static final Map<String, String> BRAND_TOTAL_VISITS = new Map<String, String>{
    COMPANY_MOKHTABAR => 'AlMokhtabarNumberofvisits__c',
    COMPANY_BORG => 'AlBorgNumberofVisits__c',
    COMPANY_BORG_SCAN => 'AlBorgscanNumberofVisits__c'
  };
  private static final Map<String, String> BRAND_TOTAL_TESTS = new Map<String, String>{
    COMPANY_MOKHTABAR => 'AlMokhtabarNumberofTests__c',
    COMPANY_BORG => 'AlBorgNumberofTests__c',
    COMPANY_BORG_SCAN => 'AlBorgscanNumberofTests__c'
  };

  private static final List<String> WALK_IN_REVENUE_TARGET = new List<String>{
    'AlMokhtabarWalkInRevenueTarget__c', 'AlBorgWalkInRevenueTarget__c', 'AlBorgScanWalkInRevenueTarget__c'
  };
  private static final List<String> CORP_REVENUE_TARGET = new List<String>{
    'AlMokhtabarCorporateRevenueTarget__c', 'AlBorgCorporateRevenueTarget__c', 'AlBorgScanCorporateRevenueTarget__c'
  };
  private static final List<String> WALK_IN_VISIT_TARGET = new List<String>{
    'AlMokhtabarWalkInVisitsTarget__c', 'AlBorgWalkInVisitsTarget__c', 'AlBorgScanWalkInVisitsTarget__c'
  };
  private static final List<String> CORP_VISIT_TARGET = new List<String>{
    'AlMokhtabarCorporateVisitsTarget__c', 'AlBorgCorporateVisitsTarget__c', 'AlBorgScanCorporateVisitsTarget__c'
  };
  private static final List<String> WALK_IN_TEST_TARGET = new List<String>{
    'AlMokhtabarWalkInTestsTarget__c', 'AlBorgWalkInTestsTarget__c', 'AlBorgScanWalkInTestsTarget__c'
  };
  private static final List<String> CORP_TEST_TARGET = new List<String>{
    'AlMokhtabarCorporateTestsTarget__c', 'AlBorgCorporateTestsTarget__c', 'AlBorgScanCorporateTestsTarget__c'
  };
  /** Raw fields behind the Total_Visits_Calculated__c formula (formulas cannot be SUMmed). */
  private static final List<String> TOTAL_VISITS = new List<String>{
    'AlBorgNumberofVisits__c', 'AlBorgscanNumberofVisits__c', 'AlMokhtabarNumberofvisits__c'
  };

  // ---------------------------------------------------------------- filter options

  public static CustomerPerformanceController.FilterOptionsResult getFilterOptions(
    String fromMonth,
    String toMonth
  ) {
    CustomerPerformanceController.FilterOptionsResult result =
      new CustomerPerformanceController.FilterOptionsResult();
    Date today = Date.today();
    MonthKey current = new MonthKey(today.year(), today.month());

    result.monthOptions = new List<CustomerPerformanceController.FilterOption>();
    MonthKey first = new MonthKey(today.year() - 1, 1);
    for (Integer i = 0; i < 24; i++) {
      MonthKey mk = first.plusMonths(i);
      result.monthOptions.add(opt(mk.value(), mk.label(), null));
    }
    result.defaultFromMonth = current.value();
    result.defaultToMonth = current.value();
    result.defaultCustomerType = TYPE_ALL;
    result.maxRangeMonths = MAX_RANGE_MONTHS;
    result.chunkMonths = CHUNK_MONTHS;
    result.customerTypeOptions = new List<CustomerPerformanceController.FilterOption>{
      opt(TYPE_ALL, TYPE_LABELS.get(TYPE_ALL), null),
      opt(TYPE_WALK_IN, TYPE_LABELS.get(TYPE_WALK_IN), null),
      opt(TYPE_CORPORATE, TYPE_LABELS.get(TYPE_CORPORATE), null)
    };
    result.companyOptions = new List<CustomerPerformanceController.FilterOption>{
      opt(COMPANY_ALL, COMPANY_LABELS.get(COMPANY_ALL), null),
      opt(COMPANY_MOKHTABAR, COMPANY_LABELS.get(COMPANY_MOKHTABAR), null),
      opt(COMPANY_BORG, COMPANY_LABELS.get(COMPANY_BORG), null),
      opt(COMPANY_BORG_SCAN, COMPANY_LABELS.get(COMPANY_BORG_SCAN), null)
    };
    result.accountTypeOptions = new List<CustomerPerformanceController.FilterOption>{
      opt('', 'All accounts', null),
      opt(ACCOUNT_TYPE_PM, 'PM accounts (Dr Lead)', null),
      opt(ACCOUNT_TYPE_AM, 'AM accounts (not Dr Lead)', null)
    };
    result.listedOptions = new List<CustomerPerformanceController.FilterOption>{
      opt('', 'All', null),
      opt(LISTED_YES, 'Listed', null),
      opt(LISTED_NO, 'Not listed', null)
    };
    result.regionOptions = picklistOptions(Account.Region__c);
    result.categoryOptions = picklistOptions(Account.Category__c);
    result.classOptions = picklistOptions(Account.Class__c);
    result.mokhtabarClassOptions = picklistOptions(Account.Al_Mokhtabar_Class__c);
    result.borgClassOptions = picklistOptions(Account.Al_Borg_Class__c);
    result.borgScanClassOptions = picklistOptions(Account.Al_Borg_Scan_Class__c);
    result.areaOptions = areaOptions();
    result.specialtyOptions = new List<CustomerPerformanceController.FilterOption>();
    for (Speciality__c s : [SELECT Id, Name FROM Speciality__c ORDER BY Name LIMIT 1000]) {
      result.specialtyOptions.add(opt(s.Id, s.Name, null));
    }

    CustomerPerformanceVisibility.Scope vis = CustomerPerformanceVisibility.forCurrentUser();
    result.fullAccess = vis.full;

    Period period;
    try {
      period = buildPeriod(
        String.isBlank(fromMonth) ? result.defaultFromMonth : fromMonth,
        String.isBlank(toMonth) ? result.defaultToMonth : toMonth
      );
    } catch (AuraHandledException e) {
      period = buildPeriod(result.defaultFromMonth, result.defaultToMonth);
    }
    CustomerPerformanceTeamService.TeamIndex index = CustomerPerformanceTeamService.buildIndex(
      CustomerPerformanceTeamService.loadAssignments(period.clause(), vis)
    );
    result.amOptions = CustomerPerformanceTeamService.buildOptions(index, CustomerPerformanceTeamService.SIDE_AM);
    result.pmOptions = CustomerPerformanceTeamService.buildOptions(index, CustomerPerformanceTeamService.SIDE_PM);
    return result;
  }

  /** Areas that accounts actually use, each tagged (subLabel) with its Region. */
  private static List<CustomerPerformanceController.FilterOption> areaOptions() {
    List<CustomerPerformanceController.FilterOption> out = new List<CustomerPerformanceController.FilterOption>();
    List<AggregateResult> pairs = [
      SELECT Region__c region, Area__c area
      FROM Account
      WHERE Area__c != NULL
      GROUP BY Region__c, Area__c
      ORDER BY Area__c
    ];
    for (AggregateResult ar : pairs) {
      out.add(opt((String) ar.get('area'), (String) ar.get('area'), (String) ar.get('region')));
    }
    return out;
  }

  // ---------------------------------------------------------------- report: metrics chunk

  /**
   * Per-account sums for some months of the requested range (and the same months last year),
   * for the requested customer type, company, account filters and AM/PM scope.
   * Accounts with nothing to show are omitted.
   */
  public static List<CustomerPerformanceController.AccountMetrics> getChunk(
    CustomerPerformanceController.ReportRequest request,
    List<String> months
  ) {
    Period full = buildPeriod(request.fromMonth, request.toMonth);
    Period chunk = chunkOf(full, months);
    String customerType = normalizeType(request.customerType);
    MetricLayout layout = new MetricLayout(normalizeCompany(request.company));
    AccountFilter filter = buildAccountFilter(request);
    CustomerPerformanceVisibility.Scope vis = CustomerPerformanceVisibility.forCurrentUser();

    List<CustomerPerformanceController.AccountMetrics> out = new List<CustomerPerformanceController.AccountMetrics>();
    if (!vis.full && vis.accountIds.isEmpty() && vis.categories.isEmpty()) {
      return out;
    }
    Set<Id> scope = (request.amUserId == null && request.pmUserId == null)
      ? null
      : resolveScope(request, CustomerPerformanceTeamService.loadAssignments(full.clause(), vis), null);
    if (scope != null && scope.isEmpty()) {
      return out;
    }

    Map<Id, AccountAgg> aggs = new Map<Id, AccountAgg>();
    aggregate(chunk, scope, filter, vis, layout, aggs, true);
    aggregate(chunk.shiftYears(-1), scope, filter, vis, layout, aggs, false);

    for (Id accountId : aggs.keySet()) {
      AccountAgg agg = aggs.get(accountId);
      agg.finish();
      if (!agg.hasData(customerType)) {
        continue;
      }
      CustomerPerformanceController.AccountMetrics m = new CustomerPerformanceController.AccountMetrics();
      m.accountId = accountId;
      m.current = agg.current.get(customerType).toDto();
      m.lastYear = agg.lastYear.get(customerType).toDto();
      out.add(m);
    }
    return out;
  }

  // ---------------------------------------------------------------- report: details

  /** Labels, scope, and per-account descriptive fields, visits and rep ids for the accounts the chunks returned. */
  public static CustomerPerformanceController.ReportResult getDetails(
    CustomerPerformanceController.ReportRequest request,
    List<Id> accountIds
  ) {
    Period full = buildPeriod(request.fromMonth, request.toMonth);
    String customerType = normalizeType(request.customerType);
    String company = normalizeCompany(request.company);
    AccountFilter filter = buildAccountFilter(request);
    CustomerPerformanceVisibility.Scope vis = CustomerPerformanceVisibility.forCurrentUser();

    CustomerPerformanceController.ReportResult result = new CustomerPerformanceController.ReportResult();
    result.rows = new List<CustomerPerformanceController.AccountRow>();
    result.periodLabel = full.label();
    result.lastYearPeriodLabel = full.shiftYears(-1).label();
    result.customerTypeLabel = TYPE_LABELS.get(customerType);
    result.companyLabel = COMPANY_LABELS.get(company);
    result.filterLabels = filter.labels;

    List<CustomerPerformanceTeamService.Assignment> assignments =
      CustomerPerformanceTeamService.loadAssignments(full.clause(), vis);
    resolveScope(request, assignments, result);

    Set<Id> ids = new Set<Id>();
    if (accountIds != null) {
      ids.addAll(accountIds);
      ids.remove(null);
    }
    if (ids.isEmpty()) {
      return result;
    }

    Map<Id, Set<Id>> territoryByAccount = new Map<Id, Set<Id>>();
    Map<Id, Set<Id>> accountMgrByAccount = new Map<Id, Set<Id>>();
    Set<String> companyNames = COMPANY_NAMES.get(company);
    loadAssignedReps(ids, companyNames, territoryByAccount, accountMgrByAccount);

    Map<Id, Integer> totalVisits = new Map<Id, Integer>();
    Map<Id, Integer> completedVisits = new Map<Id, Integer>();
    loadVisitCounts(full, ids, companyNames, totalVisits, completedVisits);

    Map<String, Object> binds = new Map<String, Object>{ 'ids' => ids };
    String soql =
      'SELECT Id, Name, External_Id_Clean_Region__c, Speciality__r.Name, Speciality_English__c, ' +
      'Category__c, Region__c, Area__c, BillingStreet, BillingCity, ' +
      'Contact_Person__c, Contact_Person_Title__c, Contact_Person_Mobile__c ' +
      'FROM Account WHERE Id IN :ids' +
      andClause(filter.clause('', binds)) +
      andClause(vis.clause('Id', 'Category__c'));
    vis.addBinds(binds);

    for (Account acc : (List<Account>) Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE)) {
      CustomerPerformanceController.AccountRow row = new CustomerPerformanceController.AccountRow();
      row.accountId = acc.Id;
      row.accountName = acc.Name;
      row.cleanRegion = acc.External_Id_Clean_Region__c;
      row.specialty = acc.Speciality__r != null && String.isNotBlank(acc.Speciality__r.Name)
        ? acc.Speciality__r.Name
        : acc.Speciality_English__c;
      row.category = acc.Category__c;
      row.address = joinDistinct(new List<String>{ acc.BillingStreet, acc.BillingCity, acc.Area__c, acc.Region__c });
      row.contactPerson = acc.Contact_Person__c;
      row.contactTitle = acc.Contact_Person_Title__c;
      row.contactMobile = acc.Contact_Person_Mobile__c;
      row.totalVisits = totalVisits.containsKey(acc.Id) ? totalVisits.get(acc.Id) : 0;
      row.completedVisits = completedVisits.containsKey(acc.Id) ? completedVisits.get(acc.Id) : 0;
      row.territoryManagerIds = territoryByAccount.containsKey(acc.Id)
        ? new List<Id>(territoryByAccount.get(acc.Id))
        : new List<Id>();
      row.accountManagerIds = accountMgrByAccount.containsKey(acc.Id)
        ? new List<Id>(accountMgrByAccount.get(acc.Id))
        : new List<Id>();
      result.rows.add(row);
    }
    return result;
  }

  /**
   * Reps currently assigned to each account, from Assigned_User__c (AU-Commission): active
   * assignments of active users, Territory Managers and Account Managers kept apart.
   * With a company selected, only assignments whose Company__c is that company count
   * (the user's CompanyName when Company__c is blank).
   */
  private static void loadAssignedReps(
    Set<Id> ids,
    Set<String> companyNames,
    Map<Id, Set<Id>> territoryByAccount,
    Map<Id, Set<Id>> accountMgrByAccount
  ) {
    Map<String, Object> binds = new Map<String, Object>{
      'ids' => ids,
      'repTypes' => new List<String>{
        CustomerPerformanceTeamService.AU_TERRITORY_MANAGER,
        CustomerPerformanceTeamService.AU_ACCOUNT_MANAGER
      }
    };
    String soql =
      'SELECT Account__c, User__c, Type__c FROM Assigned_User__c ' +
      'WHERE Account__c IN :ids AND User__c != NULL AND User__r.IsActive = TRUE ' +
      'AND Status__c != \'Inactive\' AND Type__c IN :repTypes';
    if (companyNames != null) {
      soql += ' AND (Company__c IN :companyNames OR (Company__c = NULL AND User__r.CompanyName IN :companyNames))';
      binds.put('companyNames', companyNames);
    }
    for (Assigned_User__c au : (List<Assigned_User__c>) Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE)) {
      addTo(
        au.Type__c == CustomerPerformanceTeamService.AU_TERRITORY_MANAGER ? territoryByAccount : accountMgrByAccount,
        au.Account__c,
        au.User__c
      );
    }
  }

  /**
   * Visit__c per account in the period: total (cancelled excluded) and Completed. With a company
   * selected, only visits of that company count: Visit Company__c, or the visiting user's
   * CompanyName when Company__c is blank.
   */
  private static void loadVisitCounts(
    Period full,
    Set<Id> ids,
    Set<String> companyNames,
    Map<Id, Integer> totals,
    Map<Id, Integer> completed
  ) {
    Map<String, Object> binds = new Map<String, Object>{
      'ids' => ids,
      'startAt' => Datetime.newInstance(full.firstDay(), Time.newInstance(0, 0, 0, 0)),
      'endAt' => Datetime.newInstance(full.endExclusive(), Time.newInstance(0, 0, 0, 0))
    };
    String soql =
      'SELECT Account__c acc, Status__c st, COUNT(Id) c FROM Visit__c ' +
      'WHERE Account__c IN :ids AND Visit_Date__c >= :startAt AND Visit_Date__c < :endAt ' +
      'AND Status__c != \'Cancelled\'';
    if (companyNames != null) {
      soql += ' AND (Company__c IN :companyNames OR (Company__c = NULL AND Assigned_To__r.CompanyName IN :companyNames))';
      binds.put('companyNames', companyNames);
    }
    soql += ' GROUP BY Account__c, Status__c';
    // Assigned to a list: a SOQL for-loop over an aggregate fails past 2,000 groups.
    List<AggregateResult> groups = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
    for (AggregateResult ar : groups) {
      Id accountId = (Id) ar.get('acc');
      Integer c = (Integer) ar.get('c');
      totals.put(accountId, (totals.containsKey(accountId) ? totals.get(accountId) : 0) + c);
      if ((String) ar.get('st') == 'Completed') {
        completed.put(accountId, (completed.containsKey(accountId) ? completed.get(accountId) : 0) + c);
      }
    }
  }

  /**
   * Accounts covered by the selected AM and/or PM team (intersection when both are set);
   * null when neither filter is set. Fills result.scopeLabel when a result is passed.
   */
  private static Set<Id> resolveScope(
    CustomerPerformanceController.ReportRequest request,
    List<CustomerPerformanceTeamService.Assignment> assignments,
    CustomerPerformanceController.ReportResult result
  ) {
    if (request.amUserId == null && request.pmUserId == null) {
      return null;
    }
    CustomerPerformanceTeamService.TeamIndex index = CustomerPerformanceTeamService.buildIndex(assignments);
    Set<Id> scope = null;
    List<String> labels = new List<String>();
    if (request.amUserId != null) {
      scope = accountsForTeam(
        assignments,
        CustomerPerformanceTeamService.resolveTeam(index, CustomerPerformanceTeamService.SIDE_AM, request.amUserId)
      );
      labels.add('AM: ' + nameOr(CustomerPerformanceTeamService.userName(index, request.amUserId)));
    }
    if (request.pmUserId != null) {
      Set<Id> pmScope = accountsForTeam(
        assignments,
        CustomerPerformanceTeamService.resolveTeam(index, CustomerPerformanceTeamService.SIDE_PM, request.pmUserId)
      );
      if (scope == null) {
        scope = pmScope;
      } else {
        scope.retainAll(pmScope);
      }
      labels.add('PM: ' + nameOr(CustomerPerformanceTeamService.userName(index, request.pmUserId)));
    }
    if (result != null) {
      result.scopeLabel = String.join(labels, ' · ');
    }
    return scope;
  }

  private static Set<Id> accountsForTeam(List<CustomerPerformanceTeamService.Assignment> assignments, Set<Id> team) {
    Set<Id> accountIds = new Set<Id>();
    if (team == null) {
      return accountIds;
    }
    for (CustomerPerformanceTeamService.Assignment a : assignments) {
      if (team.contains(a.userId)) {
        accountIds.add(a.accountId);
      }
    }
    return accountIds;
  }

  // ---------------------------------------------------------------- account filters

  /** Account-level conditions from the request; {p} is replaced by the path to Account. */
  @TestVisible
  private class AccountFilter {
    List<String> conditions = new List<String>();
    Map<String, Object> values = new Map<String, Object>();
    List<String> labels = new List<String>();

    void add(String condition, String bindName, Object value, String label) {
      conditions.add(condition);
      values.put(bindName, value);
      labels.add(label);
    }

    /** Conditions for the given path to Account ('' on Account, 'Account__r.' on ATR); null when none. */
    String clause(String prefix, Map<String, Object> binds) {
      if (conditions.isEmpty()) {
        return null;
      }
      binds.putAll(values);
      List<String> parts = new List<String>();
      for (String c : conditions) {
        parts.add(c.replace('{p}', prefix));
      }
      return String.join(parts, ' AND ');
    }
  }

  private static AccountFilter buildAccountFilter(CustomerPerformanceController.ReportRequest r) {
    AccountFilter f = new AccountFilter();
    if (r.accountType == ACCOUNT_TYPE_PM) {
      f.add('{p}AccountType__c = :fDrLead', 'fDrLead', DR_LEAD, 'PM accounts (Dr Lead)');
    } else if (r.accountType == ACCOUNT_TYPE_AM) {
      f.add('({p}AccountType__c != :fDrLead OR {p}AccountType__c = NULL)', 'fDrLead', DR_LEAD, 'AM accounts');
    }
    addEquals(f, '{p}Region__c', 'fRegion', r.region, 'Region');
    addEquals(f, '{p}Area__c', 'fArea', r.area, 'Area');
    addEquals(f, '{p}Category__c', 'fCategory', r.category, 'Category');
    addEquals(f, '{p}Class__c', 'fClass', r.accountClass, 'Class');
    addEquals(f, '{p}Al_Mokhtabar_Class__c', 'fMkClass', r.mokhtabarClass, 'Mokhtabar Class');
    addEquals(f, '{p}Al_Borg_Class__c', 'fBorgClass', r.borgClass, 'Borg Class');
    addEquals(f, '{p}Al_Borg_Scan_Class__c', 'fBorgScanClass', r.borgScanClass, 'Borg Scan Class');
    if (r.specialtyId != null) {
      List<Speciality__c> s = [SELECT Name FROM Speciality__c WHERE Id = :r.specialtyId LIMIT 1];
      f.add('{p}Speciality__c = :fSpecialty', 'fSpecialty', r.specialtyId,
        'Specialty: ' + (s.isEmpty() ? 'Unknown' : s[0].Name));
    }
    addListed(f, '{p}Mokhtabar_Listed__c', 'fMkListed', r.mokhtabarListed, 'Mokhtabar');
    addListed(f, '{p}Borg_Listed__c', 'fBorgListed', r.borgListed, 'Borg');
    addListed(f, '{p}BorgScan_Listed__c', 'fBorgScanListed', r.borgScanListed, 'BorgScan');
    return f;
  }

  private static void addEquals(AccountFilter f, String field, String bindName, String value, String label) {
    if (String.isNotBlank(value)) {
      f.add(field + ' = :' + bindName, bindName, value.trim(), label + ': ' + value.trim());
    }
  }

  private static void addListed(AccountFilter f, String field, String bindName, String value, String brand) {
    if (value == LISTED_YES || value == LISTED_NO) {
      Boolean listed = value == LISTED_YES;
      f.add(field + ' = :' + bindName, bindName, listed, brand + (listed ? ' listed' : ' not listed'));
    }
  }

  private static String andClause(String condition) {
    return String.isBlank(condition) ? '' : ' AND ' + condition;
  }

  // ---------------------------------------------------------------- aggregation

  // Metric slots. Each slot is the sum of one or more ATR fields, depending on the company.
  private static final Integer S_WALK_REV = 0;
  private static final Integer S_CORP_REV = 1;
  private static final Integer S_WALK_VIS = 2;
  private static final Integer S_CORP_VIS = 3;
  private static final Integer S_WALK_TST = 4;
  private static final Integer S_CORP_TST = 5;
  private static final Integer S_WALK_REV_T = 6;
  private static final Integer S_CORP_REV_T = 7;
  private static final Integer S_WALK_VIS_T = 8;
  private static final Integer S_CORP_VIS_T = 9;
  private static final Integer S_WALK_TST_T = 10;
  private static final Integer S_CORP_TST_T = 11;
  private static final Integer S_TOTAL_REV = 12; // no-split fallbacks
  private static final Integer S_TOTAL_VIS = 13;
  private static final Integer S_TOTAL_TST = 14;

  /** The ATR fields to SUM for a company and which of them make up each slot. */
  @TestVisible
  private class MetricLayout {
    List<String> fields = new List<String>();
    List<List<Integer>> slotFields = new List<List<Integer>>();

    MetricLayout(String company) {
      Map<String, Integer> position = new Map<String, Integer>();
      for (List<String> slot : slotsFor(company)) {
        List<Integer> idx = new List<Integer>();
        for (String field : slot) {
          if (!position.containsKey(field)) {
            position.put(field, fields.size());
            fields.add(field);
          }
          idx.add(position.get(field));
        }
        slotFields.add(idx);
      }
    }
  }

  private static List<List<String>> slotsFor(String company) {
    if (company == COMPANY_ALL) {
      return new List<List<String>>{
        new List<String>{ 'Walkin_Revenue__c' },
        new List<String>{ 'Corporate_Revenue__c' },
        new List<String>{ 'TotalWalkInVisits__c' },
        new List<String>{ 'TotalCorporateVisits__c' },
        new List<String>{ 'TotalWalkInTests__c' },
        new List<String>{ 'TotalCorporateTests__c' },
        WALK_IN_REVENUE_TARGET,
        CORP_REVENUE_TARGET,
        WALK_IN_VISIT_TARGET,
        CORP_VISIT_TARGET,
        WALK_IN_TEST_TARGET,
        CORP_TEST_TARGET,
        new List<String>(),
        TOTAL_VISITS,
        new List<String>{ 'Number_of_Tests__c' }
      };
    }
    String b = BRAND_PREFIX.get(company);
    return new List<List<String>>{
      new List<String>{ b + 'WalkInRevenue__c' },
      new List<String>{ b + 'CorporateRevenue__c' },
      new List<String>{ b + 'WalkInVisits__c' },
      new List<String>{ b + 'CorporateVisits__c' },
      new List<String>{ b + 'WalkInTests__c' },
      new List<String>{ b + 'CorporateTests__c' },
      new List<String>{ b + 'WalkInRevenueTarget__c' },
      new List<String>{ b + 'CorporateRevenueTarget__c' },
      new List<String>{ b + 'WalkInVisitsTarget__c' },
      new List<String>{ b + 'CorporateVisitsTarget__c' },
      new List<String>{ b + 'WalkInTestsTarget__c' },
      new List<String>{ b + 'CorporateTestsTarget__c' },
      new List<String>{ BRAND_TOTAL_REVENUE.get(company) },
      new List<String>{ BRAND_TOTAL_VISITS.get(company) },
      new List<String>{ BRAND_TOTAL_TESTS.get(company) }
    };
  }

  /**
   * One GROUP BY Account__c aggregate over the period. Per-group work is kept to array reads:
   * with ~4-5k groups per query, map-based processing cost several seconds of CPU.
   */
  private static void aggregate(
    Period period,
    Set<Id> scope,
    AccountFilter filter,
    CustomerPerformanceVisibility.Scope vis,
    MetricLayout layout,
    Map<Id, AccountAgg> aggs,
    Boolean isCurrent
  ) {
    Integer n = layout.fields.size();
    List<String> aliases = new List<String>();
    List<String> selects = new List<String>{ 'Account__c acc' };
    for (Integer i = 0; i < n; i++) {
      aliases.add('s' + i);
      selects.add('SUM(' + layout.fields[i] + ') s' + i);
    }
    Map<String, Object> binds = new Map<String, Object>();
    String soql =
      'SELECT ' + String.join(selects, ', ') +
      ' FROM AccountTargetRevenue__c' +
      ' WHERE Type__c = \'Month\' AND Account__c != NULL AND (' + period.clause() + ')';
    if (scope != null) {
      soql += ' AND Account__c IN :scope';
      binds.put('scope', scope);
    }
    soql += andClause(filter.clause('Account__r.', binds));
    soql += andClause(vis.clause('Account__c', 'Account__r.Category__c'));
    vis.addBinds(binds);
    soql += ' GROUP BY Account__c';

    // Assign to a list: a SOQL for-loop over an aggregate uses queryMore, which fails past 2,000 groups.
    List<AggregateResult> results = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
    Integer slotCount = layout.slotFields.size();
    for (AggregateResult ar : results) {
      List<Decimal> v = new List<Decimal>();
      Boolean hasValue = false;
      for (Integer i = 0; i < n; i++) {
        Decimal d = (Decimal) ar.get(aliases[i]);
        if (d == null) {
          d = 0;
        } else if (d != 0) {
          hasValue = true;
        }
        v.add(d);
      }
      if (!hasValue) {
        continue;
      }
      List<Decimal> slots = new List<Decimal>();
      for (Integer s = 0; s < slotCount; s++) {
        Decimal total = 0;
        for (Integer idx : layout.slotFields[s]) {
          total += v[idx];
        }
        slots.add(total);
      }
      Id accountId = (Id) ar.get('acc');
      AccountAgg agg = aggs.get(accountId);
      if (agg == null) {
        agg = new AccountAgg();
        aggs.put(accountId, agg);
      }
      agg.add(slots, isCurrent);
    }
  }

  private class Bucket {
    Decimal revenue = 0;
    Decimal revenueTarget = 0;
    Decimal visits = 0;
    Decimal visitTarget = 0;
    Decimal tests = 0;
    Decimal testTarget = 0;

    void add(Decimal rev, Decimal revTarget, Decimal vis, Decimal visTarget, Decimal tst, Decimal tstTarget) {
      revenue += rev;
      revenueTarget += revTarget;
      visits += vis;
      visitTarget += visTarget;
      tests += tst;
      testTarget += tstTarget;
    }

    Boolean isEmpty() {
      return revenue == 0 && revenueTarget == 0 && visits == 0 && visitTarget == 0 && tests == 0 && testTarget == 0;
    }

    CustomerPerformanceController.Metrics toDto() {
      CustomerPerformanceController.Metrics m = new CustomerPerformanceController.Metrics();
      m.revenue = revenue.setScale(2, RoundingMode.HALF_UP);
      m.revenueTarget = revenueTarget.setScale(2, RoundingMode.HALF_UP);
      m.visits = visits;
      m.visitTarget = visitTarget;
      m.tests = tests;
      m.testTarget = testTarget;
      return m;
    }
  }

  private class AccountAgg {
    Map<String, Bucket> current = newBuckets();
    Map<String, Bucket> lastYear = newBuckets();
    // Fallbacks for "All": totals when there is no walk-in/corporate split.
    List<Decimal> curTotals = new List<Decimal>{ 0, 0, 0 };
    List<Decimal> lyTotals = new List<Decimal>{ 0, 0, 0 };

    void add(List<Decimal> s, Boolean isCurrent) {
      Map<String, Bucket> target = isCurrent ? current : lastYear;
      target.get(TYPE_WALK_IN).add(
        s[S_WALK_REV], s[S_WALK_REV_T], s[S_WALK_VIS], s[S_WALK_VIS_T], s[S_WALK_TST], s[S_WALK_TST_T]
      );
      target.get(TYPE_CORPORATE).add(
        s[S_CORP_REV], s[S_CORP_REV_T], s[S_CORP_VIS], s[S_CORP_VIS_T], s[S_CORP_TST], s[S_CORP_TST_T]
      );
      target.get(TYPE_ALL).add(
        s[S_WALK_REV] + s[S_CORP_REV],
        s[S_WALK_REV_T] + s[S_CORP_REV_T],
        s[S_WALK_VIS] + s[S_CORP_VIS],
        s[S_WALK_VIS_T] + s[S_CORP_VIS_T],
        s[S_WALK_TST] + s[S_CORP_TST],
        s[S_WALK_TST_T] + s[S_CORP_TST_T]
      );
      List<Decimal> totals = isCurrent ? curTotals : lyTotals;
      totals[0] += s[S_TOTAL_REV];
      totals[1] += s[S_TOTAL_VIS];
      totals[2] += s[S_TOTAL_TST];
    }

    /** Applies the no-split fallback to the "All" buckets once all rows are in. */
    void finish() {
      applyFallback(current.get(TYPE_ALL), curTotals);
      applyFallback(lastYear.get(TYPE_ALL), lyTotals);
    }

    Boolean hasData(String customerType) {
      return !current.get(customerType).isEmpty() || !lastYear.get(customerType).isEmpty();
    }
  }

  /**
   * In 2026 data the walk-in + corporate split equals the totals exactly; 2025 rows mostly have
   * only totals, with a few stray split values. So "All" takes the total whenever it is larger
   * than the split (checked per account over the whole window, not only when the split is 0).
   */
  private static void applyFallback(Bucket all, List<Decimal> totals) {
    all.revenue = largerOf(all.revenue, totals[0]);
    all.visits = largerOf(all.visits, totals[1]);
    all.tests = largerOf(all.tests, totals[2]);
  }

  private static Decimal largerOf(Decimal split, Decimal total) {
    return total != 0 && total.abs() > split.abs() ? total : split;
  }

  private static Map<String, Bucket> newBuckets() {
    return new Map<String, Bucket>{
      TYPE_ALL => new Bucket(),
      TYPE_WALK_IN => new Bucket(),
      TYPE_CORPORATE => new Bucket()
    };
  }

  // ---------------------------------------------------------------- periods

  @TestVisible
  private class MonthKey {
    Integer year;
    Integer month;

    MonthKey(Integer year, Integer month) {
      this.year = year;
      this.month = month;
    }

    MonthKey plusMonths(Integer n) {
      Date d = Date.newInstance(year, month, 1).addMonths(n);
      return new MonthKey(d.year(), d.month());
    }

    String value() {
      return monthValue(year, month);
    }

    String label() {
      return Datetime.newInstance(Date.newInstance(year, month, 1), Time.newInstance(0, 0, 0, 0)).format('MMM yyyy');
    }

    Integer ordinal() {
      return year * 12 + (month - 1);
    }

    Date firstDay() {
      return Date.newInstance(year, month, 1);
    }
  }

  private static String monthValue(Integer year, Integer month) {
    return String.valueOf(year) + '-' + (month < 10 ? '0' : '') + String.valueOf(month);
  }

  @TestVisible
  private static MonthKey parseMonth(String raw) {
    if (String.isBlank(raw) || !Pattern.matches('\\d{4}-\\d{2}', raw.trim())) {
      throw auraError('Month must be in YYYY-MM format.');
    }
    List<String> parts = raw.trim().split('-');
    Integer month = Integer.valueOf(parts[1]);
    if (month < 1 || month > 12) {
      throw auraError('Month must be between 01 and 12.');
    }
    return new MonthKey(Integer.valueOf(parts[0]), month);
  }

  @TestVisible
  private class Period {
    List<MonthKey> months = new List<MonthKey>();
    Set<String> keys = new Set<String>();

    void addMonth(MonthKey mk) {
      if (keys.add(mk.value())) {
        months.add(mk);
      }
    }

    Period shiftYears(Integer years) {
      Period shifted = new Period();
      for (MonthKey mk : months) {
        shifted.addMonth(new MonthKey(mk.year + years, mk.month));
      }
      return shifted;
    }

    /** SOQL clause on Year__c / Month__c built only from parsed integers. */
    String clause() {
      Map<Integer, List<String>> monthsByYear = new Map<Integer, List<String>>();
      List<Integer> yearOrder = new List<Integer>();
      for (MonthKey mk : months) {
        if (!monthsByYear.containsKey(mk.year)) {
          monthsByYear.put(mk.year, new List<String>());
          yearOrder.add(mk.year);
        }
        monthsByYear.get(mk.year).add(String.valueOf(mk.month));
      }
      List<String> parts = new List<String>();
      for (Integer y : yearOrder) {
        parts.add('(Year__c = ' + y + ' AND Month__c IN (' + String.join(monthsByYear.get(y), ',') + '))');
      }
      return String.join(parts, ' OR ');
    }

    String label() {
      if (months.isEmpty()) {
        return '';
      }
      MonthKey first = months[0];
      MonthKey last = months[months.size() - 1];
      return first.value() == last.value() ? first.label() : first.label() + ' – ' + last.label();
    }

    /** First day of the first month (months are contiguous and in order). */
    Date firstDay() {
      return months[0].firstDay();
    }

    /** First day after the last month. */
    Date endExclusive() {
      return months[months.size() - 1].firstDay().addMonths(1);
    }
  }

  // Kept outside the inner class: Apex inner classes cannot declare static methods.
  @TestVisible
  private static Period buildPeriod(String fromMonth, String toMonth) {
    MonthKey fromKey = parseMonth(fromMonth);
    MonthKey toKey = parseMonth(toMonth);
    if (fromKey.ordinal() > toKey.ordinal()) {
      throw auraError('From month must be on or before To month.');
    }
    Integer span = toKey.ordinal() - fromKey.ordinal() + 1;
    if (span > MAX_RANGE_MONTHS) {
      throw auraError('Select a range of ' + MAX_RANGE_MONTHS + ' months or fewer.');
    }
    Period p = new Period();
    for (Integer i = 0; i < span; i++) {
      p.addMonth(fromKey.plusMonths(i));
    }
    return p;
  }

  /** The requested months, which must sit inside the full range and number at most CHUNK_MONTHS. */
  private static Period chunkOf(Period full, List<String> months) {
    if (months == null || months.isEmpty()) {
      throw auraError('No months requested.');
    }
    Period chunk = new Period();
    for (String raw : months) {
      MonthKey mk = parseMonth(raw);
      if (!full.keys.contains(mk.value())) {
        throw auraError('Month ' + mk.value() + ' is outside the selected range.');
      }
      chunk.addMonth(mk);
    }
    if (chunk.months.size() > CHUNK_MONTHS) {
      throw auraError('Request at most ' + CHUNK_MONTHS + ' months at a time.');
    }
    return chunk;
  }

  // ---------------------------------------------------------------- helpers

  private static String normalizeType(String customerType) {
    return TYPE_LABELS.containsKey(customerType) ? customerType : TYPE_ALL;
  }

  private static String normalizeCompany(String company) {
    return company != null && COMPANY_LABELS.containsKey(company) ? company : COMPANY_ALL;
  }

  private static List<CustomerPerformanceController.FilterOption> picklistOptions(Schema.SObjectField field) {
    List<CustomerPerformanceController.FilterOption> out = new List<CustomerPerformanceController.FilterOption>();
    for (Schema.PicklistEntry pe : field.getDescribe().getPicklistValues()) {
      if (pe.isActive()) {
        out.add(opt(pe.getValue(), pe.getLabel(), null));
      }
    }
    return out;
  }

  private static void addTo(Map<Id, Set<Id>> target, Id key, Id value) {
    if (!target.containsKey(key)) {
      target.put(key, new Set<Id>());
    }
    target.get(key).add(value);
  }

  private static String joinDistinct(List<String> values) {
    List<String> out = new List<String>();
    Set<String> seen = new Set<String>();
    for (String v : values) {
      if (String.isBlank(v)) {
        continue;
      }
      String t = v.trim();
      if (seen.add(t.toLowerCase())) {
        out.add(t);
      }
    }
    return String.join(out, ', ');
  }

  /** AuraHandledException whose getMessage() returns the text (not "Script-thrown exception"). */
  public static AuraHandledException auraError(String message) {
    AuraHandledException e = new AuraHandledException(message);
    e.setMessage(message);
    return e;
  }

  private static String nameOr(String name) {
    return String.isBlank(name) ? 'Unknown user' : name;
  }

  private static CustomerPerformanceController.FilterOption opt(String value, String label, String subLabel) {
    CustomerPerformanceController.FilterOption o = new CustomerPerformanceController.FilterOption();
    o.value = value;
    o.label = label;
    o.subLabel = subLabel;
    return o;
  }
}