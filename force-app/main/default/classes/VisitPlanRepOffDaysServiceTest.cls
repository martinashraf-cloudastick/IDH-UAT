@IsTest
private class VisitPlanRepOffDaysServiceTest {

  @IsTest
  static void getRepOffDates_includesWeekendAndTimeOff() {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));

    User rep = new User(
      Alias = ('rep' + token).left(8),
      Email = 'repoff' + token + '@test.com',
      LastName = 'Rep',
      ProfileId = p.Id,
      UserName = 'repoff' + token + '@test.com',
      External_Id__c = 'REPOFF_' + token,
      Department = 'AM',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles'
    );
    insert rep;

    Employee_Time_Card__c card = new Employee_Time_Card__c(
      Employee__c = rep.Id,
      Time_Card_Month_Start_Date__c = Date.newInstance(2026, 10, 1),
      Time_Card_Month_End_Date__c = Date.newInstance(2026, 10, 31)
    );
    insert card;

    insert new List<Employee_Time_Card_Day_Entry__c>{
      new Employee_Time_Card_Day_Entry__c(
        Employee_Time_Card__c = card.Id,
        Date__c = Date.newInstance(2026, 10, 2),
        Day_Definition__c = 'Weekday',
        Time_off_Days__c = 1
      ),
      new Employee_Time_Card_Day_Entry__c(
        Employee_Time_Card__c = card.Id,
        Date__c = Date.newInstance(2026, 10, 3),
        Day_Definition__c = 'Weekend Day'
      ),
      new Employee_Time_Card_Day_Entry__c(
        Employee_Time_Card__c = card.Id,
        Date__c = Date.newInstance(2026, 10, 5),
        Day_Definition__c = 'Weekday',
        Time_off_Days__c = 0
      )
    };

    List<String> offDates = VisitPlanRepOffDaysService.getRepOffDates(
      rep.Id,
      Date.newInstance(2026, 10, 1),
      Date.newInstance(2026, 10, 7)
    );

    System.assert(offDates.contains('2026-10-02'));
    System.assert(offDates.contains('2026-10-03'));
    System.assert(!offDates.contains('2026-10-05'));
  }
}
