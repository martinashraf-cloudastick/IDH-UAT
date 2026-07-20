@isTest
private class NewsletterViewTimeControllerTest {

    @TestSetup
    static void makeData() {
        TestDataFactory.createCustomSettings(true);

        Account acc = new Account(Name = 'Newsletter View Time Account');
        insert acc;

        User myUser = new User(
            Username = 'nlviewtime' + System.currentTimeMillis() + '@example.com',
            LastName = 'ViewTime',
            Email = 'nlviewtime@example.com',
            Alias = 'nlvt',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myUser;

        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;

        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = myUser.Id
        );
        insert visit;

        Newsletter__c newsletterA = new Newsletter__c(
            Name = 'Newsletter View A',
            Files__c = 'https://example.com/doc-a.pdf',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        Newsletter__c newsletterB = new Newsletter__c(
            Name = 'Newsletter View B',
            Files__c = 'https://example.com/doc-b.pdf',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        Newsletter__c newsletterC = new Newsletter__c(
            Name = 'Newsletter View Files',
            Published__c = true,
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1)
        );
        insert new List<Newsletter__c>{ newsletterA, newsletterB, newsletterC };

        ContentVersion cv = new ContentVersion(
            Title = 'Attached Newsletter PDF',
            PathOnClient = 'AttachedNewsletter.pdf',
            VersionData = Blob.valueOf('PDF content for view time test'),
            IsMajorVersion = true
        );
        insert cv;
        Id contentDocumentId = [
            SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id
        ].ContentDocumentId;
        insert new ContentDocumentLink(
            ContentDocumentId = contentDocumentId,
            LinkedEntityId = newsletterC.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        insert new List<Visit_Newsletter__c>{
            new Visit_Newsletter__c(
                Visit__c = visit.Id,
                Newsletter__c = newsletterA.Id,
                Name = newsletterA.Name
            ),
            new Visit_Newsletter__c(
                Visit__c = visit.Id,
                Newsletter__c = newsletterB.Id,
                Name = newsletterB.Name
            ),
            new Visit_Newsletter__c(
                Visit__c = visit.Id,
                Newsletter__c = newsletterC.Id,
                Name = newsletterC.Name
            )
        };
    }

    private static Visit__c getVisit() {
        return [SELECT Id, Newsletter_View_Time_Mins__c FROM Visit__c LIMIT 1];
    }

    private static List<Visit_Newsletter__c> getVisitNewsletters(Id visitId) {
        return [
            SELECT Id, Visit__c, Document_View_Time_Mins__c, Newsletter__r.Name
            FROM Visit_Newsletter__c
            WHERE Visit__c = :visitId
            ORDER BY Newsletter__r.Name ASC
        ];
    }

    @isTest
    static void testGetNewslettersForVisit() {
        Visit__c visit = getVisit();

        Test.startTest();
        List<NewsletterViewTimeController.NewsletterViewItem> items =
            NewsletterViewTimeController.getNewslettersForVisit(visit.Id);
        Test.stopTest();

        System.assertEquals(3, items.size(), 'Expected three newsletter document items');
        Boolean foundAttachedPdf = false;
        for (NewsletterViewTimeController.NewsletterViewItem item : items) {
            System.assertEquals(true, item.hasDocument, 'Expected a document URL or file');
            System.assertEquals(0, item.documentViewTimeMinutes);
            if (item.documentKey != null && item.documentKey.endsWith('-url')) {
                System.assertNotEquals(null, item.publicViewUrl);
            }
            if (item.documentTitle != null && item.documentTitle.contains('Attached Newsletter')) {
                foundAttachedPdf = true;
                System.assertNotEquals(null, item.contentDocumentId);
            }
        }
        System.assertEquals(true, foundAttachedPdf, 'Expected Salesforce File attachment to appear');
    }

    @isTest
    static void testGetPublicDocumentUrlFromFilesField() {
        Test.startTest();
        String url = NewsletterViewTimeController.getPublicDocumentUrl(
            null,
            'https://example.com/public-newsletter.pdf'
        );
        Test.stopTest();

        System.assertEquals('https://example.com/public-newsletter.pdf', url);
    }

    @isTest
    static void testGetPublicDocumentUrlFromContentVersion() {
        Visit__c visit = getVisit();
        List<NewsletterViewTimeController.NewsletterViewItem> items =
            NewsletterViewTimeController.getNewslettersForVisit(visit.Id);

        Id contentVersionId;
        for (NewsletterViewTimeController.NewsletterViewItem item : items) {
            if (item.contentVersionId != null) {
                contentVersionId = item.contentVersionId;
                break;
            }
        }
        System.assertNotEquals(null, contentVersionId, 'Expected a content version in test data');

        Test.startTest();
        String url = NewsletterViewTimeController.getPublicDocumentUrl(contentVersionId, null);
        Test.stopTest();

        System.assertNotEquals(null, url, 'Expected a public content distribution URL');
        System.assert(url.startsWith('http'), 'Expected an absolute public URL');
    }

    @isTest
    static void testGetDocumentPreview() {
        Visit__c visit = getVisit();
        List<NewsletterViewTimeController.NewsletterViewItem> items =
            NewsletterViewTimeController.getNewslettersForVisit(visit.Id);

        Id contentVersionId;
        for (NewsletterViewTimeController.NewsletterViewItem item : items) {
            if (item.contentVersionId != null) {
                contentVersionId = item.contentVersionId;
                break;
            }
        }
        System.assertNotEquals(null, contentVersionId, 'Expected a content version in test data');

        Test.startTest();
        NewsletterViewTimeController.DocumentPreview preview =
            NewsletterViewTimeController.getDocumentPreview(contentVersionId);
        Test.stopTest();

        System.assertNotEquals(null, preview.base64Data);
        System.assertNotEquals(null, preview.mimeType);
        System.assertNotEquals(null, preview.fileName);
    }

    @isTest
    static void testGetNewslettersRequiresVisitId() {
        Boolean threw = false;
        try {
            NewsletterViewTimeController.getNewslettersForVisit(null);
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Null visitId should throw');
    }

    @isTest
    static void testRecordSingleSession() {
        Visit__c visit = getVisit();
        Visit_Newsletter__c junction = getVisitNewsletters(visit.Id)[0];

        Test.startTest();
        NewsletterViewTimeController.ViewTimeResult result =
            NewsletterViewTimeController.recordDocumentViewSession(
                visit.Id,
                junction.Id,
                1.5
            );
        Test.stopTest();

        System.assertEquals(1.5, result.documentTotalMinutes);
        System.assertEquals(1.5, result.visitTotalMinutes);

        Visit_Newsletter__c updatedJunction = [
            SELECT Document_View_Time_Mins__c FROM Visit_Newsletter__c WHERE Id = :junction.Id
        ];
        Visit__c updatedVisit = [
            SELECT Newsletter_View_Time_Mins__c FROM Visit__c WHERE Id = :visit.Id
        ];
        System.assertEquals(1.5, updatedJunction.Document_View_Time_Mins__c);
        System.assertEquals(1.5, updatedVisit.Newsletter_View_Time_Mins__c);
    }

    @isTest
    static void testMultipleSessionsSameNewsletter() {
        Visit__c visit = getVisit();
        Visit_Newsletter__c junction = getVisitNewsletters(visit.Id)[0];

        Test.startTest();
        NewsletterViewTimeController.recordDocumentViewSession(visit.Id, junction.Id, 1.0);
        NewsletterViewTimeController.ViewTimeResult result =
            NewsletterViewTimeController.recordDocumentViewSession(visit.Id, junction.Id, 0.5);
        Test.stopTest();

        System.assertEquals(1.5, result.documentTotalMinutes);
        System.assertEquals(1.5, result.visitTotalMinutes);
    }

    @isTest
    static void testMultipleNewslettersSumToVisit() {
        Visit__c visit = getVisit();
        List<Visit_Newsletter__c> junctions = getVisitNewsletters(visit.Id);

        Test.startTest();
        NewsletterViewTimeController.recordDocumentViewSession(
            visit.Id,
            junctions[0].Id,
            1.25
        );
        NewsletterViewTimeController.ViewTimeResult result =
            NewsletterViewTimeController.recordDocumentViewSession(
                visit.Id,
                junctions[1].Id,
                2.0
            );
        Test.stopTest();

        System.assertEquals(2.0, result.documentTotalMinutes);
        System.assertEquals(3.25, result.visitTotalMinutes);

        Visit_Newsletter__c first = [
            SELECT Document_View_Time_Mins__c FROM Visit_Newsletter__c WHERE Id = :junctions[0].Id
        ];
        System.assertEquals(1.25, first.Document_View_Time_Mins__c);
    }

    @isTest
    static void testCrossVisitIdRejected() {
        Visit__c visit = getVisit();
        Visit_Newsletter__c junction = getVisitNewsletters(visit.Id)[0];

        Account otherAcc = new Account(Name = 'Other Visit Account');
        insert otherAcc;
        User u = [SELECT Id FROM User WHERE Alias = 'nlvt' LIMIT 1];
        Visit__c otherVisit = new Visit__c(
            Account__c = otherAcc.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = u.Id
        );
        insert otherVisit;

        Boolean threw = false;
        try {
            NewsletterViewTimeController.recordDocumentViewSession(
                otherVisit.Id,
                junction.Id,
                1.0
            );
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Cross-visit junction should be rejected');
    }

    @isTest
    static void testInvalidDurationRejected() {
        Visit__c visit = getVisit();
        Visit_Newsletter__c junction = getVisitNewsletters(visit.Id)[0];

        Boolean zeroThrew = false;
        try {
            NewsletterViewTimeController.recordDocumentViewSession(visit.Id, junction.Id, 0);
        } catch (AuraHandledException e) {
            zeroThrew = true;
        }
        System.assertEquals(true, zeroThrew);

        Boolean maxThrew = false;
        try {
            NewsletterViewTimeController.recordDocumentViewSession(visit.Id, junction.Id, 241);
        } catch (AuraHandledException e) {
            maxThrew = true;
        }
        System.assertEquals(true, maxThrew);
    }
}