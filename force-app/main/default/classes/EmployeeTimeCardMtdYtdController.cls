/**
 * Aura-enabled API for the MTD/YTD pace panel LWC.
 */
public with sharing class EmployeeTimeCardMtdYtdController {

  public static final String TEAM_PERMISSION = 'View_Employee_Pace_Team';

  @AuraEnabled(cacheable=true)
  public static EmployeeTimeCardMtdYtdService.MtdYtdResult getMtdYtdDetail(
    Integer year,
    Integer month,
    Id userId
  ) {
    Id resolvedUserId = resolveUserId(userId);
    Employee_Time_Card__c card = queryTimeCard(year, month, resolvedUserId);
    if (card == null) {
      return new EmployeeTimeCardMtdYtdService.MtdYtdResult();
    }
    List<Employee_Time_Card_Day_Entry__c> dayEntries = queryDayEntries(card.Id);
    return EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(card, dayEntries, Date.today());
  }

  public static Boolean canViewTeam() {
    return FeatureManagement.checkPermission(TEAM_PERMISSION);
  }

  private static Id resolveUserId(Id userId) {
    if (!canViewTeam()) {
      return UserInfo.getUserId();
    }
    return userId != null ? userId : UserInfo.getUserId();
  }

  // ponytail: SOQL field list copied from EmployeeTimeCardPaceController — keep in sync if Pace adds fields
  private static Employee_Time_Card__c queryTimeCard(Integer year, Integer month, Id userId) {
    Date monthStart = Date.newInstance(year, month, 1);
    Date monthEnd = monthStart.addMonths(1).addDays(-1);
    List<Employee_Time_Card__c> cards = [
      SELECT
        Id,
        Employee_Report_Details__c,
        Employee__c,
        Employee__r.Name,
        Employee__r.Company__c,
        Employee__r.Department,
        Employee__r.BusinessSegment__c,
        Employee__r.Profile.Name,
        Employee_Profile__c,
        Time_Card_Month_Start_Date__c,
        Time_Card_Month_End_Date__c,
        Target_Calculation_Pending__c,
        Target_Calculation_Error__c,
        Targets_Last_Updated__c,
        Target_Daily_Visits__c,
        Salary_This_Month__c,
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
        Employee__c = :userId
        AND Time_Card_Month_Start_Date__c = :monthStart
        AND Time_Card_Month_End_Date__c = :monthEnd
      LIMIT 1
    ];
    return cards.isEmpty() ? null : cards[0];
  }

  private static List<Employee_Time_Card_Day_Entry__c> queryDayEntries(Id timeCardId) {
    return [
      SELECT
        Id,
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
      WHERE Employee_Time_Card__c = :timeCardId
      ORDER BY Date__c ASC
    ];
  }
}
