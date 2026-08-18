/**
 * Coverage for MTD/YTD panel Apex: self-view lock, WD proration, 90% gate, YTD, AUTR, team resolve.
 */
@IsTest
private class EmployeeTimeCardMtdYtdControllerTest {

  private static User createUser() {
    return createUser('IDH', null);
  }

  private static User createUser(String company, String businessSegment) {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String uniqueToken =
      String.valueOf(DateTime.now().getTime()) + String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = uniqueToken.left(8),
      Email = 'mtdytd' + uniqueToken + '@test.com',
      LastName = 'MtdYtdTest',
      ProfileId = p.Id,
      UserName = 'mtdytd_test@test.com.' + uniqueToken,
      External_Id__c = 'MTDYTD_' + uniqueToken,
      Company__c = company,
      BusinessSegment__c = businessSegment,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;
    return u;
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

  private static void seedCommissionSchemes() {
    Commission_Rate__c r90 = new Commission_Rate__c(Name = '90%-MtdYtd', Rate__c = 90);
    insert r90;
    Commission_Settings__c cs = new Commission_Settings__c(
      Name = 'PM-Lab-MtdYtd',
      Business__c = 'PM-Lab',
      Start_date__c = Date.today().addDays(-10),
      End_date__c = Date.today().addDays(365)
    );
    insert cs;
    insert new Commission_Scheme__c(
      Commission_Settings__c = cs.Id,
      Role__c = 'Standard User',
      PMCommissionRate__c = 24,
      Commission_Rate__c = r90.Id
    );
    insert new Growth_Rate_Scheme__c(
      Commission_Settings__c = cs.Id,
      CommissionRate__c = r90.Id,
      VisitsAchieved__c = 'No',
      PMGrowthPercentage__c = 50
    );
    CommissionSchemeLookupService.resetCacheForTest();
  }

  private static Employee_Time_Card__c createTimeCard(
    Id userId,
    Integer year,
    Integer month,
    Decimal revenueAct,
    Decimal revenueTgt
  ) {
    Date monthStart = Date.newInstance(year, month, 1);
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
    Integer year,
    Integer month,
    Integer elapsedWorkingDays,
    Integer totalWorkingDays
  ) {
    List<Employee_Time_Card_Day_Entry__c> entries = new List<Employee_Time_Card_Day_Entry__c>();
    Date monthStart = Date.newInstance(year, month, 1);
    for (Integer i = 0; i < totalWorkingDays; i++) {
      entries.add(
        new Employee_Time_Card_Day_Entry__c(
          Employee_Time_Card__c = timeCardId,
          Date__c = monthStart.addDays(i),
          Day_Definition__c = 'Weekday',
          Planned_AM_Visits__c = i < elapsedWorkingDays ? 2 : 0
        )
      );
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

  private static Employee_Time_Card__c queryCard(Id etcId) {
    return [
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
      WHERE Id = :etcId
    ];
  }

  private static EmployeeTimeCardMtdYtdService.BrandBlock brandByKey(
    EmployeeTimeCardMtdYtdService.MtdYtdResult result,
    String brandKey
  ) {
    for (EmployeeTimeCardMtdYtdService.BrandBlock b : result.brands) {
      if (b.brandKey == brandKey) {
        return b;
      }
    }
    return null;
  }

  private static void disableAccountTriggers() {
    List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
    for (String objName : new List<String>{ 'Account', 'Assigned_User__c', 'AssignedUserTargetRevenue__c' }) {
      Trigger_Enabler__c e = Trigger_Enabler__c.getInstance(objName);
      if (e == null) {
        e = new Trigger_Enabler__c(Name = objName);
      }
      e.Is_Before_Insert__c = false;
      e.Is_After_Insert__c = false;
      e.Is_Before_Update__c = false;
      e.Is_After_Update__c = false;
      enablers.add(e);
    }
    upsert enablers;
  }

  @IsTest
  static void getMtdYtdDetail_returnsEmptyWhenNoCard() {
    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdController.getMtdYtdDetail(
      Date.today().year(),
      Date.today().month(),
      UserInfo.getUserId()
    );
    Test.stopTest();
    System.assertNotEquals(null, result);
    System.assertEquals(null, result.workingDays);
    System.assertEquals(null, result.brands);
  }

  @IsTest
  static void getMtdYtdDetail_selfViewLocksToCurrentUser() {
    User viewer = createUser();
    User other = createUser();
    Employee_Time_Card__c otherCard = createTimeCard(other.Id, 2026, 5, 5000, 100000);
    createDayEntries(otherCard.Id, 2026, 5, 5, 22);

    System.runAs(viewer) {
      Test.startTest();
      EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdController.getMtdYtdDetail(
        2026,
        5,
        other.Id
      );
      Test.stopTest();
      System.assertEquals(null, result.workingDays, 'Without team permission, other user is ignored');
      System.assertEquals(null, result.brands);
    }
  }

  @IsTest
  static void getMtdYtdDetail_withTeamPermission_resolvesRequestedUser() {
    User manager = createUser();
    assignPaceDashboardPermission(manager);
    User rep = createUser();
    Employee_Time_Card__c etc = createTimeCard(rep.Id, 2026, 5, 5000, 100000);
    createDayEntries(etc.Id, 2026, 5, 5, 22);

    System.runAs(manager) {
      System.assertEquals(true, EmployeeTimeCardMtdYtdController.canViewTeam());
      Test.startTest();
      EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdController.getMtdYtdDetail(
        2026,
        5,
        rep.Id
      );
      Test.stopTest();
      System.assertNotEquals(null, result.workingDays);
      System.assertNotEquals(null, result.brands);
      System.assert(result.brands.size() >= 4);
    }
  }

  @IsTest
  static void buildMtdYtdDetail_dayFive_proratesMtdTarget() {
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    System.assertEquals(5, result.workingDays.mtdWd);
    System.assertEquals(22, result.workingDays.monthWd);
    System.assertEquals(17, result.workingDays.remainingWd);

    EmployeeTimeCardMtdYtdService.BrandBlock mokh = brandByKey(result, 'mokhtabar');
    System.assertNotEquals(null, mokh);
    Decimal expectedMtdTarget = 100000 * (5.0 / 22.0);
    System.assertEquals(expectedMtdTarget.setScale(4), mokh.mtd.target.setScale(4));
    System.assertEquals(5000, mokh.mtd.revenue);
    Decimal expectedAch = (5000 / expectedMtdTarget) * 100;
    System.assertEquals(expectedAch.setScale(2), mokh.mtd.achPercent.setScale(2));
    System.assertEquals((expectedMtdTarget - 5000).setScale(4), mokh.mtd.remainingRevenue.setScale(4));
  }

  @IsTest
  static void buildMtdYtdDetail_commissionGate_belowNinetyIsZero() {
    seedCommissionSchemes();
    User u = createUser('IDH', 'PM-Lab');
    // 5/22 WD → mtdTgt ≈ 22727; revenue 5000 → ~22% < 90 gate
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    EmployeeTimeCardMtdYtdService.BrandBlock mokh = brandByKey(result, 'mokhtabar');
    System.assert(mokh.mtd.achPercent < 90, 'Fixture must sit below the 90% gate');
    System.assertEquals(0, mokh.mtd.commission, 'MTD commission gated at 90%');
  }

  @IsTest
  static void buildMtdYtdDetail_commissionGate_atOrAboveNinetyPays() {
    seedCommissionSchemes();
    User u = createUser('IDH', 'PM-Lab');
    // 5/22 WD → mtdTgt ≈ 22727; revenue 23000 → ~101% >= 90 gate
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 23000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    EmployeeTimeCardMtdYtdService.BrandBlock mokh = brandByKey(result, 'mokhtabar');
    System.assert(mokh.mtd.achPercent >= 90, 'Fixture must clear the 90% gate');
    System.assert(mokh.mtd.commission > 0, 'Above 90% MTD ach should pay channel commission');
  }

  @IsTest
  static void buildMtdYtdDetail_ytdSumsPriorAndCurrentMonths() {
    User u = createUser();
    Employee_Time_Card__c april = createTimeCard(u.Id, 2026, 4, 1000, 10000);
    createDayEntries(april.Id, 2026, 4, 20, 20);
    Employee_Time_Card__c may = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> mayDays = createDayEntries(may.Id, 2026, 5, 5, 22);

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(may.Id),
      mayDays,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    System.assertNotEquals(null, result.ytd);
    System.assertEquals(6000, result.ytd.ytdRevenue, 'April 1000 + May 5000');
    Decimal expectedYtdTarget = 10000 + (100000 * (5.0 / 22.0));
    System.assertEquals(expectedYtdTarget.setScale(2), result.ytd.ytdTarget.setScale(2));
    System.assertEquals(110000, result.ytd.fyTarget, 'April + May full targets only (other months missing)');

    EmployeeTimeCardMtdYtdService.BrandBlock mokh = brandByKey(result, 'mokhtabar');
    System.assertEquals(6000, mokh.ytd.ytdRevenue);
  }

  @IsTest
  static void buildMtdYtdDetail_returnsAutrAccountRows() {
    disableAccountTriggers();
    User u = createUser();
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Account acc = new Account(
      Name = 'MTD YTD AUTR Acc ' + String.valueOf(Crypto.getRandomLong()),
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MTDYTD_' + String.valueOf(Crypto.getRandomLong())
    );
    insert acc;
    Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
    insert au;
    AssignedUserTargetRevenue__c seededAutr = new AssignedUserTargetRevenue__c(
      Assigned_User__c = au.Id,
      Year__c = 2026,
      Month__c = 5,
      Type__c = 'Month',
      AlMokhtabarWalkInRevenue__c = 100,
      AlMokhtabarWalkInRevenueTarget__c = 200,
      AlMokhtabarWalkInVisits__c = 10,
      AlMokhtabarWalkInVisitsTarget__c = 20,
      AlMokhtabarWalkInTests__c = 40,
      AlBorgWalkInRevenue__c = 50,
      AlBorgWalkInRevenueTarget__c = 80,
      AlBorgWalkInVisits__c = 5,
      AlBorgWalkInVisitsTarget__c = 8,
      AlBorgScanWalkInRevenue__c = 25,
      AlBorgScanWalkInRevenueTarget__c = 40,
      AlBorgScanWalkInVisits__c = 2,
      AlBorgScanWalkInVisitsTarget__c = 4
    );
    insert seededAutr;

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    System.assertNotEquals(null, result.accountRows);
    System.assert(result.accountRows.size() >= 1, 'Expected AUTR rows for user/month');
    EmployeeTimeCardMtdYtdService.AccountRow row;
    for (EmployeeTimeCardMtdYtdService.AccountRow candidate : result.accountRows) {
      if (candidate.autrId == seededAutr.Id) {
        row = candidate;
        break;
      }
    }
    if (row == null) {
      for (EmployeeTimeCardMtdYtdService.AccountRow candidate : result.accountRows) {
        if (candidate.mokhtabar != null && candidate.mokhtabar.revenue == 100) {
          row = candidate;
          break;
        }
      }
    }
    System.assertNotEquals(null, row, 'Expected seeded AUTR metrics in accountRows');
    System.assertEquals(100, row.mokhtabar.revenue);
    System.assertEquals(200, row.mokhtabar.target);
    System.assertEquals(4, row.mokhtabar.testPerVisit);
    System.assertEquals(175, row.total.revenue, '100+50+25 brand rollup');
  }

  @IsTest
  static void resolveAccountViewContext_pmMokhtabar() {
    EmployeeTimeCardMtdYtdService.AccountViewContext ctx = EmployeeTimeCardMtdYtdService.resolveAccountViewContext(
      'Al Mokhtabar',
      'PM'
    );
    System.assertEquals('walkin', ctx.channel);
    System.assertEquals(1, ctx.brandKeys.size());
    System.assertEquals('mokhtabar', ctx.brandKeys[0]);
    System.assert(ctx.scopeLabel.contains('Al Mokhtabar'));
    System.assert(ctx.scopeLabel.contains('Walk-in'));
  }

  @IsTest
  static void resolveAccountViewContext_amBorg() {
    EmployeeTimeCardMtdYtdService.AccountViewContext ctx = EmployeeTimeCardMtdYtdService.resolveAccountViewContext(
      'Al Borg',
      'AM-Lab'
    );
    System.assertEquals('corporate', ctx.channel);
    System.assertEquals(1, ctx.brandKeys.size());
    System.assertEquals('alborg', ctx.brandKeys[0]);
    System.assert(ctx.scopeLabel.contains('Corporate'));
  }

  @IsTest
  static void resolveAccountViewContext_idhPmLab_excludesScan() {
    EmployeeTimeCardMtdYtdService.AccountViewContext ctx = EmployeeTimeCardMtdYtdService.resolveAccountViewContext(
      'IDH',
      'PM-Lab'
    );
    System.assertEquals('walkin', ctx.channel);
    System.assertEquals(2, ctx.brandKeys.size());
    System.assertEquals('mokhtabar', ctx.brandKeys[0]);
    System.assertEquals('alborg', ctx.brandKeys[1]);
  }

  @IsTest
  static void buildMtdYtdDetail_accountViewContextOnResult() {
    User u = createUser('Al Mokhtabar', 'PM-Lab');
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    System.assertNotEquals(null, result.accountViewContext);
    System.assertEquals('Al Mokhtabar', result.accountViewContext.company);
    System.assertEquals('PM-Lab', result.accountViewContext.businessSegment);
    System.assertEquals('walkin', result.accountViewContext.channel);
    System.assertEquals(1, result.accountViewContext.brandKeys.size());
    System.assertEquals('mokhtabar', result.accountViewContext.brandKeys[0]);
  }

  @IsTest
  static void buildMtdYtdDetail_corporateAutrMapped() {
    disableAccountTriggers();
    User u = createUser('Al Borg', 'AM');
    Employee_Time_Card__c etc = createTimeCard(u.Id, 2026, 5, 5000, 100000);
    List<Employee_Time_Card_Day_Entry__c> days = createDayEntries(etc.Id, 2026, 5, 5, 22);

    Account acc = new Account(
      Name = 'MTD Corp AUTR Acc ' + String.valueOf(Crypto.getRandomLong()),
      AccountType__c = 'Dr Lead',
      External_Id__c = 'MTDYTDCORP_' + String.valueOf(Crypto.getRandomLong())
    );
    insert acc;
    Assigned_User__c au = new Assigned_User__c(User__c = u.Id, Account__c = acc.Id);
    insert au;
    AssignedUserTargetRevenue__c seededAutr = new AssignedUserTargetRevenue__c(
      Assigned_User__c = au.Id,
      Year__c = 2026,
      Month__c = 5,
      Type__c = 'Month',
      AlBorgCorporateRevenue__c = 300,
      AlBorgCorporateRevenueTarget__c = 600,
      AlBorgCorporateVisits__c = 12,
      AlBorgCorporateVisitsTarget__c = 24,
      AlBorgCorporateTests__c = 36
    );
    insert seededAutr;

    Test.startTest();
    EmployeeTimeCardMtdYtdService.MtdYtdResult result = EmployeeTimeCardMtdYtdService.buildMtdYtdDetail(
      queryCard(etc.Id),
      days,
      Date.newInstance(2026, 5, 5)
    );
    Test.stopTest();

    System.assertEquals('corporate', result.accountViewContext.channel);
    System.assertEquals('alborg', result.accountViewContext.brandKeys[0]);

    EmployeeTimeCardMtdYtdService.AccountRow row;
    for (EmployeeTimeCardMtdYtdService.AccountRow candidate : result.accountRows) {
      if (candidate.autrId == seededAutr.Id) {
        row = candidate;
        break;
      }
    }
    if (row == null) {
      for (EmployeeTimeCardMtdYtdService.AccountRow candidate : result.accountRows) {
        if (
          candidate.alborgCorporate != null &&
          candidate.alborgCorporate.revenue == 300
        ) {
          row = candidate;
          break;
        }
      }
    }
    System.assertNotEquals(null, row, 'Expected seeded corporate AUTR metrics');
    System.assertEquals(300, row.alborgCorporate.revenue);
    System.assertEquals(600, row.alborgCorporate.target);
    System.assertEquals(3, row.alborgCorporate.testPerVisit);
  }
}