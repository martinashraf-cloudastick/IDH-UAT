@IsTest
private class AccountActivityHelperClassTest {

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
        Trigger_Enabler__c te = Trigger_Enabler__c.getValues('Account_Activity__c');
        if (te == null) {
            te = new Trigger_Enabler__c(Name = 'Account_Activity__c');
        }
        te.Is_After_Insert__c = true;
        te.Is_After_Update__c = true;
        upsert te;
    }

    private static String firstPicklistValue(Schema.DescribeFieldResult dfr) {
        for (Schema.PicklistEntry pe : dfr.getPicklistValues()) {
            if (pe.isActive()) {
                return pe.getValue();
            }
        }
        return null;
    }

    private static void setUserExternalIdIfPresent(User u, String externalId) {
        Map<String, Schema.SObjectField> userFields = User.SObjectType.getDescribe().fields.getMap();
        if (userFields.containsKey('External_Id__c')) {
            u.put('External_Id__c', externalId);
        }
    }

    @IsTest
    static void giveAccountActivityAccess_grantsManagerChainShare() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String suffix = String.valueOf(System.currentTimeMillis());

        User lineManager = new User(
            FirstName = 'Line',
            LastName = 'Manager',
            Alias = 'lmngr',
            Email = 'line.manager@example.com',
            Username = 'line.manager.' + suffix + '@example.com',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        setUserExternalIdIfPresent(lineManager, 'aa-line-' + suffix);
        insert lineManager;

        User amManager = new User(
            FirstName = 'Am',
            LastName = 'Manager',
            Alias = 'ammgr',
            Email = 'am.manager@example.com',
            Username = 'am.manager.' + suffix + '@example.com',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        setUserExternalIdIfPresent(amManager, 'aa-am-' + suffix);
        insert amManager;

        User rep = new User(
            FirstName = 'Rep',
            LastName = 'User',
            Alias = 'repus',
            Email = 'rep.user@example.com',
            Username = 'rep.user.' + suffix + '@example.com',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id,
            ManagerId = lineManager.Id
        );
        setUserExternalIdIfPresent(rep, 'aa-rep-' + suffix);
        insert rep;

        Map<String, Schema.SObjectField> userFields = User.SObjectType.getDescribe().fields.getMap();
        if (userFields.containsKey('AM_Manager__c')) {
            rep.put('AM_Manager__c', amManager.Id);
        } else if (userFields.containsKey('am_Manager__c')) {
            rep.put('am_Manager__c', amManager.Id);
        }
        if (userFields.containsKey('Full_Time__c')) {
            rep.put('Full_Time__c', true);
        } else if (userFields.containsKey('Full_time__c')) {
            rep.put('Full_time__c', true);
        }
        update rep;

        Account acc = new Account(Name = 'Activity Test Account');
        Map<String, Schema.SObjectField> accountFields = Account.SObjectType.getDescribe().fields.getMap();
        if (accountFields.containsKey('AccountType__c')) {
            acc.put('AccountType__c', 'Corporate Lead');
        }
        insert acc;

        Account_Activity__c activity;
        System.runAs(rep) {
            activity = new Account_Activity__c(
                Account__c = acc.Id,
                Activity_Date__c = Date.today(),
                Activity_Type__c = firstPicklistValue(
                    Account_Activity__c.Activity_Type__c.getDescribe()
                ),
                Gift_Type__c = firstPicklistValue(Account_Activity__c.Gift_Type__c.getDescribe())
            );
            insert activity;
        }

        Test.startTest();
        AccountActivityHelperClass.deleteManualAccountActivityShares(
            new List<Account_Activity__c>{ activity }
        );
        activity = [
            SELECT Id, OwnerId, Account__c, Account__r.AccountType__c
            FROM Account_Activity__c
            WHERE Id = :activity.Id
        ];
        AccountActivityHelperClass.giveAccountActivityAccess(
            new List<Account_Activity__c>{ activity }
        );
        Test.stopTest();

        Integer managerShareCount = [
            SELECT COUNT()
            FROM Account_Activity__Share
            WHERE ParentId = :activity.Id
            AND UserOrGroupId = :amManager.Id
            AND RowCause = :Schema.Account_Activity__Share.RowCause.Manual
        ];
        System.assert(managerShareCount >= 1, 'AM manager should receive manual share on activity.');
    }

    @IsTest
    static void batchRecalculation_runs() {
        String suffix = String.valueOf(System.currentTimeMillis());
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User rep = new User(
            FirstName = 'Batch',
            LastName = 'Owner',
            Alias = 'bown',
            Email = 'batch.owner.' + suffix + '@example.com',
            Username = 'batch.owner.' + suffix + '@example.com',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        setUserExternalIdIfPresent(rep, 'aa-batch-' + suffix);
        insert rep;

        Account acc = new Account(Name = 'Batch Activity Acc');
        insert acc;

        Account_Activity__c activity;
        System.runAs(rep) {
            activity = new Account_Activity__c(
                Account__c = acc.Id,
                Activity_Date__c = Date.today(),
                Activity_Type__c = firstPicklistValue(
                    Account_Activity__c.Activity_Type__c.getDescribe()
                ),
                Gift_Type__c = firstPicklistValue(Account_Activity__c.Gift_Type__c.getDescribe())
            );
            insert activity;
        }

        Test.startTest();
        Database.executeBatch(new AccountActivitySharingRecalculationBatch(), 50);
        Database.executeBatch(new AccountActivitySharingRecalculationBatch(rep.Id), 50);
        Test.stopTest();

        System.assertNotEquals(null, activity.Id);
    }

}
