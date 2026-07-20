@IsTest
private class EmployeeTimeCardActCountsBackfillTest {

    @IsTest
    static void batch_runs_activity_counts_flow() {
        User runUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        Employee_Time_Card__c card = new Employee_Time_Card__c(
            Employee__c = runUser.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 5, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 5, 31)
        );
        insert card;

        Employee_Time_Card_Day_Entry__c entry = new Employee_Time_Card_Day_Entry__c(
            Employee_Time_Card__c = card.Id,
            Date__c = Date.newInstance(2026, 5, 15)
        );
        insert entry;

        Test.startTest();
        Database.executeBatch(new EmployeeTimeCardActCountsBackfillBatch(), 25);
        Test.stopTest();
    }

    @IsTest
    static void runActivityCountsFlow_skips_null_id() {
        EmployeeTimeCardActCountsBackfillBatch.runActivityCountsFlow(null);
    }
}