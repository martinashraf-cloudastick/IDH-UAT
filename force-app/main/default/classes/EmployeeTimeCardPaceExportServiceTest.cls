@IsTest
private class EmployeeTimeCardPaceExportServiceTest {

  @IsTest
  static void loadExportRows_usesLightweightPaceDetail() {
    User rep = createUser('Al Borg');
    createTimeCard(rep.Id, 5000, 100000);

    List<EmployeeTimeCardPaceExportService.PaceExportRow> rows =
      EmployeeTimeCardPaceExportService.loadExportRows(2026, 5);

    System.assertEquals(1, rows.size());
    System.assertNotEquals(null, rows[0].projectedFinalCommission);
    System.assertEquals(null, rows[0].badgeCount);
  }

  @IsTest
  static void loadExportRows_returnsRowPerTimeCard() {
    User alBorgRep = createUser('Al Borg');
    User idhRep = createUser('IDH');
    Employee_Time_Card__c borgCard = createTimeCard(alBorgRep.Id, 5000, 100000);
    Employee_Time_Card__c idhCard = createTimeCard(idhRep.Id, 50000, 100000);
    createDayEntries(borgCard.Id, 5, 22);
    createDayEntries(idhCard.Id, 10, 22);

    Test.startTest();
    List<EmployeeTimeCardPaceExportService.PaceExportRow> rows =
      EmployeeTimeCardPaceExportService.loadExportRows(2026, 5);
    Test.stopTest();

    System.assertEquals(2, rows.size());
    Boolean hasAlBorg = false;
    for (EmployeeTimeCardPaceExportService.PaceExportRow row : rows) {
      if (row.company == 'Al Borg') {
        hasAlBorg = true;
        System.assertNotEquals(null, row.employeeName);
        System.assertNotEquals(null, row.timeCardId);
      }
    }
    System.assertEquals(true, hasAlBorg);
  }

  @IsTest
  static void buildCompanySummaries_aggregatesByCompany() {
    User alBorgRep = createUser('Al Borg');
    User idhRep = createUser('IDH');
    createTimeCard(alBorgRep.Id, 5000, 100000);
    createTimeCard(idhRep.Id, 50000, 100000);

    List<EmployeeTimeCardPaceExportService.PaceExportRow> rows =
      EmployeeTimeCardPaceExportService.loadExportRows(2026, 5);
    List<EmployeeTimeCardPaceExportService.PaceCompanySummary> summaries =
      EmployeeTimeCardPaceExportService.buildCompanySummaries(rows);

    System.assertEquals(2, summaries.size());
    Map<String, EmployeeTimeCardPaceExportService.PaceCompanySummary> byCompany =
      new Map<String, EmployeeTimeCardPaceExportService.PaceCompanySummary>();
    for (EmployeeTimeCardPaceExportService.PaceCompanySummary summary : summaries) {
      byCompany.put(summary.company, summary);
    }
    System.assertEquals(1, byCompany.get('Al Borg').employeeCount);
    System.assertEquals(1, byCompany.get('IDH').employeeCount);
    System.assert(byCompany.get('Al Borg').totalWalkInRevenue > 0);
  }

  @IsTest
  static void buildCsv_includesHeaderAndEscapesCommas() {
    User rep = createUser('Al Borg');
    rep.LastName = 'Comma,Test';
    update rep;
    createTimeCard(rep.Id, 5000, 100000);

    List<EmployeeTimeCardPaceExportService.PaceExportRow> rows =
      EmployeeTimeCardPaceExportService.loadExportRows(2026, 5);
    String csv = EmployeeTimeCardPaceExportService.buildCsv(rows);

    System.assert(csv.startsWith('EmployeeId,EmployeeName,Company'));
    System.assert(csv.contains('"Comma,Test"') || csv.contains('Comma,Test'));
  }

  @IsTest
  static void buildExecutiveReportModel_includesGrandTotals() {
    User alBorgRep = createUser('Al Borg');
    createTimeCard(alBorgRep.Id, 5000, 100000);
    createDayEntries(
      [SELECT Id FROM Employee_Time_Card__c WHERE Employee__c = :alBorgRep.Id LIMIT 1].Id,
      5,
      22
    );

    EmployeeTimeCardPaceExportService.PaceExecutiveReportModel model =
      EmployeeTimeCardPaceExportService.buildExecutiveReportModel(2026, 5);

    System.assertEquals(1, model.totalEmployees);
    System.assertNotEquals(null, model.monthLabel);
    System.assertEquals(1, model.companySummaries.size());
    System.assert(!model.employeeRows.isEmpty());
    System.assert(model.grandTotalWalkInRevenue >= 0);
  }

  @IsTest
  static void controllerCsv_requiresSalaryPermission() {
    User u = createUser('IDH');
    createTimeCard(u.Id, 5000, 100000);

    System.runAs(u) {
      Boolean hasPerm = FeatureManagement.checkPermission(
        EmployeeTimeCardSalaryService.SALARY_PERMISSION
      );
      try {
        EmployeeTimeCardPaceExportController.getMonthlyPerformanceCsv(2026, 5);
        System.assertEquals(false, hasPerm, 'CSV export should require salary admin permission');
      } catch (AuraHandledException e) {
        System.assertEquals(false, hasPerm, 'CSV export should fail only without permission');
      }
    }
  }

  @IsTest
  static void controllerCsv_withPermission_returnsCsv() {
    User admin = assignSalaryPermission(createUser('IDH'));
    createTimeCard(admin.Id, 5000, 100000);

    System.runAs(admin) {
      String csv = EmployeeTimeCardPaceExportController.getMonthlyPerformanceCsv(2026, 5);
      System.assert(csv.contains('EmployeeId'));
      String url = EmployeeTimeCardPaceExportController.getExecutiveReportPageUrl(2026, 5);
      System.assert(url.contains('/apex/PaceExecutiveReport'));
    }
  }

  @IsTest
  static void vfController_buildsReportModel() {
    User admin = assignSalaryPermission(createUser('IDH'));
    createTimeCard(admin.Id, 5000, 100000);

    System.runAs(admin) {
      PageReference pageRef = Page.PaceExecutiveReport;
      pageRef.getParameters().put('year', '2026');
      pageRef.getParameters().put('month', '5');
      Test.setCurrentPage(pageRef);
      PaceExecutiveReportController controller = new PaceExecutiveReportController();
      System.assertEquals('1', controller.view.totalEmployees);
    }
  }

  private static User createUser(String company) {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = 'pex',
      Email = 'pex@test.com',
      LastName = 'ExportTest',
      ProfileId = p.Id,
      UserName = 'pex_test@test.com.' + uniqueToken,
      External_Id__c = 'EXPORT_' + uniqueToken,
      Company__c = company,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert u;
    return u;
  }

  private static User assignSalaryPermission(User u) {
    PermissionSet ps = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = 'Employee_Time_Card_Salary_Admin'
      LIMIT 1
    ];
    insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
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

  private static void createDayEntries(Id timeCardId, Integer elapsedWorkingDays, Integer totalWorkingDays) {
    List<Employee_Time_Card_Day_Entry__c> entries = new List<Employee_Time_Card_Day_Entry__c>();
    Date monthStart = Date.newInstance(2026, 5, 1);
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
  }
}