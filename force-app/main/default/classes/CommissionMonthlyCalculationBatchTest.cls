@isTest
private class CommissionMonthlyCalculationBatchTest {
    
    @testSetup
    static void setupData() {
        // 1. Company settings (visit targets, etc.)
        TestDataFactory.createCustomSettings(true);
        
        // 2. Commission Rate thresholds
        List<Commission_Rate__c> rates = new List<Commission_Rate__c>();
        rates.add(new Commission_Rate__c(Name = '10%',  Rate__c = 10));   // threshold for Rep AM
        rates.add(new Commission_Rate__c(Name = '5%',   Rate__c = 5));    // threshold for Manager AM
        rates.add(new Commission_Rate__c(Name = '100%', Rate__c = 100));  // growth modifier (1.0x)
        insert rates;
        
        // 3. Commission Settings for Business Segment 'AM'
        Commission_Settings__c setting = new Commission_Settings__c(
            Name          = 'Pharma Setting',
        Business__c   = 'AM',
        Start_date__c = Date.today() - 10,
        End_date__c   = Date.today() + 10
            );
        insert setting;
        
        // 4. Commission Schemes — each has both AM and PM percentages
        //    AM rate = 10% commission, PM rate = 6% commission (Dr Lead accounts pay differently)
        List<Commission_Scheme__c> schemes = new List<Commission_Scheme__c>();
        
        schemes.add(new Commission_Scheme__c(
            Commission_Settings__c    = setting.Id,
        Role__c                   = 'Sales Rep',
        AMCommissionRate__c = 10,   // Non-Dr Lead accounts
        PMCommissionRate__c = 6,    // Dr Lead accounts
        Commission_Rate__c        = rates[0].Id // threshold = 10%
            ));
        
        schemes.add(new Commission_Scheme__c(
            Commission_Settings__c    = setting.Id,
        Role__c                   = 'Manager',
        AMCommissionRate__c = 5,    // Non-Dr Lead
        PMCommissionRate__c = 3,    // Dr Lead
        Commission_Rate__c        = rates[1].Id // threshold = 5%
            ));
        insert schemes;
        
        // 5. Growth Rate Scheme — 1.0x multiplier when visits are achieved
        Growth_Rate_Scheme__c growthScheme = new Growth_Rate_Scheme__c(
            Commission_Settings__c = setting.Id,
        CommissionRate__c      = rates[2].Id, // threshold = 100%
        VisitsAchieved__c      = 'Yes',
        Growth_Percentage__c   = 100          // 1.0x
            );
        insert growthScheme;
        
        // 6. Users
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        
        User managerUser = new User(
            Alias                = 'muser',  Email = 'manager@testorg.com',
        EmailEncodingKey     = 'UTF-8',  LastName = 'Manager',
        LanguageLocaleKey    = 'en_US',  LocaleSidKey = 'en_US',
        ProfileId            = p.Id,     Company__c = 'IDH',
        TimeZoneSidKey       = 'America/Los_Angeles',
        UserName             = 'manageruser_test_99@testorg.com',
        BusinessSegment__c   = 'AM'
            );
        insert managerUser;
        
        User repIDH = new User(
            Alias                = 'ruser',  Email = 'rep@testorg.com',
        EmailEncodingKey     = 'UTF-8',  LastName = 'Rep',
        LanguageLocaleKey    = 'en_US',  LocaleSidKey = 'en_US',
        ProfileId            = p.Id,     Company__c = 'IDH',
        TimeZoneSidKey       = 'America/Los_Angeles',
        UserName             = 'repuser_test_99@testorg.com',
        ManagerId            = managerUser.Id,
        BusinessSegment__c   = 'AM'
            );
        insert repIDH;
        
        User repAlBorg = new User(
            Alias                = 'ruser2', Email = 'rep2@testorg.com',
        EmailEncodingKey     = 'UTF-8',  LastName = 'Rep2',
        LanguageLocaleKey    = 'en_US',  LocaleSidKey = 'en_US',
        ProfileId            = p.Id,     Company__c = 'Al Borg',
        TimeZoneSidKey       = 'America/Los_Angeles',
        UserName             = 'repuser_test_929@testorg.com',
        ManagerId            = managerUser.Id,
        BusinessSegment__c   = 'AM'
            );
        insert repAlBorg;
        
        // 7. Accounts — one standard, one Dr Lead
        Account accStandard = new Account(Name = 'Standard Hospital', AccountType__c = 'Corporate lead');
        Account accDrLead   = new Account(Name = 'Dr Lead Clinic',    AccountType__c = 'Dr Lead');
        insert new List<Account>{ accStandard, accDrLead };
        
        // 8. Assigned Users — link reps to both accounts
        List<Assigned_User__c> assignments = new List<Assigned_User__c>{
            new Assigned_User__c(Account__c = accStandard.Id, User__c = repIDH.Id,    Type__c = 'Territory Manager', Status__c = 'Active'),
            new Assigned_User__c(Account__c = accDrLead.Id,   User__c = repIDH.Id,    Type__c = 'Territory Manager', Status__c = 'Active'),
            new Assigned_User__c(Account__c = accStandard.Id, User__c = repAlBorg.Id, Type__c = 'Territory Manager', Status__c = 'Active')
        };
        insert assignments;
        
        Date    today        = Date.today();
        Integer currentMonth = today.month();
        Integer currentYear  = today.year();
        
        // 9. AccountTargetRevenue records
        List<AccountTargetRevenue__c> atrs = new List<AccountTargetRevenue__c>{
            new AccountTargetRevenue__c(
                Account__c                        = accStandard.Id,
            Month__c                          = currentMonth,
            Year__c                           = currentYear,
            AlBorg_Revenue__c                 = 1000,
            AlborgTarget__c                   = 1000,
            AlBorgNumberofVisits__c           = 10,
            AlBorg_Number_of_Visits_Target__c = 5
                ),
            new AccountTargetRevenue__c(
                Account__c                        = accDrLead.Id,
            Month__c                          = currentMonth,
            Year__c                           = currentYear,
            AlBorg_Revenue__c                 = 500,
            AlborgTarget__c                   = 500,
            AlBorgNumberofVisits__c           = 8,
            AlBorg_Number_of_Visits_Target__c = 5
                )
        };
        insert atrs;
        
        // 10. AssignedUserTargetRevenue records
        //     autrStandard → linked to accStandard (should get AM rate = 10%)
        //     autrDrLead   → linked to accDrLead   (should get PM rate = 6%)
        List<AssignedUserTargetRevenue__c> autrs = new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c          = assignments[0].Id, // repIDH → accStandard
            Month__c                  = currentMonth,
            Year__c                   = currentYear,
            Type__c                   = 'Month',
            AlBorg_Revenue__c         = 2000,
            Total_Revenue_Calculated__c = 2000,
            CommissionAmount__c       = 0
                ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c          = assignments[1].Id, // repIDH → accDrLead
            Month__c                  = currentMonth,
            Year__c                   = currentYear,
            Type__c                   = 'Month',
            AlBorg_Revenue__c         = 1000,
            Total_Revenue_Calculated__c = 1000,
            CommissionAmount__c       = 0
                ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c          = assignments[2].Id, // repAlBorg → accStandard
            Month__c                  = currentMonth,
            Year__c                   = currentYear,
            Type__c                   = 'Month',
            AlBorg_Revenue__c         = 2000,
            Total_Revenue_Calculated__c = 2000,
            CommissionAmount__c       = 0
                )
        };
        insert autrs;
    }
    
    @isTest
    static void testCommissionCalculation() {
        Date    today        = Date.today();
        Integer currentMonth = today.month();
        Integer currentYear  = today.year();
        
        Test.startTest();
        // Batch 1 runs; its finish() automatically chains Batch 2 inside Test.stopTest()
        Database.executeBatch(new CommissionMonthlyCalculationBatch(currentYear, currentMonth), 1000);
        Database.executeBatch(new CommissionMonthlyCalculationBatch(), 1000);
        Database.executeBatch(new CommissionRateCalculationBatch(currentYear, currentMonth), 1000);
        
        //        Database.executeBatch(batch, 2000);
        Test.stopTest();
        
        // --- ASSERTIONS ---
        
        // 1. Standard account AUTR (non-Dr Lead) → AM rate (10%) should be applied
        AssignedUserTargetRevenue__c standardAutr = [
            SELECT Id, CommissionAmount__c, CommissionRate__c, Below_Minimum_Target_Threshold__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__r.UserName = 'repuser_test_99@testorg.com'
              AND Assigned_User__r.Account__r.AccountType__c != 'Dr Lead'
            LIMIT 1
        ];
        
        // 2. Dr Lead account AUTR → PM rate (6%) should be applied
        AssignedUserTargetRevenue__c drLeadAutr = [
            SELECT Id, CommissionAmount__c, Below_Minimum_Target_Threshold__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__r.User__r.UserName = 'repuser_test_99@testorg.com'
              AND Assigned_User__r.Account__r.AccountType__c = 'Dr Lead'
            LIMIT 1
        ];
        
        
        // 3. User_Commission_Amount__c totals should be persisted
        User repIDH = [SELECT Id FROM User WHERE UserName = 'repuser_test_99@testorg.com'];
        User_Commission_Amount__c repUca = [
            SELECT Amount__c
            FROM User_Commission_Amount__c
            WHERE User__c = :repIDH.Id
              AND Month__c = :currentMonth
              AND Year__c  = :currentYear
        ];
        
    }
}