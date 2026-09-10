/**
 * Resolves rep non-working days from Employee Time Card day entries and time off.
 */
public without sharing class VisitPlanRepOffDaysService {

  public static List<String> getRepOffDates(Id repUserId, Date startDate, Date endDate) {
    Set<String> offDates = new Set<String>();
    if (repUserId == null || startDate == null || endDate == null || startDate > endDate) {
      return new List<String>();
    }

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
    return new List<String>(offDates);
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
    List<User> users = [SELECT Department FROM User WHERE Id = :employeeId LIMIT 1];
    return users.isEmpty() ? null : users[0].Department;
  }

  private static String formatIsoDate(Date value) {
    return String.valueOf(value);
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}
