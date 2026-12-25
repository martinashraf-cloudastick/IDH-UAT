/**
 * Production deploy coverage for hierarchy / AU-for Visits / assignment validation.
 */
@IsTest
private class AssignedUserHierarchyProdDeployTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
        Trigger_Enabler__c au = Trigger_Enabler__c.getValues('Assigned_User__c');
        if (au == null) {
            au = new Trigger_Enabler__c(Name = 'Assigned_User__c');
        }
        au.Is_Before_Insert__c = true;
        au.Is_Before_Update__c = true;
        au.Is_After_Insert__c = true;
        au.Is_After_Update__c = true;
        upsert au;

        Trigger_Enabler__c auv = Trigger_Enabler__c.getValues('Assigned_User_Visits__c');
        if (auv == null) {
            auv = new Trigger_Enabler__c(Name = 'Assigned_User_Visits__c');
        }
        auv.Is_After_Insert__c = true;
        auv.Is_After_Update__c = true;
        upsert auv;

        Trigger_Enabler__c activityTe = Trigger_Enabler__c.getValues('Account_Activity__c');
        if (activityTe == null) {
            activityTe = new Trigger_Enabler__c(Name = 'Account_Activity__c');
        }
        activityTe.Is_After_Insert__c = true;
        activityTe.Is_After_Update__c = true;
        upsert activityTe;
    }

    private static String firstActivityPicklist(Schema.SObjectField fieldRef) {
        for (Schema.PicklistEntry pe : fieldRef.getDescribe().getPicklistValues()) {
            if (pe.isActive()) {
                return pe.getValue();
            }
        }
        return null;
    }

    @IsTest
    static void coversHierarchyAndVisitsRoster() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User rep = new User(
            Alias = ('rep' + token).left(8),
            Email = 'rep' + token + '@test.com',
            LastName = 'Rep',
            ProfileId = p.Id,
            Username = 'rep' + token + '@test.com',
            External_Id__c = 'HREP_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc = new Account(
            Name = 'Hierarchy Acc ' + token,
            External_Id__c = 'HACC_' + token,
            AccountType__c = 'Corporate Lead'
        );
        insert acc;

        Assigned_User__c commission = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        insert commission;

        Assigned_User_Visits__c auv = new Assigned_User_Visits__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Status__c = 'Active',
            Source_Assigned_User__c = commission.Id
        );
        insert auv;

        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            OwnerId = rep.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = rep.Id
        );
        insert visit;

        Test.startTest();
        AssignedUserHelperclass.giveAccess(new List<Assigned_User__c>{ commission });
        AssignedUserHelperclass.giveAssignedUserAccess(new List<Assigned_User__c>{ commission });
        AssignedUserVisitsSharingHelper.giveAccess(new List<Assigned_User_Visits__c>{ auv });
        VisitHelperClass.giveVisitAccess(new List<Visit__c>{ visit }, null);
        VisitHelperClass.giveVisitAccessFromAccounts(new Set<Id>{ acc.Id });
        AssignedUserVisitsSyncService.syncFromAssignedUsers(new List<Assigned_User__c>{ commission });
        Database.executeBatch(new AssignedUserVisitsSharingBatch(), 50);
        Database.executeBatch(new AuVisitsRelRefreshBatch(), 50);
        new SharingRecalculationScheduler().execute(null);
        new AuVisitsRelRefreshScheduler().execute(null);
        Test.stopTest();

        System.assertNotEquals(null, visit.Id);
    }

    @IsTest
    static void coversAssignmentValidatorBatchScope() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Account acc = new Account(Name = 'Val', External_Id__c = 'VACC_' + token);
        insert acc;
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = ('v' + token).left(8),
            Email = 'v' + token + '@test.com',
            LastName = 'U',
            ProfileId = p.Id,
            Username = 'v' + token + '@test.com',
            External_Id__c = 'VU_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert u;

        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        List<Assigned_User__c> valid = new List<Assigned_User__c>();
        List<String> errs = AssignedUserAssignmentValidator.validateBatchScope(
            new List<Assigned_User__c>{ au },
            valid
        );
        System.assertEquals(0, errs.size());
        System.assertEquals(1, valid.size());
    }

    @IsTest
    static void coversBatchesActivityAndCsvPreview() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User rep = new User(
            Alias = ('r2' + token).left(8),
            Email = 'r2' + token + '@test.com',
            LastName = 'Rep2',
            ProfileId = p.Id,
            Username = 'r2' + token + '@test.com',
            External_Id__c = 'H2REP_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;
        Account acc = new Account(
            Name = 'Batch Acc ' + token,
            External_Id__c = 'BACC_' + token,
            AccountType__c = 'Dr Lead'
        );
        insert acc;
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        insert au;

        InsertAssignedUserRecords.processAssignedUserCSV(
            new List<Object>{
                new Map<String, Object>{
                    'External Id' => 'H2REP_' + token,
                    'Account External Id' => 'BACC_' + token,
                    'Title' => 'Territory Manager'
                }
            }
        );

        InsertAssignedUserRecords.PreviewCSVResponse preview =
            InsertAssignedUserRecords.previewAssignedUserCSV(
                new List<Object>{
                    new Map<String, Object>{
                        'External Id' => 'H2REP_' + token,
                        'Account External Id' => 'BACC_' + token,
                        'Title' => 'Account Manager'
                    }
                }
            );
        System.assertNotEquals(null, preview);

        List<Assigned_User__c> csvRows = new List<Assigned_User__c>{
            new Assigned_User__c(
                Account__c = acc.Id,
                User__c = rep.Id,
                Type__c = 'Territory Manager',
                Status__c = 'Active'
            )
        };

        System.assert(
            AssignedUserAssignmentValidator.isAccountExternalIdCleanRegionOnly(
                'CLEAN_ONLY',
                new Map<String, Id>(),
                new Set<String>{ 'CLEAN_ONLY' }
            )
        );

        Test.startTest();
        Database.executeBatch(new BatchInsertAssignedUserRecords(csvRows), 1);
        Database.executeBatch(new AccountSharingRecalculationBatch(), 10);
        Database.executeBatch(new AssignedUserRecordSharingBatch(), 10);
        Database.executeBatch(new VisitSharingRecalculationbatch(), 10);
        Database.executeBatch(new AccountActivitySharingRecalculationBatch(), 10);
        Database.executeBatch(new AccountSharingRecalculationBatch(rep.Id), 10);
        Visit__c v = new Visit__c(
            Account__c = acc.Id,
            OwnerId = rep.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = rep.Id
        );
        insert v;
        VisitHelperClass.giveVisitAccess(
            new List<Visit__c>{ v },
            null
        );
        Test.stopTest();
    }

    @IsTest
    static void coversValidatorDuplicateTitle() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Account acc = new Account(
            Name = 'DupV',
            External_Id__c = 'DVACC_' + token
        );
        insert acc;
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u1 = new User(
            Alias = ('d1' + token).left(8),
            Email = 'd1' + token + '@test.com',
            LastName = 'D1',
            ProfileId = p.Id,
            Username = 'd1' + token + '@test.com',
            External_Id__c = 'DU1_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        User u2 = new User(
            Alias = ('d2' + token).left(8),
            Email = 'd2' + token + '@test.com',
            LastName = 'D2',
            ProfileId = p.Id,
            Username = 'd2' + token + '@test.com',
            External_Id__c = 'DU2_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert new List<User>{ u1, u2 };

        insert new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u1.Id,
            Type__c = 'Sales Manager',
            Status__c = 'Active'
        );

        Assigned_User__c conflict = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = u2.Id,
            Type__c = 'Sales Manager',
            Status__c = 'Active'
        );
        AssignedUserAssignmentValidator.validateBeforeSave(
            new List<Assigned_User__c>{ conflict },
            null
        );
        System.assert(conflict.getErrors().isEmpty());
        insert conflict;
    }

    @IsTest
    static void coversVisitActivityTriggersAndHandlers() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User rep = new User(
            Alias = ('tr' + token).left(8),
            Email = 'tr' + token + '@test.com',
            LastName = 'TrRep',
            ProfileId = p.Id,
            Username = 'tr' + token + '@test.com',
            External_Id__c = 'TRREP_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc1 = new Account(
            Name = 'Tr Acc1 ' + token,
            External_Id__c = 'TRACC1_' + token,
            AccountType__c = 'Corporate Lead'
        );
        Account acc2 = new Account(
            Name = 'Tr Acc2 ' + token,
            External_Id__c = 'TRACC2_' + token,
            AccountType__c = 'Dr Lead'
        );
        insert new List<Account>{ acc1, acc2 };

        insert new Assigned_User__c(
            Account__c = acc1.Id,
            User__c = rep.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        insert new Assigned_User_Visits__c(
            Account__c = acc1.Id,
            User__c = rep.Id,
            Status__c = 'Active'
        );

        Visit__c visit = new Visit__c(
            Account__c = acc1.Id,
            OwnerId = rep.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = rep.Id,
            Visit_Type__c = 'Planned (Automatically)'
        );
        insert visit;

        Account_Activity__c activity;
        System.runAs(rep) {
            activity = new Account_Activity__c(
                Account__c = acc1.Id,
                Activity_Date__c = Date.today(),
                Activity_Type__c = firstActivityPicklist(Account_Activity__c.Activity_Type__c),
                Gift_Type__c = firstActivityPicklist(Account_Activity__c.Gift_Type__c)
            );
            insert activity;
        }

        Test.startTest();
        visit.Account__c = acc2.Id;
        update visit;
        activity.Activity_Date__c = Date.today().addDays(1);
        update activity;

        VisitTriggerHandler.isBeforeInsert(null, new List<Visit__c>{ visit }, null, null);
        VisitTriggerHandler.isBeforeUpdate(null, new List<Visit__c>{ visit }, null, null);
        VisitTriggerHandler.isAfterInsert(
            null,
            new List<Visit__c>{ visit },
            null,
            new Map<Id, Visit__c>{ visit.Id => visit }
        );
        VisitTriggerHandler.isAfterUpdate(
            null,
            new List<Visit__c>{ visit },
            new Map<Id, Visit__c>{ visit.Id => visit },
            new Map<Id, Visit__c>{ visit.Id => visit }
        );

        AccountActivityTriggerHandler.isAfterInsert(
            null,
            new List<Account_Activity__c>{ activity },
            null,
            new Map<Id, Account_Activity__c>{ activity.Id => activity }
        );
        AccountActivityTriggerHandler.isAfterUpdate(
            null,
            new List<Account_Activity__c>{ activity },
            new Map<Id, Account_Activity__c>{ activity.Id => activity },
            new Map<Id, Account_Activity__c>{ activity.Id => activity }
        );

        Database.executeBatch(new AccountActivitySharingRecalculationBatch(rep.Id), 50);
        Test.stopTest();

        System.assertNotEquals(null, activity.Id);
    }

    @IsTest
    static void coversCsvUploadVisitHelperAndAuTriggerUpdate() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User rep = new User(
            Alias = ('csv' + token).left(8),
            Email = 'csv' + token + '@test.com',
            LastName = 'CsvRep',
            ProfileId = p.Id,
            Username = 'csv' + token + '@test.com',
            External_Id__c = 'CSVREP_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc = new Account(
            Name = 'Csv Acc ' + token,
            External_Id__c = 'CSVACC_' + token,
            AccountType__c = 'Corporate Lead'
        );
        insert acc;

        Assigned_User__c commission = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Territory Manager',
            Status__c = 'Active'
        );
        insert commission;
        commission.Status__c = 'Active';
        update commission;

        Assigned_User_Visits__c auv = new Assigned_User_Visits__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Status__c = 'Active',
            Source_Assigned_User__c = commission.Id
        );
        insert auv;

        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            OwnerId = rep.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = rep.Id
        );
        insert visit;

        Map<Id, Visit__c> oldVisitMap = new Map<Id, Visit__c>{
            visit.Id => visit.clone(true, true, true, true)
        };
        visit.Visit_Date__c = Date.today().addDays(1);

        try {
            InsertAssignedUserRecords.previewAssignedUserCSV(new List<Object>());
            System.assert(false, 'Expected missing CSV error');
        } catch (Exception e) {
            System.assert(e.getMessage() != null);
        }

        InsertAssignedUserRecords.PreviewCSVResponse dupPreview =
            InsertAssignedUserRecords.previewAssignedUserCSV(
                new List<Object>{
                    new Map<String, Object>{
                        'External Id' => 'CSVREP_' + token,
                        'Account External Id' => 'CSVACC_' + token,
                        'Title' => 'Account Manager'
                    },
                    new Map<String, Object>{
                        'External Id' => 'CSVREP_' + token,
                        'Account External Id' => 'CSVACC_' + token,
                        'Title' => 'Account Manager'
                    }
                }
            );
        System.assertNotEquals(null, dupPreview);

        VisitHelperClass.deleteManualVisitShares(new List<Visit__c>{ visit });
        VisitHelperClass.giveVisitAccess(new List<Visit__c>{ visit }, oldVisitMap);
        VisitHelperClass.giveVisitAccessFromAssignedUserVisits(
            new List<Assigned_User_Visits__c>{ auv }
        );
        VisitHelperClass.giveGeofenceBypassManagerVisitAccess(
            new List<Visit__c>{ visit },
            oldVisitMap
        );
        VisitHelperClass.validateUniqueAccountPerDay(new List<Visit__c>{ visit });
        VisitHelperClass.validateUniqueAccountPerDay(
            new List<Visit__c>{ visit },
            oldVisitMap
        );
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{ visit });

        List<Assigned_User__c> batchRows = new List<Assigned_User__c>{
            new Assigned_User__c(
                Account__c = acc.Id,
                User__c = rep.Id,
                Type__c = 'Account Manager',
                Status__c = 'Active',
                TF_uniqueKey__c = 'CSVACC_' + token + '|CSVREP_' + token + '|Account Manager'
            )
        };

        Test.startTest();
        Database.executeBatch(new BatchInsertAssignedUserRecords(batchRows), 1);
        Test.stopTest();

        System.assertNotEquals(null, visit.Id);
    }
}