/**
 * Elevated SOQL for team pace grid (bypasses private ETC sharing).
 */
public without sharing class EmployeeTimeCardPaceTeamQuery {

  private static final String ALL_VALUE = '__all__';

  public static List<EmployeeTimeCardPaceController.FilterOption> loadUserFilterOptions() {
    List<EmployeeTimeCardPaceController.FilterOption> options =
      new List<EmployeeTimeCardPaceController.FilterOption>();
    for (AggregateResult ar : [
      SELECT
        Employee__c empId,
        Employee__r.Name empName,
        Employee__r.Company__c empCompany,
        Employee__r.External_Id__c empExternalId,
        Employee__r.BusinessSegment__c empSegment
      FROM Employee_Time_Card__c
      WHERE Employee__c != NULL AND Employee__r.IsActive = TRUE
      GROUP BY
        Employee__c,
        Employee__r.Name,
        Employee__r.Company__c,
        Employee__r.External_Id__c,
        Employee__r.BusinessSegment__c
      ORDER BY Employee__r.Name ASC
      LIMIT 500
    ]) {
      EmployeeTimeCardPaceController.FilterOption opt = new EmployeeTimeCardPaceController.FilterOption();
      opt.value = (String) ar.get('empId');
      opt.label = (String) ar.get('empName');
      opt.company = (String) ar.get('empCompany');
      opt.externalId = (String) ar.get('empExternalId');
      opt.businessSegment = (String) ar.get('empSegment');
      options.add(opt);
    }
    return options;
  }

  public static List<EmployeeTimeCardPaceController.FilterOption> loadCompanyFilterOptions() {
    return loadDistinctEmployeePicklistOptions('Employee__r.Company__c', 'Company__c');
  }

  public static List<EmployeeTimeCardPaceController.FilterOption> loadBusinessSegmentFilterOptions() {
    return loadDistinctEmployeePicklistOptions('Employee__r.BusinessSegment__c', 'BusinessSegment__c');
  }

  private static List<EmployeeTimeCardPaceController.FilterOption> loadDistinctEmployeePicklistOptions(
    String groupField,
    String resultAlias
  ) {
    List<EmployeeTimeCardPaceController.FilterOption> options =
      new List<EmployeeTimeCardPaceController.FilterOption>();
    String soql =
      'SELECT ' +
      groupField +
      ' val FROM Employee_Time_Card__c WHERE Employee__c != NULL AND ' +
      groupField +
      ' != NULL GROUP BY ' +
      groupField +
      ' ORDER BY ' +
      groupField +
      ' ASC LIMIT 200';
    for (AggregateResult ar : Database.query(soql)) {
      String val = (String) ar.get('val');
      if (String.isBlank(val)) {
        continue;
      }
      EmployeeTimeCardPaceController.FilterOption opt = new EmployeeTimeCardPaceController.FilterOption();
      opt.value = val;
      opt.label = val;
      options.add(opt);
    }
    return options;
  }

  public class MonthLoadResult {
    public List<Employee_Time_Card__c> cards { get; set; }
    public Map<Id, List<Employee_Time_Card_Day_Entry__c>> entriesByCard { get; set; }
  }

  public static MonthLoadResult loadAllCardsWithDayEntries(Integer year, Integer month) {
    Date monthStart = Date.newInstance(year, month, 1);
    Date monthEnd = monthStart.addMonths(1).addDays(-1);

    MonthLoadResult result = new MonthLoadResult();
    result.cards = [
      SELECT
        Id,
        Employee__c,
        Employee__r.Name,
        Employee__r.FirstName,
        Employee__r.LastName,
        Employee__r.Company__c,
        Employee__r.Department,
        Employee__r.BusinessSegment__c,
        Employee__r.External_Id__c,
        Employee__r.Profile.Name,
        Employee_Profile__c,
        Time_Card_Month_Start_Date__c,
        Time_Card_Month_End_Date__c,
        Target_Calculation_Pending__c,
        Target_Calculation_Error__c,
        Targets_Last_Updated__c,
        Target_Daily_Visits__c,
        Salary_This_Month__c,
        Commission_Cap_Amount__c,
        Walk_in_Revenue__c,
        Walk_in_Revenue_Target__c,
        Walk_in_Revenue_Ach__c,
        Walk_in_Visits__c,
        Walk_in_Visits_Target__c,
        Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Walk_in_Revenue__c,
        Al_Mokhtabar_Walk_in_Revenue_Target__c,
        Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        Al_Mokhtabar_Walk_in_Visits__c,
        Al_Mokhtabar_Walk_in_Visits_Target__c,
        Al_Mokhtabar_Walk_in_Visits_Ach__c,
        Al_Borg_Walk_in_Revenue__c,
        Al_Borg_Walk_in_Revenue_Target__c,
        Al_Borg_Walk_in_Revenue_Ach__c,
        Al_Borg_Walk_in_Visits__c,
        Al_Borg_Walk_in_Visits_Target__c,
        Al_Borg_Walk_in_Visits_Ach__c,
        Al_Borg_Scan_Walk_in_Revenue__c,
        Al_Borg_Scan_Walk_in_Revenue_Target__c,
        Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        Al_Borg_Scan_Walk_in_Visits__c,
        Al_Borg_Scan_Walk_in_Visits_Target__c,
        Al_Borg_Scan_Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Corp_Revenue__c,
        Al_Mokhtabar_Corp_Revenue_Target__c,
        Al_Mokhtabar_Corp_Revenue_Ach__c,
        Al_Mokhtabar_Corp_Visits__c,
        Al_Mokhtabar_Corp_Visits_Target__c,
        Al_Mokhtabar_Corp_Visits_Ach__c,
        Al_Borg_Corp_Revenue__c,
        Al_Borg_Corp_Revenue_Target__c,
        Al_Borg_Corp_Revenue_Ach__c,
        Al_Borg_Corp_Visits__c,
        Al_Borg_Corp_Visits_Target__c,
        Al_Borg_Corp_Visits_Ach__c,
        Al_Borg_Scan_Corp_Revenue__c,
        Al_Borg_Scan_Corp_Revenue_Target__c,
        Al_Borg_Scan_Corp_Revenue_Ach__c,
        Al_Borg_Scan_Corp_Visits__c,
        Al_Borg_Scan_Corp_Visits_Target__c,
        Al_Borg_Scan_Corp_Visits_Ach__c,
        Walk_In_Score__c,
        Corporate_Score__c,
        Walk_In_Score_Commission__c,
        Corporate_Score_Commission__c,
        Uncapped_Final_Commission__c,
        Final_Commission__c,
        Total_Walk_in_Commission__c,
        Total_Corporate_Commission__c
      FROM Employee_Time_Card__c
      WHERE
        Time_Card_Month_Start_Date__c = :monthStart
        AND Time_Card_Month_End_Date__c = :monthEnd
        AND Employee__c != NULL
      ORDER BY Employee__r.Name ASC
    ];

    Set<Id> cardIds = new Set<Id>();
    for (Employee_Time_Card__c c : result.cards) {
      cardIds.add(c.Id);
    }

    result.entriesByCard = new Map<Id, List<Employee_Time_Card_Day_Entry__c>>();
    if (cardIds.isEmpty()) {
      return result;
    }

    for (Employee_Time_Card_Day_Entry__c e : [
      SELECT
        Id,
        Employee_Time_Card__c,
        Date__c,
        Day_Definition__c,
        Calendar_Working_Days__c,
        Planned_AM_Visits__c,
        Planned_PM_Visits__c,
        Planned_Coaching_Visits__c,
        Unplanned_AM_Visits__c,
        Unplanned_PM_Visits__c,
        Unplanned_Coaching_Visits__c,
        Target_Daily_Visits__c,
        Planned_Daily_Visits__c,
        Total_Visits__c,
        Days_with_Activities__c,
        Time_off_Days__c,
        TOT_Days__c,
        TOT_Days_Excluding_Weekends__c
      FROM Employee_Time_Card_Day_Entry__c
      WHERE Employee_Time_Card__c IN :cardIds
      ORDER BY Date__c ASC
    ]) {
      if (!result.entriesByCard.containsKey(e.Employee_Time_Card__c)) {
        result.entriesByCard.put(
          e.Employee_Time_Card__c,
          new List<Employee_Time_Card_Day_Entry__c>()
        );
      }
      result.entriesByCard.get(e.Employee_Time_Card__c).add(e);
    }
    return result;
  }

  public static EmployeeTimeCardPaceService.PaceTeamGridResult loadTeamGrid(
    Integer year,
    Integer month,
    Integer offset,
    Integer pageSize,
    Integer page,
    EmployeeTimeCardPaceController.TeamGridFilters filters
  ) {
    MonthLoadResult loaded = loadAllCardsWithDayEntries(year, month);
    List<Employee_Time_Card__c> cards = loaded.cards;
    Map<Id, List<Employee_Time_Card_Day_Entry__c>> entriesByCard = loaded.entriesByCard;

    List<EmployeeTimeCardPaceService.PaceTeamRow> allRows =
      new List<EmployeeTimeCardPaceService.PaceTeamRow>();
    for (Employee_Time_Card__c card : cards) {
      List<Employee_Time_Card_Day_Entry__c> entries = entriesByCard.containsKey(card.Id)
        ? entriesByCard.get(card.Id)
        : new List<Employee_Time_Card_Day_Entry__c>();
      allRows.add(EmployeeTimeCardPaceService.buildTeamRow(card, entries, Date.today()));
    }

    List<EmployeeTimeCardPaceService.PaceTeamRow> filteredRows = applyFilters(allRows, filters);
    sortRows(filteredRows, filters);

    Integer totalCount = filteredRows.size();
    Integer safeOffset = offset == null || offset < 0 ? 0 : offset;
    Integer safePageSize = pageSize == null || pageSize < 1 ? 25 : pageSize;
    Integer endIndex = Math.min(safeOffset + safePageSize, totalCount);
    List<EmployeeTimeCardPaceService.PaceTeamRow> pageRows = new List<EmployeeTimeCardPaceService.PaceTeamRow>();
    for (Integer i = safeOffset; i < endIndex; i++) {
      pageRows.add(filteredRows[i]);
    }

    EmployeeTimeCardPaceService.PaceTeamGridResult grid = new EmployeeTimeCardPaceService.PaceTeamGridResult();
    grid.rows = pageRows;
    grid.totalCount = totalCount;
    grid.page = page;
    grid.pageSize = safePageSize;
    grid.hasMore = safeOffset + pageRows.size() < totalCount;
    return grid;
  }

  private static List<EmployeeTimeCardPaceService.PaceTeamRow> applyFilters(
    List<EmployeeTimeCardPaceService.PaceTeamRow> rows,
    EmployeeTimeCardPaceController.TeamGridFilters filters
  ) {
    if (filters == null) {
      return rows;
    }

    List<EmployeeTimeCardPaceService.PaceTeamRow> filtered =
      new List<EmployeeTimeCardPaceService.PaceTeamRow>();
    for (EmployeeTimeCardPaceService.PaceTeamRow row : rows) {
      if (matchesFilters(row, filters)) {
        filtered.add(row);
      }
    }
    return filtered;
  }

  private static Boolean matchesFilters(
    EmployeeTimeCardPaceService.PaceTeamRow row,
    EmployeeTimeCardPaceController.TeamGridFilters filters
  ) {
    if (String.isNotBlank(filters.paceStatus) && filters.paceStatus != ALL_VALUE) {
      if (row.overallPaceStatus != filters.paceStatus) {
        return false;
      }
    }
    if (String.isNotBlank(filters.company) && filters.company != ALL_VALUE) {
      if (row.employeeCompany != filters.company) {
        return false;
      }
    }
    if (String.isNotBlank(filters.businessSegment) && filters.businessSegment != ALL_VALUE) {
      if (row.businessSegment != filters.businessSegment) {
        return false;
      }
    }
    Decimal callRate = row.callRatePercent != null ? row.callRatePercent : 0;
    if (filters.minCallRate != null && callRate < filters.minCallRate) {
      return false;
    }
    if (filters.maxCallRate != null && callRate > filters.maxCallRate) {
      return false;
    }
    Decimal revPct = row.projectedWalkInRevenueAchPercent != null
      ? row.projectedWalkInRevenueAchPercent
      : 0;
    if (filters.minRevPercent != null && revPct < filters.minRevPercent) {
      return false;
    }
    if (filters.maxRevPercent != null && revPct > filters.maxRevPercent) {
      return false;
    }
    return true;
  }

  private static void sortRows(
    List<EmployeeTimeCardPaceService.PaceTeamRow> rows,
    EmployeeTimeCardPaceController.TeamGridFilters filters
  ) {
    String sortField = filters != null && String.isNotBlank(filters.sortField)
      ? filters.sortField
      : 'name';
    Boolean ascending = filters == null ||
      String.isBlank(filters.sortDirection) ||
      filters.sortDirection == 'asc';

    if (sortField == 'commission') {
      rows.sort(new CommissionRowComparator(ascending));
    } else {
      rows.sort(new NameRowComparator(ascending));
    }
  }

  private class NameRowComparator implements Comparator<EmployeeTimeCardPaceService.PaceTeamRow> {
    private Boolean ascending;

    NameRowComparator(Boolean ascending) {
      this.ascending = ascending;
    }

    public Integer compare(
      EmployeeTimeCardPaceService.PaceTeamRow a,
      EmployeeTimeCardPaceService.PaceTeamRow b
    ) {
      String nameA = a.employeeName != null ? a.employeeName : '';
      String nameB = b.employeeName != null ? b.employeeName : '';
      Integer cmp = nameA.toLowerCase().compareTo(nameB.toLowerCase());
      if (cmp == 0) {
        return 0;
      }
      return ascending ? cmp : -cmp;
    }
  }

  private class CommissionRowComparator implements Comparator<EmployeeTimeCardPaceService.PaceTeamRow> {
    private Boolean ascending;

    CommissionRowComparator(Boolean ascending) {
      this.ascending = ascending;
    }

    public Integer compare(
      EmployeeTimeCardPaceService.PaceTeamRow a,
      EmployeeTimeCardPaceService.PaceTeamRow b
    ) {
      Decimal commA = a.projectedFinalCommission != null ? a.projectedFinalCommission : 0;
      Decimal commB = b.projectedFinalCommission != null ? b.projectedFinalCommission : 0;
      if (commA == commB) {
        String nameA = a.employeeName != null ? a.employeeName : '';
        String nameB = b.employeeName != null ? b.employeeName : '';
        return nameA.toLowerCase().compareTo(nameB.toLowerCase());
      }
      if (commA > commB) {
        return ascending ? 1 : -1;
      }
      if (commA < commB) {
        return ascending ? -1 : 1;
      }
      return 0;
    }
  }
}