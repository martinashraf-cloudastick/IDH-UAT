@isTest
private class DocumentRelatedListControllerTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }

@IsTest
    static void testGetRelatedDocuments() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Document__c doc1 = new Document__c(
            Account__c = acc.Id,
            DocumentType__c = 'Type1',
     
            DocumentExpirationDate__c = Date.today().addDays(30),
            Document_Filename__c = 'Document1.pdf',
            Uploaded_Date__c = Date.today()
        );
        insert doc1;

        Document__c doc2 = new Document__c(
            Account__c = acc.Id,
            DocumentType__c = 'Type2',
    
            DocumentExpirationDate__c = Date.today().addDays(60),
            Document_Filename__c = 'Document2.pdf',
            Uploaded_Date__c = Date.today()
        );
        insert doc2;

        // Create ContentDocument and ContentVersion for doc1
        ContentVersion contentVersion1 = new ContentVersion(
            Title = 'Document1.pdf',
            PathOnClient = 'Document1.pdf',
            VersionData = Blob.valueOf('Document1 content')
        );
        insert contentVersion1;

        ContentDocumentLink contentLink1 = new ContentDocumentLink(
            LinkedEntityId = doc1.Id,
            ContentDocumentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :contentVersion1.Id].ContentDocumentId,
            ShareType = 'V'
        );
        insert contentLink1;

        // Create ContentDocument and ContentVersion for doc2
        ContentVersion contentVersion2 = new ContentVersion(
            Title = 'Document2.pdf',
            PathOnClient = 'Document2.pdf',
            VersionData = Blob.valueOf('Document2 content')
        );
        insert contentVersion2;

        ContentDocumentLink contentLink2 = new ContentDocumentLink(
            LinkedEntityId = doc2.Id,
            ContentDocumentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :contentVersion2.Id].ContentDocumentId,
            ShareType = 'V'
        );
        insert contentLink2;

        Test.startTest();
        List<DocumentRelatedListController.DocumentRelatedList> relatedDocuments = DocumentRelatedListController.getRelatedDocuments('Account__c', acc.Id);
        DocumentRelatedListController.getDocumentVersionId(acc.id);
        DocumentRelatedListController.removeOldContentDocument(acc.id, contentLink1.ContentDocumentId);
        

        Test.stopTest();

        System.assertEquals(2, relatedDocuments.size(), 'Expected 2 related documents');
        System.assertEquals('Document1.pdf', relatedDocuments[0].DocumentFilename, 'DocumentFilename mismatch');
        System.assertEquals('Document2.pdf', relatedDocuments[1].DocumentFilename, 'DocumentFilename mismatch');
    }

}