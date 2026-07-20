public with sharing class DocumentRelatedListController {
    @AuraEnabled(cacheable=true)
    public static List<DocumentRelatedList> getRelatedDocuments(String relatedField, String relatedRecordId) {
        String query = 'SELECT Id, DocumentType__c , DocumentSubType__c , Status__c , DocumentExpirationDate__c, Document_Filename__c, Uploaded_Date__c , CreatedDate  FROM Document__c';
        // query += ' WHERE ' + relatedField + '=\'' + recordId + '\'';
        if (String.isNotBlank(relatedField)) {
            query += ' WHERE ' + relatedField + '=:relatedRecordId';
        }
		System.Debug('relatedField  ::'+relatedField+ ' -- relatedRecordId ::'+ relatedRecordId);
        List<Document__c > documentsList = Database.query(query);
		System.Debug('documentsList  ::'+documentsList);
        Set<Id> docmentChecklistIdSet = new Set<Id>();
        for (Document__c  docChecklist : documentsList) {
            docmentChecklistIdSet.add(docChecklist.Id);
        }

        Map<Id, ContentDocumentLink> documentLinkMap = new Map<Id, ContentDocumentLink>();
        System.debug('docmentChecklistIdSet :: '+ docmentChecklistIdSet);
        for (ContentDocumentLink docLink : [SELECT LinkedEntityId, ContentDocumentId, ContentDocument.LatestPublishedVersionId FROM ContentDocumentLink WHERE LinkedEntityId IN :docmentChecklistIdSet]) {
            documentLinkMap.put(docLink.LinkedEntityId, docLink);
        }

        List<DocumentRelatedList> returnList = new List<DocumentRelatedList>();
        for (Document__c  docChecklist : documentsList) {
            DocumentRelatedList checklist = new DocumentRelatedList();
            checklist.Id = docChecklist.Id;
            checklist.DocumentFilename = docChecklist.Document_Filename__c;
            checklist.Type = docChecklist.DocumentType__c;
            checklist.SubType = docChecklist.DocumentSubType__c;
            checklist.UploadedDate = docChecklist.Uploaded_Date__c;
            checklist.CreatedDate = docChecklist.CreatedDate;
            checklist.ExpiryDate = docChecklist.DocumentExpirationDate__c;
            checklist.Status = docChecklist.Status__c;
            
            if (documentLinkMap.containsKey(docChecklist.Id)) {
                checklist.DocumentId = documentLinkMap.get(docChecklist.Id).ContentDocumentId;
                checklist.VersionId = documentLinkMap.get(docChecklist.Id).ContentDocument.LatestPublishedVersionId;
            }
            
            returnList.add(checklist);
        }

        return returnList;
    }

    @AuraEnabled
    public static void removeOldContentDocument(String relatedRecordId, String excludedDocumentId) {
        List<ContentDocument> contentDocumentList = new List<ContentDocument>();

        for (ContentDocumentLink docLink : [SELECT ContentDocument.Id FROM ContentDocumentLink WHERE LinkedEntityId = :relatedRecordId AND ContentDocumentId != :excludedDocumentId]) {
            contentDocumentList.add(docLink.ContentDocument);
        }

        delete contentDocumentList;
    }

    @AuraEnabled(cacheable=true)
    public static DocumentRelatedList getDocumentVersionId(String documentChecklistId) {

        DocumentRelatedList docChecklist = new DocumentRelatedList();
        for (ContentDocumentLink docLink : [SELECT ContentDocumentId, ContentDocument.LatestPublishedVersionId FROM ContentDocumentLink WHERE LinkedEntityId = :documentChecklistId]) {
            docChecklist.DocumentId = docLink.ContentDocumentId;
            docChecklist.VersionId = docLink.ContentDocument.LatestPublishedVersionId;
        }

        return docChecklist;
    }

    public class DocumentRelatedList{
        @AuraEnabled 
        public Id Id;
        @AuraEnabled 
        public String Type;
        @AuraEnabled 
        public String SubType;
        @AuraEnabled 
        public String Status;
        @AuraEnabled 
        public Date ExpiryDate;
        @AuraEnabled 
        public Id DocumentId;
        @AuraEnabled 
        public Id VersionId;
        @AuraEnabled 
        public String DocumentFilename;
        @AuraEnabled 
        public Date UploadedDate;
        @AuraEnabled 
        public Datetime CreatedDate;
    }
}