@IsTest
private class EmployeeTimeCardDayDefinitionBatchTest {

    @IsTest
    static void batch_updates_day_definition_from_department() {
        User runUser = [SELECT Id, Department FROM User WHERE Id = :UserInfo.getUserId()];
        Date entryDate = Date.newInstance(2026, 5, 15);
        String expected = EmployeeTimeCardFlowHelper.getDayDefinition(entryDate, runUser.Department);

        Employee_Time_Card__c card = new Employee_Time_Card__c(
            Employee__c = runUser.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert card;

        Employee_Time_Card_Day_Entry__c entry = new Employee_Time_Card_Day_Entry__c(
            Employee_Time_Card__c = card.Id,
            Date__c = entryDate,
            Day_Definition__c = expected == 'Weekend Day' ? 'Weekday' : 'Weekend Day'
        );
        insert entry;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardDayDefinitionBatch(), 200);
        Test.stopTest();

        entry = [
            SELECT Day_Definition__c
            FROM Employee_Time_Card_Day_Entry__c
            WHERE Id = :entry.Id
        ];
        System.assertEquals(expected, entry.Day_Definition__c);
    }

    @IsTest
    static void batch_noop_when_scope_empty() {
        Test.startTest();
        EmployeeTimeCardDayDefinitionBatch batch = new EmployeeTimeCardDayDefinitionBatch();
        batch.execute(null, new List<SObject>());
        Test.stopTest();
    }
}