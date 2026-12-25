@IsTest
private class ContactPersonDetailTriggerHandlerTest {
    @TestSetup
    static void setup() {
        if (Trigger_Enabler__c.getValues('Account') == null) {
            insert new Trigger_Enabler__c(
                Name = 'Account',
                Is_Before_Insert__c = false,
                Is_After_Insert__c = false,
                Is_After_Update__c = false
            );
        }
    }

    @IsTest
    static void allowsUpToTwentyContactsPerAccount() {
        Account acc = new Account(Name = 'Contact Person Test Account', AccountType__c = 'Dr Lead');
        insert acc;

        List<Contact_Person_Detail__c> rows = new List<Contact_Person_Detail__c>();
        for (Integer i = 1; i <= 20; i++) {
            rows.add(
                new Contact_Person_Detail__c(
                    Name = 'Contact ' + i,
                    Account__c = acc.Id,
                    Contact_Person_Title__c = 'Title ' + i
                )
            );
        }
        insert rows;

        Contact_Person_Detail__c extra = new Contact_Person_Detail__c(
            Name = 'Contact 21',
            Account__c = acc.Id
        );

        Test.startTest();
        try {
            insert extra;
            System.assert(false, 'Expected limit validation');
        } catch (DmlException expected) {
            System.assert(true, 'Insert blocked at 21');
        }
        Test.stopTest();
    }

    @IsTest
    static void allowsReassignBetweenAccountsWithinLimit() {
        Account firstAccount = new Account(Name = 'CP Account A', AccountType__c = 'Dr Lead');
        Account secondAccount = new Account(Name = 'CP Account B', AccountType__c = 'Dr Lead');
        insert new List<Account>{ firstAccount, secondAccount };

        Contact_Person_Detail__c movable = new Contact_Person_Detail__c(
            Name = 'Movable Contact',
            Account__c = firstAccount.Id
        );
        insert movable;

        movable.Account__c = secondAccount.Id;
        update movable;

        System.assertEquals(secondAccount.Id, [SELECT Account__c FROM Contact_Person_Detail__c WHERE Id = :movable.Id].Account__c);
    }
}