@IsTest
private class ETCTargetAggCheckpointSvcTest {

    @IsTest
    static void serializeRoundTrip_preservesTotals() {
        EmployeeTimeCardTargetAutrAggregator.Result source =
            EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        source.ACTWalkinRevenue = 10;
        source.TRGWalkinRevenue = 20;
        source.ACT_AlBorgCorpRev = 5;

        String json = ETCTargetAggCheckpointService.toCheckpointJson(source);
        EmployeeTimeCardTargetAutrAggregator.Result loaded =
            ETCTargetAggCheckpointService.parseCheckpointJson(json);

        System.assertEquals(10, loaded.ACTWalkinRevenue);
        System.assertEquals(20, loaded.TRGWalkinRevenue);
        System.assertEquals(5, loaded.ACT_AlBorgCorpRev);
    }

    @IsTest
    static void saveAndLoad_restoresCheckpoint() {
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'chkpt',
            Email = 'chkpt@test.com',
            LastName = 'Checkpoint',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_chkpt@test.com.' + uniqueToken,
            External_Id__c = 'CHECKPT_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 8, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 8, 31)
        );
        insert etc;

        EmployeeTimeCardTargetAutrAggregator.Result partial =
            EmployeeTimeCardTargetAutrAggregator.zeroResultForTest();
        partial.ACTWalkinRevenue = 99;

        ETCTargetAggCheckpointService.save(etc.Id, null, partial);

        Employee_Time_Card__c saved = [
            SELECT Target_Calculation_Pending__c, Target_Calculation_Status__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(true, saved.Target_Calculation_Pending__c);
        System.assertEquals(
            EmployeeTimeCardTargetCalculationService.STATUS_IN_PROGRESS,
            saved.Target_Calculation_Status__c
        );

        ETCTargetAggCheckpointService.LoadedCheckpoint loaded =
            ETCTargetAggCheckpointService.load(etc.Id);
        System.assertEquals(99, loaded.partial.ACTWalkinRevenue);
        System.assertEquals(1, loaded.passCount);
    }

    @IsTest
    static void save_exceedsMaxPasses_throws() {
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'chkMx',
            Email = 'chkmx@test.com',
            LastName = 'MaxPass',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_chkmx@test.com.' + uniqueToken,
            External_Id__c = 'CHECKPT_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 9, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 9, 30),
            Target_Agg_Pass_Count__c = 1000
        );
        insert etc;

        Boolean threw = false;
        try {
            ETCTargetAggCheckpointService.save(
                etc.Id,
                null,
                EmployeeTimeCardTargetAutrAggregator.zeroResultForTest()
            );
        } catch (ETCTargetAggCheckpointService.PassCountExceededException ex) {
            threw = true;
        }
        System.assertEquals(true, threw);
    }

    @IsTest
    static void clear_removesCheckpointFields() {
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'chkCl',
            Email = 'chkcl@test.com',
            LastName = 'Clear',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_chkcl@test.com.' + uniqueToken,
            External_Id__c = 'CHECKPT_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 10, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 10, 31),
            Target_Agg_Last_AUTR_Id__c = 'a000000000000001',
            Target_Agg_Checkpoint__c = '{"ACTWalkinRevenue":1}',
            Target_Agg_Pass_Count__c = 3
        );
        insert etc;

        ETCTargetAggCheckpointService.clear(etc.Id);

        Employee_Time_Card__c updated = [
            SELECT Target_Agg_Last_AUTR_Id__c, Target_Agg_Checkpoint__c, Target_Agg_Pass_Count__c
            FROM Employee_Time_Card__c
            WHERE Id = :etc.Id
        ];
        System.assertEquals(null, updated.Target_Agg_Last_AUTR_Id__c);
        System.assertEquals(null, updated.Target_Agg_Checkpoint__c);
        System.assertEquals(0, updated.Target_Agg_Pass_Count__c);
    }

    @IsTest
    static void hasInProgressCheckpoint_detectsSavedCheckpoint() {
        String uniqueToken = String.valueOf(DateTime.now().getTime()) +
          String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User u = new User(
            Alias = 'chkIp',
            Email = 'chkip@test.com',
            LastName = 'InProg',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            UserName = 'etc_chkip@test.com.' + uniqueToken,
            External_Id__c = 'CHECKPT_' + uniqueToken,
            Company__c = 'IDH',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Employee_Time_Card__c etc = new Employee_Time_Card__c(
            Employee__c = u.Id,
            Time_Card_Month_Start_Date__c = Date.newInstance(2026, 11, 1),
            Time_Card_Month_End_Date__c = Date.newInstance(2026, 11, 30),
            Target_Calculation_Pending__c = false,
            Target_Agg_Checkpoint__c = '{"ACTWalkinRevenue":1}',
            Target_Agg_Pass_Count__c = 2
        );
        insert etc;

        System.assertEquals(true, ETCTargetAggCheckpointService.hasInProgressCheckpoint(etc.Id));
    }
}