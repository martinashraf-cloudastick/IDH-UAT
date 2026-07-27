@IsTest
private class EmployeeTimeCardPaceControllerTest {

  private static User createUser() {
    return createUser('IDH');
  }

  private static User createUser(String company) {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'pace',
      Email = 'pace@test.com',
      LastName = 'PaceTest',
      ProfileId = p.Id,
      UserName = 'pace_test@test.com.' + uniqueToken,
      External_Id__c = 'PACE_' + uniqueToken,
      Company__c = company,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;
    return u;
  }

  private static Employee_Time_Card__c createTimeCard(Id userId, Decimal revenueAct, Decimal revenueTgt) {
    Date monthStart = Date.newInstance(2026, 5, 1);
    Employee_Time_Card__c etc = new Employee_Time_Card__c(
      Employee__c = userId,
      Time_Card_Month_Start_Date__c = monthStart,
      Time_Card_Month_End_Date__c = monthStart.addMonths(1).addDays(-1),
      Salary_This_Month__c = 10000,
      Walk_in_Revenue__c = revenueAct,
      Walk_in_Revenue_Target__c = revenueTgt,
      Walk_in_Revenue_Ach__c = revenueTgt > 0 ? (revenueAct / revenueTgt) * 100 : 0,
      Walk_in_Visits__c = 10,
      Walk_in_Visits_Target__c = 100,
      Walk_in_Visits_Ach__c = 10,
      Al_Mokhtabar_Walk_in_Revenue__c = revenueAct,
      Al_Mokhtabar_Walk_in_Revenue_Target__c = revenueTgt,
      Al_Mokhtabar_Walk_in_Revenue_Ach__c = revenueTgt > 0 ? (revenueAct / revenueTgt) * 100 : 0,
      Al_Mokhtabar_Walk_in_Visits__c = 5,
      Al_Mokhtabar_Walk_in_Visits_Target__c = 50,
      Al_Mokhtabar_Walk_in_Visits_Ach__c = 10,
      Al_Borg_Walk_in_Revenue__c = 0,
      Al_Borg_Walk_in_Revenue_Target__c = 0,
      Al_Borg_Walk_in_Visits__c = 0,
      Al_Borg_Walk_in_Visits_Target__c = 0,
      Al_Borg_Scan_Walk_in_Revenue__c = 0,
      Al_Borg_Scan_Walk_in_Revenue_Target__c = 0,
      Al_Borg_Scan_Walk_in_Visits__c = 0,
      Al_Borg_Scan_Walk_in_Visits_Target__c = 0
    );
    insert etc;
    return etc;
  }

  private static List<Employee_Time_Card_Day_Entry__c> createDayEntries(
    Id timeCardId,
    Integer elapsedWorkingDays,
    Integer totalWorkingDays
  ) {
    List<Employee_Time_Card_Day_Entry__c> entries = new List<Employee_Time_Card_Day_Entry__c>();
    Date monthStart = Date.newInstance(2026, 5, 1);
    for (Integer i = 0; i < totalWorkingDays; i++) {
      Date entryDate = monthStart.addDays(i);
      Employee_Time_Card_Day_Entry__c e = new Employee_Time_Card_Day_Entry__c(
        Employee_Time_Card__c = timeCardId,
        Date__c = entryDate,
        Day_Definition__c = 'Weekday',
        Planned_AM_Visits__c = i < elapsedWorkingDays ? 2 : 0
      );
      entries.add(e);
    }
    insert entries;
    return [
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
      WHERE Employee_Time_Card__c = :timeCardId
      ORDER BY Date__c ASC
    ];
  }

  @IsTest
  static void buildMetric_dayFiveScenario_projectsAboutTwentyTwoPercent() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 5, 22);

    EmployeeTimeCardPaceService.PaceDetailResult detail = EmployeeTimeCardPaceService.buildPaceDetail(
      [
        SELECT
          Id,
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
        WHERE Id = :etc.Id
      ],
      days,
      Date.newInstance(2026, 5, 5)
    );

    System.assertEquals(5, detail.workingDays.elapsedWorkingDays);
    System.assertEquals(22, detail.workingDays.totalWorkingDays);
    System.assert(detail.rollupWalkInRevenue.projectedAchPercent > 20);
    System.assert(detail.rollupWalkInRevenue.projectedAchPercent < 25);
    System.assert(detail.rollupWalkInRevenue.projectedActual > 20000);
    System.assert(detail.rollupWalkInRevenue.projectedActual < 25000);
    System.assert(!detail.nextBestActions.isEmpty());
    System.assertNotEquals(null, detail.commissions);
    System.assert(detail.commissions.projectedCommissionExplanationLines.isEmpty());
    System.assertEquals(10000, detail.commissions.salaryThisMonth);
    System.assertNotEquals(null, detail.badges);
    System.assert(detail.badges.size() >= 10);
    System.assert(detail.rollupWalkInRevenue.target > 0);
    System.assertEquals('currency', detail.rollupWalkInRevenue.valueType);
    System.assertEquals('count', detail.rollupWalkInVisits.valueType);
    System.assertNotEquals(null, detail.rollupTotalRevenue);
    System.assertEquals('currency', detail.rollupTotalRevenue.valueType);
  }

  @IsTest
  static void isRevenueDataNotSynced_trueWhenNeverUpdatedAndNoAmounts() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 0, 0);
    etc.Targets_Last_Updated__c = null;
    update etc;
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 5, 22);

    EmployeeTimeCardPaceService.PaceDetailResult detail = EmployeeTimeCardPaceService.buildPaceDetail(
      [
        SELECT
          Id,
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
        WHERE Id = :etc.Id
      ],
      days,
      Date.newInstance(2026, 5, 5)
    );

    System.assertEquals(true, detail.revenueDataNotSynced);
  }

  @IsTest
  static void isRevenueDataNotSynced_falseAfterTargetsUpdated() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 5000, 100000);
    etc.Targets_Last_Updated__c = System.now();
    update etc;

    Employee_Time_Card__c card = [
      SELECT
        Id,
        Target_Calculation_Pending__c,
        Target_Calculation_Error__c,
        Targets_Last_Updated__c,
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
        Al_Borg_Scan_Corp_Visits_Ach__c
      FROM Employee_Time_Card__c
      WHERE Id = :etc.Id
    ];

    EmployeeTimeCardPaceService.PaceDetailResult detail = new EmployeeTimeCardPaceService.PaceDetailResult();
    detail.rollupTotalRevenue = EmployeeTimeCardPaceService.buildMetric(
      'rollup_total_rev',
      'Total Revenue',
      'total',
      5000,
      100000,
      5,
      1
    );
    detail.rollupWalkInRevenue = detail.rollupTotalRevenue;

    System.assertEquals(
      false,
      EmployeeTimeCardPaceService.isRevenueDataNotSynced(card, detail)
    );
  }

  @IsTest
  static void buildRollupTotalRevenue_sumsWalkInAndCorporateForApplicableBrands() {
    EmployeeTimeCardPaceService.PaceBrand brand = new EmployeeTimeCardPaceService.PaceBrand();
    brand.applicable = true;
    brand.walkInRevenue = EmployeeTimeCardPaceService.buildMetric(
      'wi_rev',
      'Walk-in Revenue',
      'walkin',
      5000,
      100000,
      5,
      0.5
    );
    brand.corpRevenue = EmployeeTimeCardPaceService.buildMetric(
      'corp_rev',
      'Corporate Revenue',
      'corporate',
      500000,
      400000,
      125,
      0.5
    );

    EmployeeTimeCardPaceService.PaceMetric total = EmployeeTimeCardPaceService.buildRollupTotalRevenue(
      new List<EmployeeTimeCardPaceService.PaceBrand>{ brand },
      0.5
    );

    System.assertEquals(505000, total.actual);
    System.assertEquals(500000, total.target);
    System.assertEquals('currency', total.valueType);
  }

  @IsTest
  static void getPaceDetail_returnsDataForCurrentUser() {
    User u = createUser();
    Employee_Time_Card__c etc;
    System.runAs(u) {
      etc = createTimeCard(u.Id, 5000, 100000);
      createDayEntries(etc.Id, 5, 22);
      EmployeeTimeCardPaceService.PaceDetailResult detail = EmployeeTimeCardPaceController.getPaceDetail(
        2026,
        5,
        u.Id
      );
      System.assertEquals(etc.Id, detail.timeCardId);
      System.assertEquals(u.Id, detail.employeeUserId);
    }
  }

  @IsTest
  static void getFilterOptions_returnsMonthOptions() {
    User u = createUser();
    System.runAs(u) {
      EmployeeTimeCardPaceController.FilterOptionsResult opts = EmployeeTimeCardPaceController.getFilterOptions();
      System.assert(!opts.monthOptions.isEmpty());
      System.assertEquals(u.Id, opts.defaultUserId);
    }
  }

  @IsTest
  static void getPaceTeamGrid_deniedWithoutPermission() {
    User u = createUser();
    createTimeCard(u.Id, 5000, 100000);
    Boolean threw = false;
    System.runAs(u) {
      try {
        EmployeeTimeCardPaceController.getPaceTeamGrid(2026, 5, 1, 25, null);
      } catch (AuraHandledException e) {
        threw = true;
      }
    }
    System.assert(threw, 'Expected permission error for team grid');
  }

  @IsTest
  static void getPaceTeamGrid_withPermission_returnsRows() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 5000, 100000);
    createDayEntries(etc.Id, 5, 22);

    PermissionSet ps = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = 'Employee_Pace_Dashboard'
      LIMIT 1
    ];
    insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);

    System.runAs(u) {
      EmployeeTimeCardPaceController.FilterOptionsResult opts = EmployeeTimeCardPaceController.getFilterOptions();
      System.assertEquals(true, opts.canViewTeam);
      System.assert(!opts.userOptions.isEmpty());

      EmployeeTimeCardPaceService.PaceTeamGridResult grid = EmployeeTimeCardPaceController.getPaceTeamGrid(
        2026,
        5,
        1,
        25,
        null
      );
      System.assert(grid.totalCount >= 1);
      System.assert(!grid.rows.isEmpty());
      System.assertNotEquals(null, grid.rows[0].projectedFinalCommission);
    }
  }

  @IsTest
  static void paceStatusFromProjected_thresholds() {
    System.assertEquals(
      EmployeeTimeCardPaceService.STATUS_AHEAD,
      EmployeeTimeCardPaceService.paceStatusFromProjected(100)
    );
    System.assertEquals(
      EmployeeTimeCardPaceService.STATUS_ON_TRACK,
      EmployeeTimeCardPaceService.paceStatusFromProjected(90)
    );
    System.assertEquals(
      EmployeeTimeCardPaceService.STATUS_CRITICAL,
      EmployeeTimeCardPaceService.paceStatusFromProjected(40)
    );
  }

  @IsTest
  static void computeStreak_countsConsecutiveActiveDays() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 1000, 10000);
    List<Employee_Time_Card_Day_Entry__c> days = new List<Employee_Time_Card_Day_Entry__c>();
    for (Integer i = 0; i < 3; i++) {
      days.add(
        new Employee_Time_Card_Day_Entry__c(
          Employee_Time_Card__c = etc.Id,
          Date__c = Date.newInstance(2026, 5, 5 - i),
          Day_Definition__c = 'Weekday',
          Planned_AM_Visits__c = 1
        )
      );
    }
    insert days;
    days = [
      SELECT
        Id,
        Date__c,
        Day_Definition__c,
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
      WHERE Employee_Time_Card__c = :etc.Id
      ORDER BY Date__c DESC
    ];
    Integer streak = EmployeeTimeCardPaceService.computeStreak(days, Date.newInstance(2026, 5, 5));
    System.assertEquals(3, streak);
  }

  @IsTest
  static void buildActivitySummary_aggregatesVisitsAndTimeOff() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 1000, 10000);
    insert new Employee_Time_Card_Day_Entry__c(
      Employee_Time_Card__c = etc.Id,
      Date__c = Date.newInstance(2026, 5, 1),
      Day_Definition__c = 'Weekday',
      Planned_AM_Visits__c = 2,
      Planned_PM_Visits__c = 1,
      Planned_Coaching_Visits__c = 1,
      Time_off_Days__c = 0,
      TOT_Days__c = 0,
      TOT_Days_Excluding_Weekends__c = 0
    );
    insert new Employee_Time_Card_Day_Entry__c(
      Employee_Time_Card__c = etc.Id,
      Date__c = Date.newInstance(2026, 5, 2),
      Day_Definition__c = 'Weekday',
      Planned_AM_Visits__c = 1,
      Unplanned_PM_Visits__c = 2,
      Time_off_Days__c = 1,
      TOT_Days__c = 1,
      TOT_Days_Excluding_Weekends__c = 1
    );

    List<Employee_Time_Card_Day_Entry__c> days = [
      SELECT
        Date__c,
        Day_Definition__c,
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
      WHERE Employee_Time_Card__c = :etc.Id
      ORDER BY Date__c ASC
    ];

    EmployeeTimeCardPaceService.PaceActivitySummary summary =
      EmployeeTimeCardPaceService.buildActivitySummary(
        days,
        Date.newInstance(2026, 5, 2),
        Date.newInstance(2026, 5, 1)
      );

    System.assertEquals(3, summary.amVisits);
    System.assertEquals(3, summary.pmVisits);
    System.assertEquals(1, summary.coachingVisits);
    System.assertEquals(7, summary.totalVisits);
    System.assertEquals(1, summary.timeOffDays);
    System.assertEquals(1, summary.totDays);
    System.assertEquals(0, summary.visitStreakDays);
  }

  @IsTest
  static void buildActivitySummary_callRateFromDayEntryTargets() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 1000, 10000);

    insert new Employee_Time_Card_Day_Entry__c(
      Employee_Time_Card__c = etc.Id,
      Date__c = Date.newInstance(2026, 5, 1),
      Day_Definition__c = 'Weekday',
      Planned_AM_Visits__c = 2,
      Planned_PM_Visits__c = 1
    );
    insert new Employee_Time_Card_Day_Entry__c(
      Employee_Time_Card__c = etc.Id,
      Date__c = Date.newInstance(2026, 5, 2),
      Day_Definition__c = 'Weekday',
      Planned_AM_Visits__c = 4
    );

    List<Employee_Time_Card_Day_Entry__c> days = [
      SELECT
        Date__c,
        Day_Definition__c,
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
        TOT_Days_Excluding_Weekends__c,
        Calendar_Working_Days__c
      FROM Employee_Time_Card_Day_Entry__c
      WHERE Employee_Time_Card__c = :etc.Id
      ORDER BY Date__c ASC
    ];

    EmployeeTimeCardPaceService.PaceWorkingDays wd = EmployeeTimeCardPaceService.computeWorkingDays(
      etc,
      days,
      Date.newInstance(2026, 5, 2)
    );

    System.assertEquals(7, wd.cumulativeVisits);
    System.assert(wd.visitsRunRateTarget >= 0);
    System.assert(wd.visitsRunRatePercent >= 0);
  }

  @IsTest
  static void buildPaceDetail_alBorgUser_marksIneligibleBrandsNotApplicable() {
    User u = createUser('Al Borg');
    Employee_Time_Card__c etc;
    System.runAs(u) {
      etc = createTimeCard(u.Id, 5000, 100000);
      etc.Al_Borg_Walk_in_Revenue_Target__c = 50000;
      etc.Al_Borg_Walk_in_Revenue__c = 5000;
      etc.Al_Borg_Walk_in_Revenue_Ach__c = 10;
      update etc;
      createDayEntries(etc.Id, 5, 22);
      EmployeeTimeCardPaceService.PaceDetailResult detail = EmployeeTimeCardPaceController.getPaceDetail(
        2026,
        5,
        u.Id
      );

      System.assertEquals('Al Borg', detail.employeeCompany);

      EmployeeTimeCardPaceService.PaceBrand borgscan;
      EmployeeTimeCardPaceService.PaceBrand alborg;
      EmployeeTimeCardPaceService.PaceBrand mokhtabar;
      for (EmployeeTimeCardPaceService.PaceBrand b : detail.brands) {
        if (b.brandKey == 'borgscan') {
          borgscan = b;
        } else if (b.brandKey == 'alborg') {
          alborg = b;
        } else if (b.brandKey == 'mokhtabar') {
          mokhtabar = b;
        }
      }

      System.assertNotEquals(null, borgscan);
      System.assertNotEquals(null, alborg);
      System.assertNotEquals(null, mokhtabar);
      System.assertEquals(false, borgscan.applicable);
      System.assertEquals(false, mokhtabar.applicable);
      System.assertEquals(true, alborg.applicable);
      System.assertEquals(
        EmployeeTimeCardPaceService.STATUS_NOT_APPLICABLE,
        borgscan.walkInRevenue.paceStatus
      );
      System.assertEquals(
        EmployeeTimeCardPaceService.STATUS_NOT_APPLICABLE,
        mokhtabar.walkInRevenue.paceStatus
      );
      System.assertNotEquals(
        EmployeeTimeCardPaceService.STATUS_NOT_APPLICABLE,
        alborg.walkInRevenue.paceStatus
      );
    }
  }

  private static Employee_Time_Card__c queryEtcWithEmployeeRelationship(Id etcId) {
    return [
      SELECT
        Id, Employee__c,
        Employee__r.Name, Employee__r.Company__c, Employee__r.BusinessSegment__c,
        Employee__r.Profile.Name, Employee__r.Department,
        Employee_Profile__c,
        Time_Card_Month_Start_Date__c, Time_Card_Month_End_Date__c,
        Target_Calculation_Pending__c, Target_Calculation_Error__c,
        Targets_Last_Updated__c, Target_Daily_Visits__c,
        Salary_This_Month__c,
        Walk_in_Revenue__c, Walk_in_Revenue_Target__c, Walk_in_Revenue_Ach__c,
        Walk_in_Visits__c, Walk_in_Visits_Target__c, Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Walk_in_Revenue__c, Al_Mokhtabar_Walk_in_Revenue_Target__c, Al_Mokhtabar_Walk_in_Revenue_Ach__c,
        Al_Mokhtabar_Walk_in_Visits__c, Al_Mokhtabar_Walk_in_Visits_Target__c, Al_Mokhtabar_Walk_in_Visits_Ach__c,
        Al_Borg_Walk_in_Revenue__c, Al_Borg_Walk_in_Revenue_Target__c, Al_Borg_Walk_in_Revenue_Ach__c,
        Al_Borg_Walk_in_Visits__c, Al_Borg_Walk_in_Visits_Target__c, Al_Borg_Walk_in_Visits_Ach__c,
        Al_Borg_Scan_Walk_in_Revenue__c, Al_Borg_Scan_Walk_in_Revenue_Target__c, Al_Borg_Scan_Walk_in_Revenue_Ach__c,
        Al_Borg_Scan_Walk_in_Visits__c, Al_Borg_Scan_Walk_in_Visits_Target__c, Al_Borg_Scan_Walk_in_Visits_Ach__c,
        Al_Mokhtabar_Corp_Revenue__c, Al_Mokhtabar_Corp_Revenue_Target__c, Al_Mokhtabar_Corp_Revenue_Ach__c,
        Al_Mokhtabar_Corp_Visits__c, Al_Mokhtabar_Corp_Visits_Target__c, Al_Mokhtabar_Corp_Visits_Ach__c,
        Al_Borg_Corp_Revenue__c, Al_Borg_Corp_Revenue_Target__c, Al_Borg_Corp_Revenue_Ach__c,
        Al_Borg_Corp_Visits__c, Al_Borg_Corp_Visits_Target__c, Al_Borg_Corp_Visits_Ach__c,
        Al_Borg_Scan_Corp_Revenue__c, Al_Borg_Scan_Corp_Revenue_Target__c, Al_Borg_Scan_Corp_Revenue_Ach__c,
        Al_Borg_Scan_Corp_Visits__c, Al_Borg_Scan_Corp_Visits_Target__c, Al_Borg_Scan_Corp_Visits_Ach__c,
        Walk_In_Score__c, Corporate_Score__c,
        Walk_In_Score_Commission__c, Corporate_Score_Commission__c,
        Uncapped_Final_Commission__c, Final_Commission__c,
        Total_Walk_in_Commission__c, Total_Corporate_Commission__c
      FROM Employee_Time_Card__c
      WHERE Id = :etcId
    ];
  }

  @IsTest
  static void buildCommissionSummary_nonIdhPmLab_score2And3_useNewLadder() {
    // Verify that the new score ladder (PM-Lab, non-IDH) projects correctly:
    //   score 2 (revenue only) → 50% salary; score 3 (revenue + visits) → 100% salary
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'pmlab',
      Email = 'pmlab@test.com',
      LastName = 'PmLabPace',
      ProfileId = p.Id,
      UserName = 'pm_lab_pace@test.com.' + uniqueToken,
      External_Id__c = 'PACE_' + uniqueToken,
      Company__c = 'Al Borg',
      BusinessSegment__c = 'PM-Lab',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;

    // Revenue achieved (≥90%) but no visits → walk-in score = 2
    Employee_Time_Card__c etc2 = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 10000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31),
      Al_Borg_Walk_in_Revenue_Ach__c = 95
    );
    insert etc2;

    // Revenue AND visits both achieved → walk-in score = 3
    Employee_Time_Card__c etc3 = new Employee_Time_Card__c(
      Employee__c = u.Id,
      Salary_This_Month__c = 10000,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 6, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 6, 30),
      Al_Borg_Walk_in_Revenue_Ach__c = 95,
      Al_Borg_Walk_in_Visits_Ach__c = 100
    );
    insert etc3;

    CommissionSchemeLookupService.SettingsCache cache = new CommissionSchemeLookupService.SettingsCache();
    cache.companyVisitsThresholdRatio.put('Al Borg', 1.0);

    Test.startTest();
    EmployeeTimeCardPaceService.PaceCommissionSummary comm2 =
      EmployeeTimeCardPaceService.buildCommissionSummary(queryEtcWithEmployeeRelationship(etc2.Id), 1.0, cache);
    EmployeeTimeCardPaceService.PaceCommissionSummary comm3 =
      EmployeeTimeCardPaceService.buildCommissionSummary(queryEtcWithEmployeeRelationship(etc3.Id), 1.0, cache);
    Test.stopTest();

    System.assertEquals(2,     comm2.projectedWalkInScore,            'Revenue-only score should be 2');
    System.assertEquals(5000,  comm2.projectedWalkInScoreCommission,   'Score 2 on new PM-Lab ladder = 50% of salary');
    System.assertEquals(3,     comm3.projectedWalkInScore,            'Revenue + visits score should be 3');
    System.assertEquals(10000, comm3.projectedWalkInScoreCommission,   'Score 3 on new PM-Lab ladder = 100% of salary');
  }

  private static void assignPaceDashboardPermission(User u) {
    PermissionSet ps = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = 'Employee_Pace_Dashboard'
      LIMIT 1
    ];
    insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
  }

  @IsTest
  static void getFilterOptions_includesCompanyAndSegmentOptions() {
    User u = createUser('Al Borg');
    createTimeCard(u.Id, 5000, 100000);
    assignPaceDashboardPermission(u);

    System.runAs(u) {
      EmployeeTimeCardPaceController.FilterOptionsResult opts = EmployeeTimeCardPaceController.getFilterOptions();
      System.assertEquals(true, opts.canViewTeam);
      System.assertNotEquals(null, opts.companyOptions);
      System.assertNotEquals(null, opts.businessSegmentOptions);
    }
  }

  @IsTest
  static void getPaceTeamGrid_appliesCompanyFilterAndCommissionSort() {
    User manager = createUser('IDH');
    User alBorgRep = createUser('Al Borg');
    User idhRep = createUser('IDH');
    Employee_Time_Card__c borgCard = createTimeCard(alBorgRep.Id, 5000, 100000);
    Employee_Time_Card__c idhCard = createTimeCard(idhRep.Id, 50000, 100000);
    createDayEntries(borgCard.Id, 5, 22);
    createDayEntries(idhCard.Id, 10, 22);
    assignPaceDashboardPermission(manager);

    System.runAs(manager) {
      EmployeeTimeCardPaceController.TeamGridFilters companyFilter = new EmployeeTimeCardPaceController.TeamGridFilters();
      companyFilter.company = 'Al Borg';

      EmployeeTimeCardPaceService.PaceTeamGridResult filtered = EmployeeTimeCardPaceController.getPaceTeamGrid(
        2026,
        5,
        1,
        25,
        companyFilter
      );
      System.assert(filtered.totalCount >= 1);
      for (EmployeeTimeCardPaceService.PaceTeamRow row : filtered.rows) {
        System.assertEquals('Al Borg', row.employeeCompany);
      }

      EmployeeTimeCardPaceController.TeamGridFilters sortFilter = new EmployeeTimeCardPaceController.TeamGridFilters();
      sortFilter.sortField = 'commission';
      sortFilter.sortDirection = 'desc';

      EmployeeTimeCardPaceService.PaceTeamGridResult sorted = EmployeeTimeCardPaceController.getPaceTeamGrid(
        2026,
        5,
        1,
        50,
        sortFilter
      );
      System.assert(sorted.rows.size() >= 2);
      Decimal first = sorted.rows[0].projectedFinalCommission != null
        ? sorted.rows[0].projectedFinalCommission
        : 0;
      Decimal second = sorted.rows[1].projectedFinalCommission != null
        ? sorted.rows[1].projectedFinalCommission
        : 0;
      System.assert(first >= second);
    }
  }

  @IsTest
  static void getPaceTeamGrid_appliesRangeAndStatusFilters() {
    User manager = createUser('IDH');
    User rep = createUser('IDH');
    Employee_Time_Card__c etc = createTimeCard(rep.Id, 50000, 100000);
    createDayEntries(etc.Id, 10, 22);
    assignPaceDashboardPermission(manager);

    System.runAs(manager) {
      EmployeeTimeCardPaceController.TeamGridFilters filters = new EmployeeTimeCardPaceController.TeamGridFilters();
      filters.minRevPercent = 0;
      filters.maxRevPercent = 100;
      filters.minCallRate = 0;
      filters.maxCallRate = 100;
      filters.paceStatus = EmployeeTimeCardPaceService.STATUS_CRITICAL;
      filters.sortField = 'name';
      filters.sortDirection = 'asc';

      EmployeeTimeCardPaceService.PaceTeamGridResult grid = EmployeeTimeCardPaceController.getPaceTeamGrid(
        2026,
        5,
        1,
        25,
        filters
      );
      System.assertNotEquals(null, grid.rows);
      for (EmployeeTimeCardPaceService.PaceTeamRow row : grid.rows) {
        System.assertEquals(EmployeeTimeCardPaceService.STATUS_CRITICAL, row.overallPaceStatus);
      }
    }
  }
}