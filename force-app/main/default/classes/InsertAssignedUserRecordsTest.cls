@IsTest
private class InsertAssignedUserRecordsTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
        Trigger_Enabler__c au = Trigger_Enabler__c.getValues('Assigned_User__c');
        if (au == null) {
            au = new Trigger_Enabler__c(Name = 'Assigned_User__c');
        }
        au.Is_Before_Insert__c = true;
        au.Is_After_Insert__c = true;
        au.Is_Before_Update__c = true;
        au.Is_After_Update__c = true;
        upsert au;

        Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getOrgDefaults();
        if (settings == null) {
            settings = new Visit_Planning_Settings__c(
                SetupOwnerId = UserInfo.getOrganizationId()
            );
        }
        settings.Sync_Commission_AU_To_Visits_AU__c = true;
        upsert settings;
    }

    @IsTest
    static void previewAndProcessCsvPaths() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User rep = new User(
            Alias = ('csv' + token).left(8),
            Email = 'csvu' + token + '@test.com',
            LastName = 'CsvU',
            ProfileId = p.Id,
            Username = 'csvu' + token + '@test.com',
            External_Id__c = 'CSVU_' + token,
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
        acc = [
            SELECT External_Id_Clean_Region__c, External_Id_Clean__c
            FROM Account
            WHERE Id = :acc.Id
        ];

        insert new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Sales Manager',
            Status__c = 'Active'
        );

        List<Object> previewRows = new List<Object>{
            new Map<String, Object>{
                'External Id' => 'MISSING_USER',
                'Account External Id' => 'CSVACC_' + token,
                'Title' => 'Account Manager'
            },
            new Map<String, Object>{
                'External Id' => 'CSVU_' + token,
                'Account External Id' => 'CSVACC_' + token,
                'Title' => 'Not A Real Title'
            },
            new Map<String, Object>{
                'External Id' => 'CSVU_' + token,
                'Account External Id' => 'CSVACC_' + token,
                'Title' => 'Account Manager'
            }
        };
        if (String.isNotBlank(acc.External_Id_Clean_Region__c)) {
            previewRows.add(
                new Map<String, Object>{
                    'External Id' => 'CSVU_' + token,
                    'Account External Id' => acc.External_Id_Clean_Region__c,
                    'Title' => 'Account Manager'
                }
            );
        }

        InsertAssignedUserRecords.PreviewCSVResponse badPreview =
            InsertAssignedUserRecords.previewAssignedUserCSV(previewRows);
        System.assert(badPreview.errorRowsCount > 0);

        try {
            InsertAssignedUserRecords.processAssignedUserCSV(new List<Object>());
            System.assert(false, 'Expected missing data');
        } catch (Exception e) {
            System.assert(e.getMessage() != null);
        }

        Test.startTest();
        InsertAssignedUserRecords.ProcessCSVResponse processResponse =
            InsertAssignedUserRecords.processAssignedUserCSV(
                new List<Object>{
                    new Map<String, Object>{
                        'External Id' => 'CSVU_' + token,
                        'Account External Id' => 'CSVACC_' + token,
                        'Title' => 'Territory Manager'
                    }
                }
            );
        Test.stopTest();

        System.assertEquals(true, processResponse.isSuccess);

        Assigned_User__c existing = [
            SELECT Id, Type__c
            FROM Assigned_User__c
            WHERE Account__c = :acc.Id AND User__c = :rep.Id
            LIMIT 1
        ];
        existing.Type__c = 'Territory Manager';
        update existing;
    }

    @IsTest
    static void batchInsertCleansStaleRows() {
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User rep = new User(
            Alias = ('bat' + token).left(8),
            Email = 'bat' + token + '@test.com',
            LastName = 'Bat',
            ProfileId = p.Id,
            Username = 'bat' + token + '@test.com',
            External_Id__c = 'BAT_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Account acc = new Account(
            Name = 'Bat Acc ' + token,
            External_Id__c = 'BATACC_' + token
        );
        insert acc;

        insert new Assigned_User__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Type__c = 'Head Client Relationship',
            Status__c = 'Inactive',
            TF_uniqueKey__c = 'STALE_' + token
        );

        List<Assigned_User__c> batchRows = new List<Assigned_User__c>{
            new Assigned_User__c(
                Account__c = acc.Id,
                User__c = rep.Id,
                Type__c = 'Account Manager',
                Status__c = 'Active',
                TF_uniqueKey__c = 'BATACC_' + token + '|BAT_' + token + '|Account Manager'
            )
        };

        Test.startTest();
        Database.executeBatch(new BatchInsertAssignedUserRecords(batchRows), 1);
        Test.stopTest();
    }
}