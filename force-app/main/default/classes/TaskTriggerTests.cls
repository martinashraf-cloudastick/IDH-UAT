@IsTest
private class TaskTriggerTests {

    // Reusable values
    private static final String OK_SUBJECT = 'Test Task';
    private static final String OK_STATUS  = 'Not Started';
    private static final String OK_PRI     = 'Normal';

    @testSetup
    static void setupData() {
	TestDataFactory.createCustomSettings(true);
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];

        Account a = new Account(Name = 'Acme', AccountType__c = 'Corporate Lead');
        insert a;

        Visit__c v1 = new Visit__c(
            Account__c    = a.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = u.Id
        );
        
        Visit__c v2 = new Visit__c(
            Account__c    = a.Id,
            Visit_Date__c = Date.today().addDays(1),
            Assigned_To__c = u.Id
        );
        
        insert new List<Visit__c>{ v1, v2 };
    }

    @IsTest
    static void test_FirstTaskAllowed_SecondTaskBlocked_DBPath() {
        // Pull visits created in @testSetup
        List<Visit__c> visits = [SELECT Id FROM Visit__c ORDER BY CreatedDate LIMIT 2];
        System.assertEquals(2, visits.size(), 'Expected 2 visits from setup');

        Visit__c v1 = visits[0];

        // 1) First task on v1: should succeed
        Task t1 = new Task(
            Subject  = OK_SUBJECT,
            Status   = OK_STATUS,
            Priority = OK_PRI,
            WhatId   = v1.Id
        );

        Test.startTest();
        insert t1; // triggers fire (before + after insert)
        Test.stopTest();

        System.assertNotEquals(null, t1.Id, 'First task should insert successfully');

        // 2) Second task on same v1: should be blocked by DB conflict path
        Task t2 = new Task(
            Subject  = 'Second on same visit',
            Status   = OK_STATUS,
            Priority = OK_PRI,
            WhatId   = v1.Id
        );

        Boolean blocked = false;
        try {
            insert t2;
        } catch (DmlException e) {
            blocked = true;
            System.assert(
                e.getDmlMessage(0).contains('check-in'),
                'Expected helper error message to mention "check-in", got: ' + e.getDmlMessage(0)
            );
        }
        System.assert(blocked, 'Second task to same Visit should have been blocked');
    }

    @IsTest
    static void test_IntraBatchDuplicates_BothBlocked() {
        Visit__c v2 = [SELECT Id FROM Visit__c ORDER BY CreatedDate DESC LIMIT 1];

        Task a = new Task(
            Subject  = OK_SUBJECT,
            Status   = OK_STATUS,
            Priority = OK_PRI,
            WhatId   = v2.Id
        );
        Task b = new Task(
            Subject  = OK_SUBJECT + ' #2',
            Status   = OK_STATUS,
            Priority = OK_PRI,
            WhatId   = v2.Id
        );

        Test.startTest();
        Database.SaveResult[] sr = Database.insert(new List<Task>{ a, b }, /*allOrNone*/ false);
        Test.stopTest();

        System.assertEquals(2, sr.size(), 'Expected two save results');
        System.assertEquals(false, sr[0].isSuccess(), 'First intra-batch duplicate should fail');
        System.assertEquals(false, sr[1].isSuccess(), 'Second intra-batch duplicate should fail');
        System.assert(
            sr[0].getErrors()[0].getMessage().contains('check-in') ||
            sr[0].getErrors()[0].getMessage().contains('Only one task per visit'),
            'Expected helper error on first record'
        );
        System.assert(
            sr[1].getErrors()[0].getMessage().contains('check-in') ||
            sr[1].getErrors()[0].getMessage().contains('Only one task per visit'),
            'Expected helper error on second record'
        );
    }

    @IsTest
    static void test_TaskOnNonVisit_AllowsInsert() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Task t = new Task(
            Subject  = 'Non-Visit related',
            Status   = OK_STATUS,
            Priority = OK_PRI,
            WhatId   = acc.Id // Not a Visit__c
        );

        Test.startTest();
        insert t;
        Test.stopTest();

        System.assertNotEquals(null, t.Id, 'Task unrelated to Visit should insert');
    }
}