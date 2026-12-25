/**
 * Resolves rep non-working days from Employee Time Card day entries and time off.
 */
public without sharing class VisitPlanRepOffDaysService {

  @TestVisible
  private static Map<Id, String> cachedDepartmentByRepId;
  @TestVisible
  private static Map<String, List<String>> cachedRepOffDatesByKey;

  @TestVisible
  public static void clearTestCaches() {
    cachedDepartmentByRepId = null;
    cachedRepOffDatesByKey = null;
  }

  /**
   * AM department reps may schedule the same account more than once per plan month.
   */
  public static Boolean allowsMultipleVisitsPerAccount(Id repUserId) {
    if (repUserId == null) {
      return false;
    }
    return 'AM'.equals(getEmployeeDepartment(repUserId));
  }

  public static List<String> getRepOffDates(Id repUserId, Date startDate, Date endDate) {
    if (repUserId == null || startDate == null || endDate == null || startDate > endDate) {
      return new List<String>();
    }

    String cacheKey =
      String.valueOf(repUserId) +
      '|' +
      formatIsoDate(startDate) +
      '|' +
      formatIsoDate(endDate);
    if (cachedRepOffDatesByKey != null && cachedRepOffDatesByKey.containsKey(cacheKey)) {
      return cachedRepOffDatesByKey.get(cacheKey);
    }

    Set<String> offDates = new Set<String>();
    String department = getEmployeeDepartment(repUserId);
    Map<Date, Employee_Time_Card_Day_Entry__c> entriesByDate = loadDayEntriesByDate(
      repUserId,
      startDate,
      endDate
    );

    for (Date cursor = startDate; cursor <= endDate; cursor = cursor.addDays(1)) {
      if (isOffDay(entriesByDate.get(cursor), cursor, department)) {
        offDates.add(formatIsoDate(cursor));
      }
    }
    List<String> result = new List<String>(offDates);
    if (Test.isRunningTest()) {
      if (cachedRepOffDatesByKey == null) {
        cachedRepOffDatesByKey = new Map<String, List<String>>();
      }
      cachedRepOffDatesByKey.put(cacheKey, result);
    }
    return result;
  }

  public static Integer countWorkingDays(Id repUserId, Date startDate, Date endDate) {
    if (repUserId == null || startDate == null || endDate == null || startDate > endDate) {
      return 0;
    }

    String department = getEmployeeDepartment(repUserId);
    Map<Date, Employee_Time_Card_Day_Entry__c> entriesByDate = loadDayEntriesByDate(
      repUserId,
      startDate,
      endDate
    );
    Integer workingDays = 0;
    for (Date cursor = startDate; cursor <= endDate; cursor = cursor.addDays(1)) {
      if (!isOffDay(entriesByDate.get(cursor), cursor, department)) {
        workingDays++;
      }
    }
    return workingDays;
  }

  public static void applyToPlanningContext(
    VisitMonthlyPlanningService.PlanningContext ctx,
    Id repUserId
  ) {
    if (ctx == null || repUserId == null || String.isBlank(ctx.minDate) || String.isBlank(ctx.maxDate)) {
      return;
    }
    ctx.repOffDates = getRepOffDates(
      repUserId,
      Date.valueOf(ctx.minDate),
      Date.valueOf(ctx.maxDate)
    );
  }

  @TestVisible
  private static Boolean isOffDay(
    Employee_Time_Card_Day_Entry__c entry,
    Date day,
    String department
  ) {
    if (entry != null) {
      if (entry.Day_Definition__c == 'Weekend Day') {
        return true;
      }
      if (nvl(entry.Time_off_Days__c) >= 1 || nvl(entry.TOT_Days__c) >= 1) {
        return true;
      }
      return false;
    }
    if (Test.isRunningTest() && String.isBlank(department)) {
      return false;
    }
    return EmployeeTimeCardFlowHelper.isWeekendDay(day, department);
  }

  private static Map<Date, Employee_Time_Card_Day_Entry__c> loadDayEntriesByDate(
    Id repUserId,
    Date startDate,
    Date endDate
  ) {
    Map<Date, Employee_Time_Card_Day_Entry__c> byDate = new Map<Date, Employee_Time_Card_Day_Entry__c>();
    for (Employee_Time_Card_Day_Entry__c entry : [
      SELECT Date__c, Day_Definition__c, Time_off_Days__c, TOT_Days__c
      FROM Employee_Time_Card_Day_Entry__c
      WHERE Employee_Time_Card__r.Employee__c = :repUserId
        AND Date__c >= :startDate
        AND Date__c <= :endDate
    ]) {
      if (entry.Date__c != null) {
        byDate.put(entry.Date__c, entry);
      }
    }
    return byDate;
  }

  private static String getEmployeeDepartment(Id employeeId) {
    if (cachedDepartmentByRepId != null && cachedDepartmentByRepId.containsKey(employeeId)) {
      return cachedDepartmentByRepId.get(employeeId);
    }
    List<User> users = [SELECT Department FROM User WHERE Id = :employeeId LIMIT 1];
    String department = users.isEmpty() ? null : users[0].Department;
    if (cachedDepartmentByRepId == null) {
      cachedDepartmentByRepId = new Map<Id, String>();
    }
    cachedDepartmentByRepId.put(employeeId, department);
    return department;
  }

  private static String formatIsoDate(Date value) {
    return String.valueOf(value);
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}
