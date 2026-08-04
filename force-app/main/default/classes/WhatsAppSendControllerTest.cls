@isTest
private class WhatsAppSendControllerTest {
    private class WhatsAppHttpMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            WhatsAppMessagingService.lastRequestBody = req.getBody();
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{"messages":[{"id":"wamid.test123"}]}');
            return res;
        }
    }

    private class WhatsAppHttpErrorMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            WhatsAppMessagingService.lastRequestBody = req.getBody();
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(400);
            res.setBody('{"error":{"message":"Invalid phone number"}}');
            return res;
        }
    }

    @TestSetup
    static void makeData() {
        TestDataFactory.createCustomSettings(true);

        Account acc = new Account(
            Name = 'WhatsApp Newsletter Account',
            Phone = '0225555555',
            Mobile__c = '01012345678',
            WhatsApp_Opt_In__c = false
        );
        insert acc;

        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;

        // ponytail: reuse running user — creating Users hits External_Id__c collisions in this org.
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = UserInfo.getUserId()
        );
        insert visit;

        Newsletter__c newsletter = new Newsletter__c(
            Name = 'WhatsApp Newsletter Doc',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert newsletter;

        insert new Visit_NewsLetter__c(
            Visit__c = visit.Id,
            Newsletter__c = newsletter.Id,
            Name = newsletter.Name
        );
    }

    private static Visit__c getVisit() {
        return [SELECT Id, Account__c FROM Visit__c LIMIT 1];
    }

    private static Visit_NewsLetter__c getJunction() {
        return [SELECT Id FROM Visit_NewsLetter__c LIMIT 1];
    }

    private static void activateConfiguredTestConfig() {
        WhatsApp_Config__mdt cfg = new WhatsApp_Config__mdt();
        cfg.DeveloperName = 'Default';
        cfg.Is_Active__c = true;
        cfg.Phone_Number_Id__c = '123456789';
        cfg.Access_Token__c = 'test-token';
        cfg.Template_Name__c = 'mk_newsletter_share';
        cfg.Template_Language__c = 'en';
        cfg.Api_Version__c = 'v21.0';
        WhatsAppMessagingService.testConfigOverride = cfg;
    }

    /** Forces an unconfigured state so tests do not depend on org CMDT data. */
    private static void activateUnconfiguredTestConfig() {
        WhatsApp_Config__mdt cfg = new WhatsApp_Config__mdt();
        cfg.DeveloperName = 'Default';
        cfg.Is_Active__c = false;
        cfg.Phone_Number_Id__c = null;
        cfg.Access_Token__c = null;
        cfg.Template_Name__c = null;
        cfg.Template_Language__c = null;
        WhatsAppMessagingService.testConfigOverride = cfg;
    }

    @isTest
    static void getSendContext_readsOptInWithoutWriting() {
        activateUnconfiguredTestConfig();
        Visit__c visit = getVisit();
        Account beforeAcc = [
            SELECT WhatsApp_Opt_In__c FROM Account WHERE Id = :visit.Account__c
        ];
        System.assertEquals(false, beforeAcc.WhatsApp_Opt_In__c);

        Test.startTest();
        WhatsAppSendController.SendContext ctx = WhatsAppSendController.getSendContext(visit.Id);
        Test.stopTest();

        System.assertEquals(visit.Id, ctx.visitId);
        System.assertEquals(false, ctx.optIn);
        System.assertEquals('+201012345678', ctx.defaultPhone);
        System.assertEquals(false, ctx.isConfigured);
        Account afterAcc = [
            SELECT WhatsApp_Opt_In__c FROM Account WHERE Id = :visit.Account__c
        ];
        System.assertEquals(false, afterAcc.WhatsApp_Opt_In__c);
    }

    @isTest
    static void normalizePhone_appliesEgyptCode() {
        System.assertEquals('+201012345678', WhatsAppSendController.normalizePhone('01012345678'));
        System.assertEquals('+201012345678', WhatsAppSendController.normalizePhone('1012345678'));
        System.assertEquals('+201012345678', WhatsAppSendController.normalizePhone('201012345678'));
        System.assertEquals('+201012345678', WhatsAppSendController.normalizePhone('+201012345678'));
        System.assertEquals('+971501111111', WhatsAppSendController.normalizePhone('+971501111111'));
    }

    @isTest
    static void send_blocksWhenNotConfigured() {
        activateUnconfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            new List<Id>{ junction.Id },
            '01012345678'
        );
        Test.stopTest();

        System.assertEquals(0, result.sentCount);
        System.assertEquals(1, result.failedCount);
        System.assert(result.items[0].errorMessage.contains('WhatsApp'));
        System.assertEquals(
            1,
            [SELECT COUNT() FROM WhatsApp_Send_Log__c WHERE Status__c = 'Failed']
        );
    }

    @isTest
    static void send_successTemplateMessageNoVariables() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            new List<Id>{ junction.Id },
            '01099998888'
        );
        Test.stopTest();

        System.assertEquals(1, result.sentCount);
        System.assertEquals(0, result.failedCount);
        System.assertEquals(true, result.items[0].success);
        System.assertEquals('wamid.test123', result.items[0].metaMessageId);

        String reqBody = WhatsAppMessagingService.lastRequestBody;
        System.assertNotEquals(null, reqBody);
        System.assert(reqBody.contains('"type":"template"'), reqBody);
        System.assert(reqBody.contains('"name":"mk_newsletter_share"'), reqBody);
        System.assert(reqBody.contains('"code":"en"'), reqBody);
        System.assert(!reqBody.contains('"components"'), reqBody);
        System.assert(!reqBody.contains('"text"'), reqBody);

        Visit_NewsLetter__c refreshed = [
            SELECT WhatsApp_Sent__c, WhatsApp_Recipient_Phone__c
            FROM Visit_NewsLetter__c
            WHERE Id = :junction.Id
        ];
        System.assertEquals(true, refreshed.WhatsApp_Sent__c);
        System.assertEquals('+201099998888', refreshed.WhatsApp_Recipient_Phone__c);
        System.assertEquals(
            1,
            [SELECT COUNT() FROM WhatsApp_Send_Log__c WHERE Status__c = 'Sent']
        );

        WhatsApp_Send_Log__c logRow = [
            SELECT Document_URL__c, Phone_Source__c FROM WhatsApp_Send_Log__c LIMIT 1
        ];
        System.assertEquals(null, logRow.Document_URL__c);
        System.assertEquals('Manual', logRow.Phone_Source__c);
    }

    @isTest
    static void send_apiErrorLogged() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpErrorMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            new List<Id>{ junction.Id },
            '+201012345678'
        );
        Test.stopTest();

        System.assertEquals(0, result.sentCount);
        System.assertEquals(1, result.failedCount);
        System.assert(result.items[0].errorMessage.contains('Invalid phone number'));
        Account refreshed = [
            SELECT WhatsApp_Opt_In__c FROM Account WHERE Id = :visit.Account__c
        ];
        System.assertEquals(false, refreshed.WhatsApp_Opt_In__c);
    }

    @isTest
    static void send_optsInOnlyOnSuccess() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        acc.WhatsApp_Opt_In__c = false;
        update acc;

        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            new List<Id>{ junction.Id },
            '+201012345678'
        );
        Test.stopTest();

        System.assertEquals(1, result.sentCount);
        Account refreshed = [SELECT WhatsApp_Opt_In__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals(true, refreshed.WhatsApp_Opt_In__c);

        WhatsApp_Send_Log__c logRow = [
            SELECT Phone_Source__c FROM WhatsApp_Send_Log__c LIMIT 1
        ];
        System.assertEquals('Account.Mobile__c', logRow.Phone_Source__c);
    }

    @isTest
    static void send_rejectsOverMaxSelected() {
        activateConfiguredTestConfig();
        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();
        List<Id> tooMany = new List<Id>();
        for (Integer i = 0; i < 21; i++) {
            tooMany.add(junction.Id);
        }
        // After de-dupe size is 1 — need 21 distinct ids. Use same id 21 times only
        // de-dupes to 1; create extra junctions instead.
        Newsletter__c nl = [SELECT Id, Name FROM Newsletter__c LIMIT 1];
        List<Visit_NewsLetter__c> extras = new List<Visit_NewsLetter__c>();
        for (Integer i = 0; i < 20; i++) {
            extras.add(
                new Visit_NewsLetter__c(
                    Visit__c = visit.Id,
                    Newsletter__c = nl.Id,
                    Name = nl.Name + ' ' + i
                )
            );
        }
        insert extras;
        List<Id> ids = new List<Id>();
        for (Visit_NewsLetter__c row : [
            SELECT Id FROM Visit_NewsLetter__c WHERE Visit__c = :visit.Id
        ]) {
            ids.add(row.Id);
        }
        System.assert(ids.size() >= 21);

        Boolean threw = false;
        try {
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                ids,
                '01012345678'
            );
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Expected max-selection AuraHandledException');
    }

    @isTest
    static void messagingService_buildTemplatePayload_smoke() {
        Map<String, Object> payload = WhatsAppMessagingService.buildTemplatePayload(
            '+201012345678',
            'mk_newsletter_share',
            'en'
        );
        System.assertEquals('whatsapp', payload.get('messaging_product'));
        System.assertEquals('201012345678', payload.get('to'));
        System.assertEquals('template', payload.get('type'));
        System.assert(!payload.containsKey('components'), 'Template has no variables');

        Map<String, Object> template = (Map<String, Object>) payload.get('template');
        System.assertEquals('mk_newsletter_share', template.get('name'));
        Map<String, Object> language = (Map<String, Object>) template.get('language');
        System.assertEquals('en', language.get('code'));
    }
}