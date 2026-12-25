@IsTest
private class VisitContactPersonInvocableTest {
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
        if (Trigger_Enabler__c.getValues('Visit__c') == null) {
            insert new Trigger_Enabler__c(
                Name = 'Visit__c',
                Is_Before_Insert__c = false,
                Is_After_Insert__c = false,
                Is_After_Update__c = false
            );
        }
    }

    private static Account createAccount(String name) {
        Account acc = new Account(Name = name, AccountType__c = 'Dr Lead');
        insert acc;
        return acc;
    }

    private static Visit__c createVisit(Id accountId) {
        Visit__c visit = new Visit__c(
            Account__c = accountId,
            Visit_Date__c = Date.today(),
            Assigned_To__c = UserInfo.getUserId()
        );
        insert visit;
        return visit;
    }

    @IsTest
    static void savesSelectedContactsAndReplacesPriorRows() {
        Account acc = createAccount('Visit Contact Account');

        Contact_Person_Detail__c first = new Contact_Person_Detail__c(
            Name = 'Ahmed Ali',
            Account__c = acc.Id,
            Contact_Person_Title__c = 'Cardiology',
            Contact_Person_Mobile__c = '01011111111'
        );
        Contact_Person_Detail__c second = new Contact_Person_Detail__c(
            Name = 'Mina Sameh',
            Account__c = acc.Id,
            Contact_Person_Title__c = 'Neurology',
            Contact_Person_Mobile__c = '01022222222'
        );
        insert new List<Contact_Person_Detail__c>{ first, second };

        Visit__c visit = createVisit(acc.Id);

        VisitContactPersonInvocable.Request request = new VisitContactPersonInvocable.Request();
        request.visitId = visit.Id;
        request.selectedContacts = new List<Contact_Person_Detail__c>{ first };

        Test.startTest();
        List<VisitContactPersonInvocable.Response> responses = VisitContactPersonInvocable.save(
            new List<VisitContactPersonInvocable.Request>{ request }
        );
        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(true, responses[0].success);
        System.assertEquals(1, responses[0].recordsCreated);

        List<Visit_Contact_Person__c> junction = [
            SELECT Contact_Person_Name__c, Contact_Person_Title__c
            FROM Visit_Contact_Person__c
            WHERE Visit__c = :visit.Id
        ];
        System.assertEquals(1, junction.size());
        System.assertEquals('Ahmed Ali', junction[0].Contact_Person_Name__c);

        request.selectedContacts = new List<Contact_Person_Detail__c>{ first, second };
        VisitContactPersonInvocable.save(new List<VisitContactPersonInvocable.Request>{ request });

        System.assertEquals(
            2,
            [SELECT COUNT() FROM Visit_Contact_Person__c WHERE Visit__c = :visit.Id]
        );
    }

    @IsTest
    static void requiresSelectionWhenAccountHasActiveContacts() {
        Account acc = createAccount('Requires Selection Account');
        insert new Contact_Person_Detail__c(Name = 'Only Contact', Account__c = acc.Id);

        Visit__c visit = createVisit(acc.Id);

        VisitContactPersonInvocable.Request request = new VisitContactPersonInvocable.Request();
        request.visitId = visit.Id;

        VisitContactPersonInvocable.Response response = VisitContactPersonInvocable.save(
            new List<VisitContactPersonInvocable.Request>{ request }
        )[0];

        System.assertEquals(false, response.success);
        System.assertEquals(0, [SELECT COUNT() FROM Visit_Contact_Person__c WHERE Visit__c = :visit.Id]);
    }

    @IsTest
    static void skipsRequirementWhenNoContactsConfigured() {
        Account acc = createAccount('No Contacts Account');

        Visit__c visit = createVisit(acc.Id);

        VisitContactPersonInvocable.Request request = new VisitContactPersonInvocable.Request();
        request.visitId = visit.Id;

        VisitContactPersonInvocable.Response response = VisitContactPersonInvocable.save(
            new List<VisitContactPersonInvocable.Request>{ request }
        )[0];

        System.assertEquals(true, response.success);
        System.assertEquals(0, [SELECT COUNT() FROM Visit_Contact_Person__c WHERE Visit__c = :visit.Id]);
    }
}