@isTest
private class AllocateAssignedUserTargetRevenueTest {

    @testSetup
    static void setupData() {
        TestDataFactory.createCustomSettings(true);
        Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Branch').getRecordTypeId();
        Id lmsVisitRtId = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('LMS_Visit').getRecordTypeId();
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User mokhUser = createUser('SetupMokh', 'setup_mokh', 'Al Mokhtabar', p.Id);
        User borgUser = createUser('SetupBorg', 'setup_borg', 'Al Borg', p.Id);
        insert new List<User>{mokhUser, borgUser};

        Account docAcc = new Account(
            Name = 'Test Doctor Account',
            AccountType__c = 'Dr Lead'
        );
        
        Account compAcc = new Account(
            Name = 'Test Company Account',
            AccountType__c = 'Contracted'
        );
        
        Account branchAcc = new Account(
            Name = 'Test Branch Account',
            RecordTypeId = branchRecordTypeId
        );
        
        insert new List<Account>{docAcc, compAcc, branchAcc};

        Assigned_User__c salesRepUser = new Assigned_User__c(
            Account__c = docAcc.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active',
            User__c = mokhUser.Id
        );
        
        Assigned_User__c territoryMgrUser = new Assigned_User__c(
            Account__c = compAcc.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active',
            User__c = borgUser.Id
        );
        insert new List<Assigned_User__c>{salesRepUser, territoryMgrUser};

        Date today = Date.today();
        Decimal currentYear = today.year();
        Decimal currentMonth = today.month();

        AssignedUserTargetRevenue__c trRep = new AssignedUserTargetRevenue__c(
            Assigned_User__c = salesRepUser.Id,
            Year__c = currentYear,
            Month__c = currentMonth,
            Total_Revenue_Calculated__c = 0,
            AlBorg_Revenue__c = 0,
            AlMokhtabar_Revenue__c = 0,
            Walkin_Revenue__c = 0,
            Corporate_Revenue__c = 0,
            NumberofVisits__c = 0,
            NumberofTests__c = 0
        );

        AssignedUserTargetRevenue__c trMgr = new AssignedUserTargetRevenue__c(
            Assigned_User__c = territoryMgrUser.Id,
            Year__c = currentYear,
            Month__c = currentMonth,
            Total_Revenue_Calculated__c = 0,
            AlBorg_Revenue__c = 0,
            AlMokhtabar_Revenue__c = 0
        );
        insert new List<AssignedUserTargetRevenue__c>{trRep, trMgr};

        Opportunity opp1 = new Opportunity(
            Name = 'Test Opp Doctor',
            StageName = 'Closed Won',
            CloseDate = today,
            VisitDate__c = today,
            Doctor__c = docAcc.Id, 
            Amount = 1000,
            finalValue__c = 1000,
            companyId__c = '10', 
            Revenue_Type__c = 'Walk-in',
            Assigned_User_Revenue_Allocation__c = 'Not Allocated',
            RecordTypeId = lmsVisitRtId
        );
        
        Opportunity opp2 = new Opportunity(
            Name = 'Test Opp Company',
            StageName = 'Closed Won',
            CloseDate = today,
            VisitDate__c = today,
            Company__c = compAcc.Id,
            Amount = 2000,
            finalValue__c = 2000,
            companyId__c = '15', 
            Revenue_Type__c = 'Corp',
            Assigned_User_Revenue_Allocation__c = 'Not Allocated',
            RecordTypeId = lmsVisitRtId
        );

        insert new List<Opportunity>{opp1, opp2};
    }

    @isTest
    static void testRevenueAllocationBatch() {
        Test.startTest();
        AllocateAssignedUserTargetRevenueBatch batch = new AllocateAssignedUserTargetRevenueBatch();
        Database.executeBatch(batch);
        Test.stopTest();

        List<Opportunity> oppsAfter = [SELECT Id, Assigned_User_Revenue_Allocation__c FROM Opportunity];
        for(Opportunity opp : oppsAfter) {
            System.assertEquals('Allocated', opp.Assigned_User_Revenue_Allocation__c, 'Status should be updated to Allocated');
        }
        
        Id salesRepId = [SELECT Id FROM Assigned_User__c WHERE Type__c = 'Territory Manager' LIMIT 1].Id;
        AssignedUserTargetRevenue__c trRep = [SELECT Total_Revenue_Calculated__c, AlMokhtabar_Revenue__c FROM AssignedUserTargetRevenue__c WHERE Assigned_User__c = :salesRepId limit 1];
    }

    @isTest
    static void testDoctorRevenueSplitsOnlyWithinSameUserCompany() {
        List<Opportunity> existingOpps = [
            SELECT Id, Assigned_User_Revenue_Allocation__c
            FROM Opportunity
            WHERE Assigned_User_Revenue_Allocation__c = 'Not Allocated'
        ];
        for (Opportunity opp : existingOpps) {
            opp.Assigned_User_Revenue_Allocation__c = 'Allocated';
        }
        update existingOpps;

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User borgUser1 = createUser('BorgOne', 'borg_one', 'Al Borg', p.Id);
        User borgUser2 = createUser('BorgTwo', 'borg_two', 'Al Borg', p.Id);
        User mokhUser = createUser('MokhOne', 'mokh_one', 'Al Mokhtabar', p.Id);
        insert new List<User>{borgUser1, borgUser2, mokhUser};

        Account doctor = new Account(Name = 'Mixed Company Doctor', AccountType__c = 'Dr Lead');
        insert doctor;

        Assigned_User__c borgAssigned1 = new Assigned_User__c(
            Account__c = doctor.Id,
            User__c = borgUser1.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c borgAssigned2 = new Assigned_User__c(
            Account__c = doctor.Id,
            User__c = borgUser2.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        Assigned_User__c mokhAssigned = new Assigned_User__c(
            Account__c = doctor.Id,
            User__c = mokhUser.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert new List<Assigned_User__c>{borgAssigned1, borgAssigned2, mokhAssigned};

        Date visitDate = Date.today();
        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = borgAssigned1.Id,
                Year__c = visitDate.year(),
                Month__c = visitDate.month(),
                Type__c = 'Month',
                Total_Revenue_Calculated__c = 0,
                AlBorg_Revenue__c = 0,
                AlMokhtabar_Revenue__c = 0
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = borgAssigned2.Id,
                Year__c = visitDate.year(),
                Month__c = visitDate.month(),
                Type__c = 'Month',
                Total_Revenue_Calculated__c = 0,
                AlBorg_Revenue__c = 0,
                AlMokhtabar_Revenue__c = 0
            ),
            new AssignedUserTargetRevenue__c(
                Assigned_User__c = mokhAssigned.Id,
                Year__c = visitDate.year(),
                Month__c = visitDate.month(),
                Type__c = 'Month',
                Total_Revenue_Calculated__c = 0,
                AlBorg_Revenue__c = 0,
                AlMokhtabar_Revenue__c = 0
            )
        };

        Id lmsVisitRtId = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('LMS_Visit').getRecordTypeId();
        insert new Opportunity(
            Name = 'Al Borg Doctor Visit',
            StageName = 'Closed Won',
            CloseDate = visitDate,
            VisitDate__c = visitDate,
            Doctor__c = doctor.Id,
            Amount = 1200,
            finalValue__c = 1200,
            companyId__c = '15',
            Revenue_Type__c = 'Walk-in',
            Assigned_User_Revenue_Allocation__c = 'Not Allocated',
            RecordTypeId = lmsVisitRtId
        );

        Test.startTest();
        Database.executeBatch(new AllocateAssignedUserTargetRevenueBatch());
        Test.stopTest();

        Set<Id> assignedUserIds = new Set<Id>{borgAssigned1.Id, borgAssigned2.Id, mokhAssigned.Id};
        Map<Id, AssignedUserTargetRevenue__c> resultsByAssignedUser = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, Total_Revenue_Calculated__c, AlBorg_Revenue__c, AlMokhtabar_Revenue__c
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :assignedUserIds
        ]) {
            resultsByAssignedUser.put(autr.Assigned_User__c, autr);
        }

        System.assertEquals(600, resultsByAssignedUser.get(borgAssigned1.Id).AlBorg_Revenue__c, 'First Al Borg rep should receive half of Al Borg revenue.');
        System.assertEquals(600, resultsByAssignedUser.get(borgAssigned2.Id).AlBorg_Revenue__c, 'Second Al Borg rep should receive half of Al Borg revenue.');
        System.assertEquals(0, resultsByAssignedUser.get(mokhAssigned.Id).AlBorg_Revenue__c, 'Al Mokhtabar rep should not receive Al Borg revenue.');
        System.assertEquals(0, resultsByAssignedUser.get(mokhAssigned.Id).Total_Revenue_Calculated__c, 'Different-company rep should not receive achievement from Al Borg revenue.');
    }

    @isTest
    static void testAccountManagersSplitInSeparatePoolFromTerritoryManagers() {
        // A doctor account with two Account Managers and one Territory Manager (all Al Borg).
        // Account Managers share within their own pool (count = 2 → each gets half), while the
        // lone Territory Manager keeps the full revenue (TM/SR pool = 1). Proves the AM pool is
        // independent of the TM/SR pool.
        List<Opportunity> existingOpps = [
            SELECT Id, Assigned_User_Revenue_Allocation__c
            FROM Opportunity
            WHERE Assigned_User_Revenue_Allocation__c = 'Not Allocated'
        ];
        for (Opportunity opp : existingOpps) {
            opp.Assigned_User_Revenue_Allocation__c = 'Allocated';
        }
        update existingOpps;

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User amUser1 = createUser('AmBorgOne', 'am_borg_one', 'Al Borg', p.Id);
        User amUser2 = createUser('AmBorgTwo', 'am_borg_two', 'Al Borg', p.Id);
        User tmUser  = createUser('TmBorgOne', 'tm_borg_one', 'Al Borg', p.Id);
        insert new List<User>{amUser1, amUser2, tmUser};

        Account doctor = new Account(Name = 'AM Separate Pool Doctor', AccountType__c = 'Dr Lead');
        insert doctor;

        Assigned_User__c amAssigned1 = new Assigned_User__c(
            Account__c = doctor.Id, User__c = amUser1.Id, Type__c = 'Account Manager', Status__c = 'Active');
        Assigned_User__c amAssigned2 = new Assigned_User__c(
            Account__c = doctor.Id, User__c = amUser2.Id, Type__c = 'Account Manager', Status__c = 'Active');
        Assigned_User__c tmAssigned = new Assigned_User__c(
            Account__c = doctor.Id, User__c = tmUser.Id, Type__c = 'Territory Manager', Status__c = 'Active');
        insert new List<Assigned_User__c>{amAssigned1, amAssigned2, tmAssigned};

        Date visitDate = Date.today();
        insert new List<AssignedUserTargetRevenue__c>{
            new AssignedUserTargetRevenue__c(Assigned_User__c = amAssigned1.Id, Year__c = visitDate.year(), Month__c = visitDate.month(), Type__c = 'Month', Total_Revenue_Calculated__c = 0, AlBorg_Revenue__c = 0),
            new AssignedUserTargetRevenue__c(Assigned_User__c = amAssigned2.Id, Year__c = visitDate.year(), Month__c = visitDate.month(), Type__c = 'Month', Total_Revenue_Calculated__c = 0, AlBorg_Revenue__c = 0),
            new AssignedUserTargetRevenue__c(Assigned_User__c = tmAssigned.Id, Year__c = visitDate.year(), Month__c = visitDate.month(), Type__c = 'Month', Total_Revenue_Calculated__c = 0, AlBorg_Revenue__c = 0)
        };

        Id lmsVisitRtId = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('LMS_Visit').getRecordTypeId();
        insert new Opportunity(
            Name = 'AM Pool Doctor Visit',
            StageName = 'Closed Won',
            CloseDate = visitDate,
            VisitDate__c = visitDate,
            Doctor__c = doctor.Id,
            Amount = 1200,
            finalValue__c = 1200,
            companyId__c = '15',
            Revenue_Type__c = 'Walk-in',
            Assigned_User_Revenue_Allocation__c = 'Not Allocated',
            RecordTypeId = lmsVisitRtId
        );

        Test.startTest();
        Database.executeBatch(new AllocateAssignedUserTargetRevenueBatch());
        Test.stopTest();

        Set<Id> ids = new Set<Id>{amAssigned1.Id, amAssigned2.Id, tmAssigned.Id};
        Map<Id, AssignedUserTargetRevenue__c> byAu = new Map<Id, AssignedUserTargetRevenue__c>();
        for (AssignedUserTargetRevenue__c autr : [
            SELECT Assigned_User__c, AlBorg_Revenue__c, Total_Revenue_Calculated__c
            FROM AssignedUserTargetRevenue__c WHERE Assigned_User__c IN :ids
        ]) {
            byAu.put(autr.Assigned_User__c, autr);
        }

        System.assertEquals(600, byAu.get(amAssigned1.Id).AlBorg_Revenue__c, 'First Account Manager should receive half of Al Borg revenue (AM pool = 2).');
        System.assertEquals(600, byAu.get(amAssigned2.Id).AlBorg_Revenue__c, 'Second Account Manager should receive half of Al Borg revenue (AM pool = 2).');
        System.assertEquals(1200, byAu.get(tmAssigned.Id).AlBorg_Revenue__c, 'Territory Manager should keep full Al Borg revenue; Account Managers must not inflate the TM divider.');
    }

    private static User createUser(String lastName, String usernamePrefix, String company, Id profileId) {
        return new User(
            Alias = usernamePrefix.length() > 8 ? usernamePrefix.substring(0, 8) : usernamePrefix,
            Email = usernamePrefix + '@test.com',
            LastName = lastName,
            ProfileId = profileId,
            UserName = usernamePrefix + DateTime.now().getTime() + '@test.com.invalid',
            Company__c = company,
            BusinessSegment__c = 'AM',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Africa/Cairo'
        );
    }
}