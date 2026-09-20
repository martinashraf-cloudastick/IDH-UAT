// Seed Employee Time Card day entries for days-off testing in Visit Monthly Planning.
// Target rep: John Naguib (idh-dev admin test user with assigned accounts).
Id repId = [SELECT Id FROM User WHERE Username = 'johnnaguib8@gmail.com.devm' LIMIT 1].Id;

Date monthStart = Date.newInstance(2026, 10, 1);
Date monthEnd = Date.newInstance(2026, 10, 31);

List<Employee_Time_Card__c> existingCards = [
    SELECT Id
    FROM Employee_Time_Card__c
    WHERE Employee__c = :repId
      AND Time_Card_Month_Start_Date__c = :monthStart
    LIMIT 1
];

Employee_Time_Card__c card;
if (!existingCards.isEmpty()) {
    card = existingCards[0];
} else {
    card = new Employee_Time_Card__c(
        Employee__c = repId,
        Time_Card_Month_Start_Date__c = monthStart,
        Time_Card_Month_End_Date__c = monthEnd,
        Target_Calculation_Pending__c = false,
        Do_Not_Calculate_Targets__c = true
    );
    insert card;
}

Set<Date> explicitWeekdayOff = new Set<Date>{
    Date.newInstance(2026, 10, 6),  // Tue — full day off
    Date.newInstance(2026, 10, 14), // Wed — full day off
    Date.newInstance(2026, 10, 20)  // Tue — full day off
};

Map<Date, Employee_Time_Card_Day_Entry__c> existingByDate = new Map<Date, Employee_Time_Card_Day_Entry__c>();
for (Employee_Time_Card_Day_Entry__c entry : [
    SELECT Id, Date__c, Day_Definition__c, Time_off_Days__c, TOT_Days__c
    FROM Employee_Time_Card_Day_Entry__c
    WHERE Employee_Time_Card__c = :card.Id
      AND Date__c >= :monthStart
      AND Date__c <= :monthEnd
]) {
    existingByDate.put(entry.Date__c, entry);
}

List<Employee_Time_Card_Day_Entry__c> toUpsert = new List<Employee_Time_Card_Day_Entry__c>();
for (Date cursor = monthStart; cursor <= monthEnd; cursor = cursor.addDays(1)) {
    String definition = EmployeeTimeCardFlowHelper.getDayDefinition(cursor, null);
    Decimal timeOffDays = explicitWeekdayOff.contains(cursor) ? 1 : 0;

    Employee_Time_Card_Day_Entry__c entry = existingByDate.containsKey(cursor)
        ? existingByDate.get(cursor)
        : new Employee_Time_Card_Day_Entry__c(
              Employee_Time_Card__c = card.Id,
              Date__c = cursor
          );

    entry.Day_Definition__c = definition;
    entry.Time_off_Days__c = timeOffDays;
    if (timeOffDays > 0) {
        entry.TOT_Days__c = 1;
    }
    toUpsert.add(entry);
}

upsert toUpsert;

List<String> offDates = VisitPlanRepOffDaysService.getRepOffDates(repId, monthStart, monthEnd);
System.debug('Created/updated ' + toUpsert.size() + ' day entries for card ' + card.Id);
System.debug('Rep off dates in Oct 2026: ' + offDates);
System.debug('Explicit weekday offs: 2026-10-06, 2026-10-14, 2026-10-20');
System.debug('Weekends (Fri/Sat) are also off when no entry exists; entries mark Fri/Sat as Weekend Day.');
