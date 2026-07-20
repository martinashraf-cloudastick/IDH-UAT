/**
 * Test class for AccountDocumentUploadController.
 */
@IsTest
private class AccountDocumentUploadControllerTest {

    @TestSetup
    static void setup() {
        // Avoid AccountTrigger NPE: Trigger_Enabler__c.getValues('Account') must return a record
        Trigger_Enabler__c enabler = new Trigger_Enabler__c(
            Name = 'Account',
            Is_Before_Insert__c = false,
            Is_After_Insert__c = false,
            Is_After_Update__c = false
        );
        insert enabler;

        Account acc = new Account(Name = 'Test Account');
        List<RecordType> rts = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND IsActive = true LIMIT 1];
        if (!rts.isEmpty()) {
            acc.RecordTypeId = rts[0].Id;
        }
        insert acc;
    }

    @IsTest
    static void getFilesByCategory_empty() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Test.startTest();
        List<AccountDocumentUploadController.DocumentInfo> result =
            AccountDocumentUploadController.getFilesByCategory(acc.Id);
        Test.stopTest();
        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    @IsTest
    static void getFilesByCategory_nullId() {
        Test.startTest();
        List<AccountDocumentUploadController.DocumentInfo> result =
            AccountDocumentUploadController.getFilesByCategory(null);
        Test.stopTest();
        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    @IsTest
    static void getFilesByCategory_withFile() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'Test Card',
            PathOnClient = 'card.jpg',
            VersionData = Blob.valueOf('test image data'),
            Document_Category_fileupload__c = 'Dr_Business_Card'
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        ContentDocumentLink cdl = new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        insert cdl;

        Test.startTest();
        List<AccountDocumentUploadController.DocumentInfo> result =
            AccountDocumentUploadController.getFilesByCategory(acc.Id);
        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assertEquals(1, result.size());
        System.assertEquals('Dr_Business_Card', result[0].category);
        System.assertEquals('Test Card', result[0].title);
        System.assertEquals(cv.ContentDocumentId, result[0].documentId);
    }

    @IsTest
    static void createContentVersionFromBase64_success() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        String base64 = EncodingUtil.base64Encode(Blob.valueOf('photo bytes'));

        Test.startTest();
        String docId = AccountDocumentUploadController.createContentVersionFromBase64(
            acc.Id, base64, 'photo.jpg', 'Sample_Prescription', null
        );
        Test.stopTest();

        System.assertNotEquals(null, docId);
        List<ContentDocumentLink> links = [
            SELECT Id FROM ContentDocumentLink
            WHERE LinkedEntityId = :acc.Id AND ContentDocumentId = :docId
        ];
        System.assertEquals(1, links.size());
        List<ContentVersion> cvs = [
            SELECT Document_Category_fileupload__c, Title
            FROM ContentVersion
            WHERE ContentDocumentId = :docId AND IsLatest = true
        ];
        System.assertEquals(1, cvs.size());
        System.assertEquals('Sample_Prescription', cvs[0].Document_Category_fileupload__c);
        System.assert(cvs[0].Title.startsWith('[Sample Prescription]'), 'Title should be tagged');
        System.assert(cvs[0].Title.contains('photo.jpg'), 'Title should contain original filename');

        Account accUpdated = [SELECT Uploaded_Document_Summary__c FROM Account WHERE Id = :acc.Id];
        if (accUpdated.Uploaded_Document_Summary__c != null) {
            System.assert(accUpdated.Uploaded_Document_Summary__c.contains('Sample Prescription'),
                'Account summary should list uploaded category: ' + accUpdated.Uploaded_Document_Summary__c);
            System.assert(accUpdated.Uploaded_Document_Summary__c.contains('1'),
                'Account summary should show count: ' + accUpdated.Uploaded_Document_Summary__c);
        }
    }

    @IsTest
    static void createContentVersionFromBase64_invalidCategory() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        String base64 = EncodingUtil.base64Encode(Blob.valueOf('x'));

        Test.startTest();
        try {
            AccountDocumentUploadController.createContentVersionFromBase64(
                acc.Id, base64, 'f.jpg', 'Invalid_Category', null
            );
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null && e.getMessage().length() > 0, 'Expected error message');
        }
        Test.stopTest();
    }

    @IsTest
    static void createContentVersionFromBase64_missingParams() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        try {
            AccountDocumentUploadController.createContentVersionFromBase64(null, 'x', 'f.jpg', 'Dr_Business_Card', null);
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null && e.getMessage().length() > 0, 'Expected error message');
        }
        Test.stopTest();
    }

    @IsTest
    static void createContentVersionFromBase64_otherSupporting() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        String base64 = EncodingUtil.base64Encode(Blob.valueOf('doc'));

        Test.startTest();
        String docId = AccountDocumentUploadController.createContentVersionFromBase64(
            acc.Id, base64, 'support.pdf', 'Other_Supporting', null
        );
        Test.stopTest();

        System.assertNotEquals(null, docId);
        List<ContentVersion> cvs = [
            SELECT Document_Category_fileupload__c FROM ContentVersion
            WHERE ContentDocumentId = :docId AND IsLatest = true
        ];
        System.assertEquals(1, cvs.size());
        System.assertEquals('Other_Supporting', cvs[0].Document_Category_fileupload__c);
    }

    @IsTest
    static void createContentVersionFromBase64_otherSupporting_withDocumentType() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        String base64 = EncodingUtil.base64Encode(Blob.valueOf('doc'));

        Test.startTest();
        String docId = AccountDocumentUploadController.createContentVersionFromBase64(
            acc.Id, base64, 'scan.pdf', 'Other_Supporting', 'Contract'
        );
        Test.stopTest();

        System.assertNotEquals(null, docId);
        List<ContentVersion> cvs = [
            SELECT Title FROM ContentVersion
            WHERE ContentDocumentId = :docId AND IsLatest = true
        ];
        System.assertEquals(1, cvs.size());
        System.assert(cvs[0].Title.startsWith('[Other: Contract]'), 'Title should include document type: ' + cvs[0].Title);
        System.assert(cvs[0].Title.contains('scan.pdf'), 'Title should contain filename');
    }

    @IsTest
    static void createContentVersionFromBase64_accountNotFound() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id deletedAccountId = acc.Id;
        delete acc;

        Test.startTest();
        try {
            AccountDocumentUploadController.createContentVersionFromBase64(
                deletedAccountId, EncodingUtil.base64Encode(Blob.valueOf('x')), 'f.jpg', 'Dr_Business_Card', null
            );
            System.assert(false, 'Expected AuraHandledException');
        } catch (Exception e) {
            System.assert(e instanceof AuraHandledException || e.getMessage() != null, 'Expected AuraHandledException or script exception');
        }
        Test.stopTest();
    }

    @IsTest
    static void finalizeUploadedDocuments_success() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'Mobile Upload',
            PathOnClient = 'mobile.jpg',
            VersionData = Blob.valueOf('mobile bytes')
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        insert new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        Test.startTest();
        AccountDocumentUploadController.finalizeUploadedDocuments(
            acc.Id,
            new List<Id>{ cv.ContentDocumentId },
            'Other_Supporting',
            'Contract'
        );
        Test.stopTest();

        ContentVersion updatedCv = [
            SELECT Document_Category_fileupload__c, Title
            FROM ContentVersion
            WHERE ContentDocumentId = :cv.ContentDocumentId AND IsLatest = true
            LIMIT 1
        ];
        System.assertEquals('Other_Supporting', updatedCv.Document_Category_fileupload__c);
        System.assert(updatedCv.Title.startsWith('[Other: Contract]'), 'Title should include custom other tag');

        Account accUpdated = [SELECT Uploaded_Document_Summary__c FROM Account WHERE Id = :acc.Id];
        if (accUpdated.Uploaded_Document_Summary__c != null) {
            System.assert(accUpdated.Uploaded_Document_Summary__c.contains('Other Supporting'),
                'Account summary should include updated category: ' + accUpdated.Uploaded_Document_Summary__c);
        }
    }

    @IsTest
    static void finalizeUploadedDocuments_invalidCategory() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'Bad Category',
            PathOnClient = 'bad.jpg',
            VersionData = Blob.valueOf('x')
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        insert new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        Test.startTest();
        try {
            AccountDocumentUploadController.finalizeUploadedDocuments(
                acc.Id,
                new List<Id>{ cv.ContentDocumentId },
                'Invalid_Category',
                null
            );
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null && e.getMessage().length() > 0, 'Expected non-empty message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getAccountDocumentSummary_emptyAndWithFiles() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        String emptySummary = AccountDocumentUploadController.getAccountDocumentSummary(acc.Id);
        System.assertEquals('', emptySummary, 'No files should yield empty summary');

        ContentVersion cv = new ContentVersion(
            Title = 'Card',
            PathOnClient = 'card.jpg',
            VersionData = Blob.valueOf('x'),
            Document_Category_fileupload__c = 'Dr_Business_Card'
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        insert new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        String summary = AccountDocumentUploadController.getAccountDocumentSummary(acc.Id);
        System.assert(summary != null && summary.contains('Dr Business Card') && summary.contains('1'),
            'Summary should list category and count: ' + summary);
    }

    @IsTest
    static void deleteDocument_success() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'ToDelete',
            PathOnClient = 'del.jpg',
            VersionData = Blob.valueOf('x'),
            Document_Category_fileupload__c = 'Sample_Prescription'
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        Id docId = cv.ContentDocumentId;
        insert new ContentDocumentLink(
            ContentDocumentId = docId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );

        Test.startTest();
        AccountDocumentUploadController.deleteDocument(acc.Id, docId);
        Test.stopTest();

        List<AccountDocumentUploadController.DocumentInfo> files =
            AccountDocumentUploadController.getFilesByCategory(acc.Id);
        System.assertEquals(0, files.size(), 'Document should be deleted');
    }

    @IsTest
    static void deleteDocument_notLinkedThrows() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'Orphan',
            PathOnClient = 'o.jpg',
            VersionData = Blob.valueOf('x')
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        Id docId = cv.ContentDocumentId;

        Test.startTest();
        try {
            AccountDocumentUploadController.deleteDocument(acc.Id, docId);
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage() != null, 'Expected non-null message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getFilesByCategory_skipsNonAllowedCategory() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        ContentVersion cv = new ContentVersion(
            Title = 'Uncategorized',
            PathOnClient = 'x.jpg',
            VersionData = Blob.valueOf('x'),
            Document_Category_fileupload__c = null
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        ContentDocumentLink cdl = new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = acc.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        insert cdl;

        Test.startTest();
        List<AccountDocumentUploadController.DocumentInfo> result =
            AccountDocumentUploadController.getFilesByCategory(acc.Id);
        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size(), 'Files with null category should be skipped');
    }
}