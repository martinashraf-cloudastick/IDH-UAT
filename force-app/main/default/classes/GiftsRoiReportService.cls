/**
 * Gifts ROI: cascade filters, Visit + Account Activity events, ATR revenue windows.
 */
public with sharing class GiftsRoiReportService {
  private static final String CAT_EDC = 'EDC';
  private static final String CAT_NRD = 'NRD';
  private static final String CAT_GROUP_MEETING = 'GROUP_MEETING';
  private static final String CAT_TRIP = 'TRIP';
  private static final String CAT_BIG_EVENT = 'BIG_EVENT';
  private static final String CAT_PROMOCODE = 'PROMOCODE';
  private static final String CAT_GIVEAWAY = 'GIVEAWAY';
  private static final String CAT_VOUCHER = 'VOUCHER';

  private static final String BAND_LT_1000 = 'LT_1000';
  private static final String BAND_1000_2000 = 'B_1000_2000';
  private static final String BAND_2000_3000 = 'B_2000_3000';
  private static final String BAND_GT_3000 = 'GT_3000';

  private static final Map<String, String> CATEGORY_LABELS = new Map<String, String>{
    CAT_EDC => 'EDC',
    CAT_NRD => 'NRD',
    CAT_GROUP_MEETING => 'Group Meeting',
    CAT_TRIP => 'Trip',
    CAT_BIG_EVENT => 'Big Event',
    CAT_PROMOCODE => 'Promocode',
    CAT_GIVEAWAY => 'Giveaway',
    CAT_VOUCHER => 'Voucher'
  };

  private class GiftEvent {
    Id accountId;
    Decimal cost;
    String voucherName;
    Decimal voucherValue;
  }

  private class MonthKey {
    Integer year;
    Integer month;
    MonthKey(Integer year, Integer month) {
      this.year = year;
      this.month = month;
    }
    String value() {
      return String.valueOf(year) + '-' + (month < 10 ? '0' : '') + String.valueOf(month);
    }
  }

  public static GiftsRoiReportController.FilterOptionsResult getFilterOptions(Boolean canViewTeam) {
    GiftsRoiReportController.FilterOptionsResult result =
      new GiftsRoiReportController.FilterOptionsResult();
    result.canViewTeam = canViewTeam == true;
    result.monthOptions = buildMonthOptions();
    result.defaultMonthValue = monthValue(Date.today().year(), Date.today().month());
    result.categoryOptions = buildCategoryOptions();
    result.defaultCategory = CAT_VOUCHER;
    result.accountOptions = GiftsRoiReportTeamQuery.loadAccountFilterOptions();

    if (result.canViewTeam) {
      result.companyOptions = GiftsRoiReportTeamQuery.loadCompanyFilterOptions();
      result.businessSegmentOptions = GiftsRoiReportTeamQuery.loadBusinessSegmentFilterOptions();
    } else {
      result.companyOptions = new List<GiftsRoiReportController.FilterOption>();
      result.businessSegmentOptions = new List<GiftsRoiReportController.FilterOption>();
    }
    return result;
  }

  public static GiftsRoiReportController.CascadeOptionsResult getCascadeOptions(String category) {
    GiftsRoiReportController.CascadeOptionsResult result =
      new GiftsRoiReportController.CascadeOptionsResult();
    result.voucherNameOptions = new List<GiftsRoiReportController.FilterOption>();
    result.valueBandOptions = new List<GiftsRoiReportController.FilterOption>();
    result.showVoucherName = CAT_VOUCHER.equals(category);
    result.showValueBand = CAT_VOUCHER.equals(category);

    if (result.showVoucherName) {
      result.voucherNameOptions.add(opt('Amazon', 'Amazon'));
      result.voucherNameOptions.add(opt('Noon', 'Noon'));
      result.voucherNameOptions.add(opt('Jumia', 'Jumia'));
      result.voucherNameOptions.add(opt('Other', 'Other'));
    }
    if (result.showValueBand) {
      result.valueBandOptions.add(opt(BAND_LT_1000, '< 1000'));
      result.valueBandOptions.add(opt(BAND_1000_2000, '1000 ~ 2000'));
      result.valueBandOptions.add(opt(BAND_2000_3000, '2000 ~ 3000'));
      result.valueBandOptions.add(opt(BAND_GT_3000, '> 3000'));
    }
    return result;
  }

  public static GiftsRoiReportController.ReportResult getReport(
    GiftsRoiReportController.ReportRequest request,
    Boolean canViewTeam
  ) {
    validateRequest(request);

    MonthKey selected = parseMonth(request.monthValue);
    Set<Id> ownerIds = resolveOwnerIds(request.company, request.businessSegment, canViewTeam);

    List<GiftEvent> events = loadEvents(
      selected,
      request.category,
      request.voucherName,
      request.valueBand,
      ownerIds
    );
    if (request.accountId != null) {
      events = filterEventsForAccount(events, request.accountId);
    }

    Set<Id> accountIds = new Set<Id>();
    Decimal cost = 0;
    for (GiftEvent ev : events) {
      if (ev.accountId == null) {
        continue;
      }
      accountIds.add(ev.accountId);
      cost += ev.cost == null ? 0 : ev.cost;
    }

    List<MonthKey> beforeKeys = relativeMonths(selected, -3, -1);
    List<MonthKey> afterKeys = relativeMonths(selected, 1, 3);
    List<MonthKey> afterLyKeys = new List<MonthKey>();
    for (MonthKey mk : afterKeys) {
      afterLyKeys.add(new MonthKey(mk.year - 1, mk.month));
    }

    List<MonthKey> chartKeys = relativeMonths(selected, -6, 6);
    Set<Integer> yearsNeeded = new Set<Integer>();
    for (MonthKey mk : beforeKeys) {
      yearsNeeded.add(mk.year);
    }
    for (MonthKey mk : afterKeys) {
      yearsNeeded.add(mk.year);
    }
    for (MonthKey mk : afterLyKeys) {
      yearsNeeded.add(mk.year);
    }
    for (MonthKey mk : chartKeys) {
      yearsNeeded.add(mk.year);
    }

    Map<String, Map<Id, Decimal>> revenueByMonthAccount = loadAtrRevenue(accountIds, yearsNeeded);

    GiftsRoiReportController.ReportResult result = new GiftsRoiReportController.ReportResult();
    result.accountCount = accountIds.size();
    result.cost = cost.setScale(2, RoundingMode.HALF_UP);
    result.avgRevenueBefore = avgWindowRevenue(accountIds, beforeKeys, revenueByMonthAccount);
    result.avgRevenueAfter = avgWindowRevenue(accountIds, afterKeys, revenueByMonthAccount);
    result.avgRevenueAfterLy = avgWindowRevenue(accountIds, afterLyKeys, revenueByMonthAccount);
    result.growthPct = growthPct(result.avgRevenueBefore, result.avgRevenueAfter);
    result.growthPctVsLy = growthPct(result.avgRevenueAfterLy, result.avgRevenueAfter);
    result.selectedMonthLabel = monthLabel(selected);
    result.categoryLabel = categoryLabel(request);
    result.chartPoints = buildChartPoints(selected, chartKeys, accountIds, revenueByMonthAccount);
    return result;
  }

  private static void validateRequest(GiftsRoiReportController.ReportRequest request) {
    if (String.isBlank(request.monthValue) || String.isBlank(request.category)) {
      throw new AuraHandledException('Month and category are required.');
    }
    if (!CATEGORY_LABELS.containsKey(request.category)) {
      throw new AuraHandledException('Unknown category.');
    }
    if (CAT_VOUCHER.equals(request.category)) {
      if (String.isBlank(request.voucherName) || String.isBlank(request.valueBand)) {
        throw new AuraHandledException('Voucher name and value band are required for Voucher.');
      }
    }
  }

  private static List<GiftEvent> loadEvents(
    MonthKey selected,
    String category,
    String voucherName,
    String valueBand,
    Set<Id> ownerIds
  ) {
    Date monthStart = Date.newInstance(selected.year, selected.month, 1);
    Date monthEnd = monthStart.addMonths(1).addDays(-1);
    Datetime visitStart = Datetime.newInstance(monthStart, Time.newInstance(0, 0, 0, 0));
    Datetime visitEnd = Datetime.newInstance(monthEnd.addDays(1), Time.newInstance(0, 0, 0, 0));

    List<GiftEvent> events = new List<GiftEvent>();
    events.addAll(
      mapVisits(
        queryVisits(visitStart, visitEnd, category, voucherName, ownerIds),
        category,
        voucherName,
        valueBand
      )
    );
    events.addAll(
      mapActivities(
        queryActivities(monthStart, monthEnd, category, voucherName, ownerIds),
        category,
        voucherName,
        valueBand
      )
    );
    return events;
  }

  private static List<Visit__c> queryVisits(
    Datetime visitStart,
    Datetime visitEnd,
    String category,
    String voucherName,
    Set<Id> ownerIds
  ) {
    String soql =
      'SELECT Id, Account__c, Activity_Type__c, Gift_Type__c, Voucher_Name__c, ' +
      'total_voucher_value_of_Voucher__c, OwnerId, Visit_Date__c ' +
      'FROM Visit__c ' +
      'WHERE Account__c != NULL ' +
      'AND Visit_Date__c >= :visitStart AND Visit_Date__c < :visitEnd ';
    if (ownerIds != null) {
      soql += 'AND OwnerId IN :ownerIds ';
    }
    soql += categoryWhereClause(category, voucherName, false);
    soql += ' LIMIT 10000';
    return Database.query(soql);
  }

  private static List<Account_Activity__c> queryActivities(
    Date monthStart,
    Date monthEnd,
    String category,
    String voucherName,
    Set<Id> ownerIds
  ) {
    String soql =
      'SELECT Id, Account__c, Activity_Type__c, Gift_Type__c, Voucher_Name__c, ' +
      'total_voucher_value_of_Voucher__c, Gift_Status__c, OwnerId, Activity_Date__c ' +
      'FROM Account_Activity__c ' +
      'WHERE Account__c != NULL ' +
      'AND Activity_Date__c >= :monthStart AND Activity_Date__c <= :monthEnd ';
    if (ownerIds != null) {
      soql += 'AND OwnerId IN :ownerIds ';
    }
    soql += categoryWhereClause(category, voucherName, true);
    soql += ' LIMIT 10000';
    return Database.query(soql);
  }

  private static String categoryWhereClause(String category, String voucherName, Boolean isActivity) {
    if (CAT_EDC.equals(category)) {
      return 'AND Activity_Type__c = \'EDC\' ';
    }
    if (CAT_NRD.equals(category)) {
      return 'AND Activity_Type__c = \'NRD\' ';
    }
    if (CAT_GROUP_MEETING.equals(category)) {
      return 'AND Activity_Type__c = \'Group Meeting\' ';
    }
    if (CAT_TRIP.equals(category)) {
      return 'AND Activity_Type__c = \'Trip\' ';
    }
    if (CAT_BIG_EVENT.equals(category)) {
      return 'AND Activity_Type__c = \'Big event\' ';
    }
    if (CAT_PROMOCODE.equals(category)) {
      return 'AND (Activity_Type__c = \'Promocode\' OR Gift_Type__c = \'Promo code\') ';
    }
    if (CAT_GIVEAWAY.equals(category)) {
      return 'AND Gift_Type__c = \'Giveaway\' ';
    }
    if (CAT_VOUCHER.equals(category)) {
      String clause =
        'AND Gift_Type__c IN (\'Voucher\', \'Voucher  for Class A&B\') ' +
        'AND Voucher_Name__c = :voucherName ';
      if (isActivity) {
        clause += 'AND (Gift_Status__c = \'Delivered\' OR Gift_Status__c = NULL) ';
      }
      return clause;
    }
    return 'AND Id = null ';
  }

  private static List<GiftEvent> mapVisits(
    List<Visit__c> rows,
    String category,
    String voucherName,
    String valueBand
  ) {
    List<GiftEvent> out = new List<GiftEvent>();
    for (Visit__c row : rows) {
      GiftEvent ev = toEvent(
        row.Account__c,
        row.total_voucher_value_of_Voucher__c,
        row.Voucher_Name__c,
        category,
        valueBand
      );
      if (ev != null) {
        out.add(ev);
      }
    }
    return out;
  }

  private static List<GiftEvent> mapActivities(
    List<Account_Activity__c> rows,
    String category,
    String voucherName,
    String valueBand
  ) {
    List<GiftEvent> out = new List<GiftEvent>();
    for (Account_Activity__c row : rows) {
      GiftEvent ev = toEvent(
        row.Account__c,
        row.total_voucher_value_of_Voucher__c,
        row.Voucher_Name__c,
        category,
        valueBand
      );
      if (ev != null) {
        out.add(ev);
      }
    }
    return out;
  }

  private static GiftEvent toEvent(
    Id accountId,
    Decimal voucherValue,
    String voucherName,
    String category,
    String valueBand
  ) {
    if (accountId == null) {
      return null;
    }
    Decimal value = voucherValue == null ? 0 : voucherValue;
    if (CAT_VOUCHER.equals(category) && !matchesBand(value, valueBand)) {
      return null;
    }
    GiftEvent ev = new GiftEvent();
    ev.accountId = accountId;
    ev.voucherName = voucherName;
    ev.voucherValue = value;
    // Non-voucher cost assumed 0 per product decision.
    ev.cost = CAT_VOUCHER.equals(category) ? value : 0;
    return ev;
  }

  private static Boolean matchesBand(Decimal value, String valueBand) {
    if (value == null) {
      value = 0;
    }
    if (BAND_LT_1000.equals(valueBand)) {
      return value < 1000;
    }
    if (BAND_1000_2000.equals(valueBand)) {
      return value >= 1000 && value <= 2000;
    }
    if (BAND_2000_3000.equals(valueBand)) {
      return value > 2000 && value <= 3000;
    }
    if (BAND_GT_3000.equals(valueBand)) {
      return value > 3000;
    }
    return false;
  }

  private static Map<String, Map<Id, Decimal>> loadAtrRevenue(
    Set<Id> accountIds,
    Set<Integer> yearsNeeded
  ) {
    Map<String, Map<Id, Decimal>> byMonth = new Map<String, Map<Id, Decimal>>();
    if (accountIds.isEmpty() || yearsNeeded.isEmpty()) {
      return byMonth;
    }
    List<Integer> years = new List<Integer>(yearsNeeded);
    for (AccountTargetRevenue__c atr : [
      SELECT Account__c, Month__c, Year__c, Total_Revenue_Calculated__c
      FROM AccountTargetRevenue__c
      WHERE Account__c IN :accountIds
        AND Type__c = 'Month'
        AND Year__c IN :years
        AND Month__c != NULL
      LIMIT 50000
    ]) {
      if (atr.Account__c == null || atr.Month__c == null || atr.Year__c == null) {
        continue;
      }
      Integer monthNum = atr.Month__c.intValue();
      Integer yearNum = atr.Year__c.intValue();
      String key = monthValue(yearNum, monthNum);
      if (!byMonth.containsKey(key)) {
        byMonth.put(key, new Map<Id, Decimal>());
      }
      Decimal rev = atr.Total_Revenue_Calculated__c == null ? 0 : atr.Total_Revenue_Calculated__c;
      Map<Id, Decimal> byAccount = byMonth.get(key);
      Decimal existing = byAccount.containsKey(atr.Account__c) ? byAccount.get(atr.Account__c) : 0;
      byAccount.put(atr.Account__c, existing + rev);
    }
    return byMonth;
  }

  private static Decimal avgWindowRevenue(
    Set<Id> accountIds,
    List<MonthKey> keys,
    Map<String, Map<Id, Decimal>> revenueByMonthAccount
  ) {
    if (accountIds.isEmpty() || keys.isEmpty()) {
      return 0;
    }
    Decimal sumAccountAvgs = 0;
    Integer accountsWithData = 0;
    for (Id accountId : accountIds) {
      Decimal sum = 0;
      Integer monthsWithValue = 0;
      for (MonthKey mk : keys) {
        Map<Id, Decimal> byAccount = revenueByMonthAccount.get(mk.value());
        if (byAccount != null && byAccount.containsKey(accountId)) {
          sum += byAccount.get(accountId);
          monthsWithValue++;
        }
      }
      if (monthsWithValue == 0) {
        continue;
      }
      sumAccountAvgs += (sum / monthsWithValue);
      accountsWithData++;
    }
    if (accountsWithData == 0) {
      return 0;
    }
    return (sumAccountAvgs / accountsWithData).setScale(2, RoundingMode.HALF_UP);
  }

  private static List<GiftsRoiReportController.ChartPoint> buildChartPoints(
    MonthKey selected,
    List<MonthKey> chartKeys,
    Set<Id> accountIds,
    Map<String, Map<Id, Decimal>> revenueByMonthAccount
  ) {
    List<GiftsRoiReportController.ChartPoint> points = new List<GiftsRoiReportController.ChartPoint>();
    String selectedValue = selected.value();
    for (MonthKey mk : chartKeys) {
      GiftsRoiReportController.ChartPoint point = new GiftsRoiReportController.ChartPoint();
      point.monthValue = mk.value();
      point.label = monthLabel(mk);
      point.isSelectedMonth = selectedValue.equals(mk.value());
      point.avgRevenue = avgWindowRevenue(accountIds, new List<MonthKey>{ mk }, revenueByMonthAccount);
      points.add(point);
    }
    return points;
  }

  private static Decimal growthPct(Decimal baseline, Decimal current) {
    if (baseline == null || baseline == 0) {
      return null;
    }
    Decimal cur = current == null ? 0 : current;
    return ((cur - baseline) / baseline * 100).setScale(1, RoundingMode.HALF_UP);
  }

  private static List<GiftEvent> filterEventsForAccount(List<GiftEvent> events, Id accountId) {
    List<GiftEvent> filtered = new List<GiftEvent>();
    for (GiftEvent ev : events) {
      if (ev.accountId == accountId) {
        filtered.add(ev);
      }
    }
    return filtered;
  }

  private static Set<Id> resolveOwnerIds(
    String company,
    String businessSegment,
    Boolean canViewTeam
  ) {
    if (!canViewTeam) {
      return new Set<Id>{ UserInfo.getUserId() };
    }
    Boolean hasCompany = String.isNotBlank(company);
    Boolean hasSegment = String.isNotBlank(businessSegment);
    if (!hasCompany && !hasSegment) {
      return null;
    }

    String soql =
      'SELECT Id FROM User WHERE IsActive = TRUE ';
    if (hasCompany) {
      soql += 'AND Company__c = :company ';
    }
    if (hasSegment) {
      soql += 'AND BusinessSegment__c = :businessSegment ';
    }
    soql += 'LIMIT 2000';
    Set<Id> ids = new Set<Id>();
    for (User u : Database.query(soql)) {
      ids.add(u.Id);
    }
    return ids.isEmpty() ? new Set<Id>{ UserInfo.getUserId() } : ids;
  }

  private static List<GiftsRoiReportController.FilterOption> buildMonthOptions() {
    Date startMonth = resolveEarliestGiftMonth();
    Date endMonth = Date.today().toStartOfMonth();

    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    for (Date cursor = startMonth; cursor <= endMonth; cursor = cursor.addMonths(1)) {
      options.add(
        opt(monthValue(cursor.year(), cursor.month()), monthLabel(new MonthKey(cursor.year(), cursor.month())))
      );
    }
    return options;
  }

  private static Date resolveEarliestGiftMonth() {
    Date earliest = null;

    for (AggregateResult row : [
      SELECT MIN(Visit_Date__c) earliestDt
      FROM Visit__c
      WHERE Account__c != NULL AND Visit_Date__c != NULL
      WITH USER_MODE
    ]) {
      Datetime visitDt = (Datetime) row.get('earliestDt');
      if (visitDt != null) {
        earliest = visitDt.date().toStartOfMonth();
      }
    }

    for (AggregateResult row : [
      SELECT MIN(Activity_Date__c) earliestDt
      FROM Account_Activity__c
      WHERE Account__c != NULL AND Activity_Date__c != NULL
      WITH USER_MODE
    ]) {
      Date activityDt = (Date) row.get('earliestDt');
      if (activityDt != null) {
        Date activityMonth = activityDt.toStartOfMonth();
        earliest = earliest == null || activityMonth < earliest ? activityMonth : earliest;
      }
    }

    if (earliest == null) {
      return Date.today().toStartOfMonth().addMonths(-11);
    }
    return earliest;
  }

  private static List<GiftsRoiReportController.FilterOption> buildCategoryOptions() {
    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    for (String key : new List<String>{
      CAT_EDC,
      CAT_NRD,
      CAT_GROUP_MEETING,
      CAT_TRIP,
      CAT_BIG_EVENT,
      CAT_PROMOCODE,
      CAT_GIVEAWAY,
      CAT_VOUCHER
    }) {
      options.add(opt(key, CATEGORY_LABELS.get(key)));
    }
    return options;
  }

  private static List<MonthKey> relativeMonths(MonthKey selected, Integer fromOffset, Integer toOffset) {
    List<MonthKey> keys = new List<MonthKey>();
    Date base = Date.newInstance(selected.year, selected.month, 1);
    for (Integer i = fromOffset; i <= toOffset; i++) {
      Date d = base.addMonths(i);
      keys.add(new MonthKey(d.year(), d.month()));
    }
    return keys;
  }

  private static MonthKey parseMonth(String monthValue) {
    List<String> parts = monthValue.split('-');
    if (parts.size() != 2) {
      throw new AuraHandledException('Invalid month value.');
    }
    return new MonthKey(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]));
  }

  private static String monthValue(Integer year, Integer month) {
    return String.valueOf(year) + '-' + (month < 10 ? '0' : '') + String.valueOf(month);
  }

  private static String monthLabel(MonthKey mk) {
    Date d = Date.newInstance(mk.year, mk.month, 1);
    return Datetime.newInstance(d, Time.newInstance(0, 0, 0, 0)).format('MMM yyyy');
  }

  private static String categoryLabel(GiftsRoiReportController.ReportRequest request) {
    String label = CATEGORY_LABELS.get(request.category);
    if (CAT_VOUCHER.equals(request.category)) {
      String bandLabel = request.valueBand;
      if (BAND_LT_1000.equals(request.valueBand)) {
        bandLabel = '< 1000';
      } else if (BAND_1000_2000.equals(request.valueBand)) {
        bandLabel = '1000 ~ 2000';
      } else if (BAND_2000_3000.equals(request.valueBand)) {
        bandLabel = '2000 ~ 3000';
      } else if (BAND_GT_3000.equals(request.valueBand)) {
        bandLabel = '> 3000';
      }
      return label + ' · ' + request.voucherName + ' · ' + bandLabel;
    }
    return label;
  }

  private static GiftsRoiReportController.FilterOption opt(String value, String label) {
    GiftsRoiReportController.FilterOption o = new GiftsRoiReportController.FilterOption();
    o.value = value;
    o.label = label;
    return o;
  }

}