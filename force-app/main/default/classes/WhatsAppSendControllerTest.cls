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
            End_Date__c = Date.today().addDays(1),
            Files__c = 'https://example.com/test-newsletter.pdf'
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

    private static List<WhatsAppSendController.DocumentSelection> sel(
        Id visitNewsletterId,
        String contentDocumentId
    ) {
        WhatsAppSendController.DocumentSelection s = new WhatsAppSendController.DocumentSelection();
        s.visitNewsletterId = visitNewsletterId;
        s.contentDocumentId = contentDocumentId;
        s.documentKey = String.valueOf(visitNewsletterId)
            + '-'
            + (String.isNotBlank(contentDocumentId) ? contentDocumentId : 'url');
        return new List<WhatsAppSendController.DocumentSelection>{ s };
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
            sel(junction.Id, null),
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
            sel(junction.Id, null),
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
        System.assert(reqBody.contains('"policy":"deterministic"'), reqBody);
        // Template has a DOCUMENT header — expect the header component with the newsletter URL.
        System.assert(reqBody.contains('"type":"header"'), 'Expected header component: ' + reqBody);
        System.assert(reqBody.contains('"type":"document"'), 'Expected document param: ' + reqBody);
        System.assert(reqBody.contains('example.com'), 'Expected document URL in body: ' + reqBody);
        System.assert(!reqBody.contains('"text"'), reqBody);

        Visit_NewsLetter__c refreshed = [
            SELECT WhatsApp_Sent__c, WhatsApp_Recipient_Phone__c
            FROM Visit_NewsLetter__c
            WHERE Id = :junction.Id
        ];
        // Per-document tracking uses send logs — junction flag is no longer stamped.
        System.assertEquals(false, refreshed.WhatsApp_Sent__c);
        System.assertEquals(
            1,
            [SELECT COUNT() FROM WhatsApp_Send_Log__c WHERE Status__c = 'Sent']
        );

        WhatsApp_Send_Log__c logRow = [
            SELECT Document_URL__c, Phone_Source__c FROM WhatsApp_Send_Log__c LIMIT 1
        ];
        System.assertEquals('https://example.com/test-newsletter.pdf', logRow.Document_URL__c);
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
            sel(junction.Id, null),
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
            sel(junction.Id, null),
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
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();
        List<WhatsAppSendController.DocumentSelection> tooMany =
            new List<WhatsAppSendController.DocumentSelection>();
        for (Integer i = 0; i < 21; i++) {
            WhatsAppSendController.DocumentSelection s = new WhatsAppSendController.DocumentSelection();
            s.visitNewsletterId = junction.Id;
            s.contentDocumentId = '06900000000000' + String.valueOf(i).leftPad(3, '0');
            s.documentKey = String.valueOf(junction.Id) + '-' + s.contentDocumentId;
            tooMany.add(s);
        }

        Boolean threw = false;
        try {
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                tooMany,
                '01012345678'
            );
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Expected max-selection AuraHandledException');
    }

    private class CequensHttpErrorMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            WhatsAppMessagingService.lastRequestBody = req.getBody();
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(400);
            res.setBody(
                '{"meta":{"code":132012},"errors":[{"code":400,"message":"(#132012) Parameter format does not match","details":"header: Format mismatch, expected DOCUMENT, received UNKNOWN"}]}'
            );
            return res;
        }
    }

    @isTest
    static void loadAlreadySentDocumentKeys_scopedToRecipientPhone() {
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();
        String docKey = String.valueOf(junction.Id) + '-url';

        insert new WhatsApp_Send_Log__c(
            Visit__c = visit.Id,
            Visit_Newsletter__c = junction.Id,
            Newsletter__c = [
                SELECT Newsletter__c FROM Visit_NewsLetter__c WHERE Id = :junction.Id
            ].Newsletter__c,
            Account__c = visit.Account__c,
            Status__c = 'Sent',
            Recipient_Phone__c = '+201099998888',
            Sent_By__c = UserInfo.getUserId()
        );

        Set<Id> junctionIds = new Set<Id>{ junction.Id };
        Set<String> samePhone = WhatsAppSendController.loadAlreadySentDocumentKeysForTest(
            visit.Id,
            junctionIds,
            '+201099998888'
        );
        Set<String> otherPhone = WhatsAppSendController.loadAlreadySentDocumentKeysForTest(
            visit.Id,
            junctionIds,
            '+201088887777'
        );

        System.assert(samePhone.contains(docKey));
        System.assert(!otherPhone.contains(docKey));
    }

    @isTest
    static void send_blocksResendToSameRecipientPhone() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Boolean threw = false;
        Test.startTest();
        WhatsAppSendController.SendBatchResult first =
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, null),
                '01099998888'
            );
        System.assertEquals(1, first.sentCount);
        try {
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, null),
                '+201099998888'
            );
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assertEquals(true, threw, 'Expected duplicate send to same phone to be blocked');
    }

    @isTest
    static void send_cequensErrorShapeParsed() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new CequensHttpErrorMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            sel(junction.Id, null),
            '+201012345678'
        );
        Test.stopTest();

        System.assertEquals(0, result.sentCount);
        System.assertEquals(1, result.failedCount);
        System.assert(
            result.items[0].errorMessage.contains('132012'),
            result.items[0].errorMessage
        );
        System.assert(
            result.items[0].errorMessage.contains('DOCUMENT'),
            result.items[0].errorMessage
        );
    }

    @isTest
    static void send_contentDocument_preparesThenAsksRetry() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();

        Newsletter__c nl = new Newsletter__c(
            Name = 'WA Content Doc NL',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert nl;

        ContentVersion cv = new ContentVersion(
            Title = 'WA Attached',
            PathOnClient = 'WAAttached.pdf',
            VersionData = Blob.valueOf('pdf-bytes'),
            IsMajorVersion = true
        );
        insert cv;
        Id contentDocumentId = [
            SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id
        ].ContentDocumentId;
        insert new ContentDocumentLink(
            ContentDocumentId = contentDocumentId,
            LinkedEntityId = nl.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        Visit_NewsLetter__c junction = new Visit_NewsLetter__c(
            Visit__c = visit.Id,
            Newsletter__c = nl.Id,
            Name = nl.Name
        );
        insert junction;

        Test.startTest();
        WhatsAppSendController.SendBatchResult first =
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, String.valueOf(contentDocumentId)),
                '01012345678'
            );
        Test.stopTest();

        System.assertEquals(0, first.sentCount);
        System.assert(
            first.items[0].errorMessage.contains('Tap Send again'),
            first.items[0].errorMessage
        );
        System.assertEquals(
            1,
            [SELECT COUNT() FROM ContentDistribution WHERE ContentVersionId = :cv.Id]
        );
    }

    @isTest
    static void send_contentDocument_existingDistributionSends() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();

        Newsletter__c nl = new Newsletter__c(
            Name = 'WA Content Doc Ready',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert nl;

        ContentVersion cv = new ContentVersion(
            Title = 'WA Ready',
            PathOnClient = 'WAReady.pdf',
            VersionData = Blob.valueOf('pdf-bytes'),
            IsMajorVersion = true
        );
        insert cv;
        Id contentDocumentId = [
            SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id
        ].ContentDocumentId;
        insert new ContentDocumentLink(
            ContentDocumentId = contentDocumentId,
            LinkedEntityId = nl.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        insert new ContentDistribution(
            Name = 'WA Ready Dist',
            ContentVersionId = cv.Id,
            PreferencesAllowViewInBrowser = true,
            PreferencesAllowOriginalDownload = true,
            PreferencesNotifyOnVisit = false
        );

        Visit_NewsLetter__c junction = new Visit_NewsLetter__c(
            Visit__c = visit.Id,
            Newsletter__c = nl.Id,
            Name = nl.Name
        );
        insert junction;

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result =
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, String.valueOf(contentDocumentId)),
                '01012345678'
            );
        Test.stopTest();

        System.assertEquals(1, result.sentCount, JSON.serialize(result));
        System.assertEquals(String.valueOf(contentDocumentId), result.items[0].contentDocumentId);
        System.assert(
            WhatsAppMessagingService.lastRequestBody.contains('"type":"document"'),
            WhatsAppMessagingService.lastRequestBody
        );
        WhatsApp_Send_Log__c logRow = [
            SELECT Content_Document_Id__c, Status__c FROM WhatsApp_Send_Log__c LIMIT 1
        ];
        System.assertEquals('Sent', logRow.Status__c);
        System.assertEquals(String.valueOf(contentDocumentId), logRow.Content_Document_Id__c);
    }

    @isTest
    static void send_twoDocumentsSameJunction_onlySelected() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Newsletter__c nl = new Newsletter__c(
            Name = 'WA Multi Doc',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert nl;

        ContentVersion cv1 = new ContentVersion(
            Title = 'Doc One', PathOnClient = 'DocOne.pdf',
            VersionData = Blob.valueOf('a'), IsMajorVersion = true
        );
        ContentVersion cv2 = new ContentVersion(
            Title = 'Doc Two', PathOnClient = 'DocTwo.pdf',
            VersionData = Blob.valueOf('b'), IsMajorVersion = true
        );
        insert new List<ContentVersion>{ cv1, cv2 };
        Map<Id, Id> cdByCv = new Map<Id, Id>();
        for (ContentVersion row : [
            SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id IN :new List<Id>{ cv1.Id, cv2.Id }
        ]) {
            cdByCv.put(row.Id, row.ContentDocumentId);
        }
        insert new List<ContentDocumentLink>{
            new ContentDocumentLink(
                ContentDocumentId = cdByCv.get(cv1.Id), LinkedEntityId = nl.Id,
                ShareType = 'V', Visibility = 'AllUsers'
            ),
            new ContentDocumentLink(
                ContentDocumentId = cdByCv.get(cv2.Id), LinkedEntityId = nl.Id,
                ShareType = 'V', Visibility = 'AllUsers'
            )
        };
        insert new List<ContentDistribution>{
            new ContentDistribution(
                Name = 'D1', ContentVersionId = cv1.Id,
                PreferencesAllowViewInBrowser = true,
                PreferencesAllowOriginalDownload = true,
                PreferencesNotifyOnVisit = false
            ),
            new ContentDistribution(
                Name = 'D2', ContentVersionId = cv2.Id,
                PreferencesAllowViewInBrowser = true,
                PreferencesAllowOriginalDownload = true,
                PreferencesNotifyOnVisit = false
            )
        };
        Visit_NewsLetter__c junction = new Visit_NewsLetter__c(
            Visit__c = visit.Id, Newsletter__c = nl.Id, Name = nl.Name
        );
        insert junction;

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result =
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, String.valueOf(cdByCv.get(cv1.Id))),
                '01012345678'
            );
        Test.stopTest();

        System.assertEquals(1, result.sentCount);
        Set<String> sentCds = new Set<String>();
        for (WhatsAppSendController.SendStatusItem s :
            WhatsAppSendController.getSendContext(visit.Id).sendStatuses) {
            if (s.whatsAppSent == true) {
                sentCds.add(s.contentDocumentId);
            }
        }
        System.assertEquals(1, sentCds.size());
        System.assert(sentCds.contains(String.valueOf(cdByCv.get(cv1.Id))));
        System.assert(!sentCds.contains(String.valueOf(cdByCv.get(cv2.Id))));
    }

    @isTest
    static void send_noDocument_failsWithoutCallout() {
        activateConfiguredTestConfig();
        Visit__c visit = getVisit();
        Newsletter__c nl = new Newsletter__c(
            Name = 'WA Empty NL',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert nl;
        Visit_NewsLetter__c junction = new Visit_NewsLetter__c(
            Visit__c = visit.Id,
            Newsletter__c = nl.Id,
            Name = nl.Name
        );
        insert junction;

        Test.startTest();
        WhatsAppSendController.SendBatchResult result =
            WhatsAppSendController.sendNewslettersToDoctor(
                visit.Id,
                sel(junction.Id, null),
                '01012345678'
            );
        Test.stopTest();

        System.assertEquals(0, result.sentCount);
        System.assertEquals(1, result.failedCount);
        System.assert(
            result.items[0].errorMessage.contains('No public document URL'),
            result.items[0].errorMessage
        );
    }

    @isTest
    static void send_usesCompanyConfig() {
        // Proves the company config flows end-to-end into the Cequens request body.
        // Sets an override with a distinct template name ('borg_newsletter') and confirms
        // it appears in the serialised payload — the company parameter is wired correctly.
        WhatsApp_Config__mdt cfg = new WhatsApp_Config__mdt();
        cfg.DeveloperName = 'Al_Borg';
        cfg.Is_Active__c = true;
        cfg.Phone_Number_Id__c = '999999999';
        cfg.Access_Token__c = 'borg-test-token';
        cfg.Template_Name__c = 'borg_newsletter';
        cfg.Template_Language__c = 'en_US';
        cfg.Api_Version__c = 'v21.0';
        WhatsAppMessagingService.testConfigOverride = cfg;

        Visit__c visit = getVisit();
        Visit_NewsLetter__c junction = getJunction();

        Test.setMock(HttpCalloutMock.class, new WhatsAppHttpMock());
        Test.startTest();
        WhatsAppSendController.SendBatchResult result = WhatsAppSendController.sendNewslettersToDoctor(
            visit.Id,
            sel(junction.Id, null),
            '01012345678'
        );
        Test.stopTest();

        System.assertEquals(1, result.sentCount, JSON.serialize(result));
        System.assert(
            WhatsAppMessagingService.lastRequestBody.contains('"name":"borg_newsletter"'),
            'Expected borg_newsletter template in request: ' + WhatsAppMessagingService.lastRequestBody
        );
    }

    @isTest
    static void getSendContext_notConfiguredForUnknownCompany() {
        // When the company's CMDT row is inactive/absent, isConfigured must return false.
        // Use the unconfigured override so the test is independent of org CMDT data.
        activateUnconfiguredTestConfig();
        Visit__c visit = getVisit();

        Test.startTest();
        WhatsAppSendController.SendContext ctx = WhatsAppSendController.getSendContext(visit.Id);
        Test.stopTest();

        System.assertEquals(false, ctx.isConfigured);
        System.assertNotEquals(null, ctx.configurationMessage);
    }

    @isTest
    static void messagingService_buildCequensPayload_smoke() {
        // With document URL — header component should be present.
        Map<String, Object> payload = WhatsAppMessagingService.buildCequensPayload(
            '+201012345678',
            'mk_newsletter_share',
            'en_US',
            'https://example.com/doc.pdf',
            'Newsletter Q3.pdf'
        );
        System.assertEquals(null, payload.get('messaging_product'), 'Cequens has no messaging_product');
        System.assertEquals('201012345678', payload.get('to'));
        System.assertEquals('template', payload.get('type'));
        System.assertEquals(false, payload.get('isTemplateWithFlow'));

        Map<String, Object> template = (Map<String, Object>) payload.get('template');
        System.assertEquals('mk_newsletter_share', template.get('name'));

        List<Object> components = (List<Object>) template.get('components');
        System.assertEquals(1, components.size(), 'Expected 1 header component');
        Map<String, Object> header = (Map<String, Object>) components[0];
        System.assertEquals('header', header.get('type'));

        Map<String, Object> language = (Map<String, Object>) template.get('language');
        System.assertEquals('en_US', language.get('code'));
        System.assertEquals('deterministic', language.get('policy'));

        // Without document URL — components should be empty.
        Map<String, Object> payloadNoDoc = WhatsAppMessagingService.buildCequensPayload(
            '+201012345678', 'mk_newsletter_share', 'en_US', null, null
        );
        Map<String, Object> tmplNoDoc = (Map<String, Object>) payloadNoDoc.get('template');
        System.assertEquals(0, ((List<Object>) tmplNoDoc.get('components')).size());
    }

    @isTest
    static void resolveCompanyForConfig_idhUsesAlMokhtabar() {
        System.assertEquals(
            'Al Mokhtabar',
            WhatsAppMessagingService.resolveCompanyForConfig('IDH')
        );
        System.assertEquals(
            'Al Mokhtabar',
            WhatsAppMessagingService.resolveCompanyForConfig('idh')
        );
        System.assertEquals(
            'Al Borg',
            WhatsAppMessagingService.resolveCompanyForConfig('Al Borg')
        );
        System.assertEquals(null, WhatsAppMessagingService.resolveCompanyForConfig(null));
    }
}