/**
 * Controller for Account document upload LWC.
 * Provides files linked to an Account grouped by Document_Category_fileupload__c,
 * and optional base64 upload for Take Photo flow.
 */
public with sharing class AccountDocumentUploadController {

    public static final Set<String> ALLOWED_CATEGORIES = new Set<String>{
        'Dr_Business_Card',
        'Sample_Prescription',
        'Other_Supporting'
    };

    private static final Map<String, String> CATEGORY_TAGS = new Map<String, String>{
        'Dr_Business_Card' => 'Dr Business Card',
        'Sample_Prescription' => 'Sample Prescription',
        'Other_Supporting' => 'Other Supporting'
    };

    private static final Integer OTHER_DOC_TYPE_MAX_LENGTH = 80;

    /** Do not filter ContentDocumentLink by Visibility — lightning-file-upload may use InternalUsers; over-filtering hides files and breaks mobile. */
    private static void assertContentVersionListFieldsReadable() {
        if (!Schema.sObjectType.ContentVersion.fields.Title.isAccessible()
            || !Schema.sObjectType.ContentVersion.fields.Document_Category_fileupload__c.isAccessible()
            || !Schema.sObjectType.ContentVersion.fields.CreatedDate.isAccessible()
            || !Schema.sObjectType.ContentVersion.fields.ContentDocumentId.isAccessible()) {
            throw new AuraHandledException(
                'You do not have access to read file category or title. Ask your administrator to enable field-level security on Content Version for the required fields.'
            );
        }
    }

    private static void assertContentVersionFinalizeFieldsUpdateable() {
        if (!Schema.sObjectType.ContentVersion.fields.Document_Category_fileupload__c.isUpdateable()
            || !Schema.sObjectType.ContentVersion.fields.Title.isUpdateable()) {
            throw new AuraHandledException(
                'You do not have permission to update file category or title after upload. Ask your administrator to grant edit access on Content Version for Document Category and Title.'
            );
        }
        if (!Schema.sObjectType.ContentVersion.fields.PathOnClient.isAccessible()) {
            throw new AuraHandledException(
                'You do not have access to read file names needed to label uploads. Ask your administrator to adjust field-level security on Content Version (Path On Client).'
            );
        }
    }

    /**
     * Builds a tagged Title for ContentVersion: [Category] yyyy-MM-dd_sanitizedFileName
     * For Other_Supporting, category tag can be overridden with documentTypeLabel (e.g. "Contract" -> [Other: Contract]).
     * Sanitizes fileName and optional documentTypeLabel with regex to keep only safe filename characters.
     */
    private static String buildTaggedTitle(String fileName, String category, String documentTypeLabel) {
        String tag;
        if ('Other_Supporting' == category && String.isNotBlank(documentTypeLabel)) {
            String custom = documentTypeLabel.trim();
            if (custom.length() > OTHER_DOC_TYPE_MAX_LENGTH) {
                custom = custom.substring(0, OTHER_DOC_TYPE_MAX_LENGTH);
            }
            custom = custom.replaceAll('[^a-zA-Z0-9._\\-\\s]', ' ');
            custom = custom.replaceAll('\\s+', ' ').trim();
            tag = String.isNotBlank(custom) ? 'Other: ' + custom : CATEGORY_TAGS.get(category);
        } else {
            tag = CATEGORY_TAGS.get(category);
        }
        if (tag == null) tag = category;

        // Strip path: keep only basename (after last \ or /)
        String base = fileName;
        if (String.isNotBlank(fileName)) {
            List<String> parts = fileName.split('[\\\\/]');
            if (!parts.isEmpty()) {
                base = parts[parts.size() - 1];
            }
        }
        if (String.isBlank(base)) base = 'file';

        // Sanitize: only allow letters, digits, dot, underscore, hyphen (regex replace rest with _)
        base = base.replaceAll('[^a-zA-Z0-9._\\-]', '_');
        base = base.replaceAll('_{2,}', '_').trim();
        if (String.isBlank(base)) base = 'file';

        String dateStr = DateTime.now().format('yyyy-MM-dd');
        return '[' + tag + '] ' + dateStr + '_' + base;
    }

    /**
     * Wrapper for a single file to return to LWC.
     */
    public class DocumentInfo {
        @AuraEnabled public String documentId;
        @AuraEnabled public String contentVersionId;
        @AuraEnabled public String title;
        @AuraEnabled public String category;
        @AuraEnabled public String createdDateFormatted;
        @AuraEnabled public Datetime createdDate;
    }

    /**
     * Returns all files linked to the given Account, with category and metadata.
     * LWC can group by category to show "Already uploaded: N files" and list them.
     */
    @AuraEnabled(cacheable=false)
    public static List<DocumentInfo> getFilesByCategory(Id accountId) {
        if (accountId == null) {
            return new List<DocumentInfo>();
        }
        // Verify Account is readable (and exists)
        if (!Schema.sObjectType.Account.isAccessible()) {
            throw new AuraHandledException('Access denied to Account.');
        }
        List<Account> accounts = [SELECT Id FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
        if (accounts.isEmpty()) {
            return new List<DocumentInfo>();
        }

        if (!Schema.sObjectType.ContentDocumentLink.isAccessible()
            || !Schema.sObjectType.ContentDocument.isAccessible()
            || !Schema.sObjectType.ContentVersion.isAccessible()) {
            throw new AuraHandledException('Access denied to Files.');
        }
        assertContentVersionListFieldsReadable();

        try {
            List<ContentDocumentLink> links = [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :accountId
                AND ContentDocument.IsDeleted = false
                WITH SECURITY_ENFORCED
            ];

            if (links.isEmpty()) {
                return new List<DocumentInfo>();
            }

            Set<Id> docIds = new Set<Id>();
            for (ContentDocumentLink link : links) {
                docIds.add(link.ContentDocumentId);
            }

            List<ContentVersion> versions = [
                SELECT Id, ContentDocumentId, Title, Document_Category_fileupload__c, CreatedDate
                FROM ContentVersion
                WHERE ContentDocumentId IN :docIds
                AND IsLatest = true
                WITH SECURITY_ENFORCED
            ];

            List<DocumentInfo> result = buildDocumentInfoList(versions);
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Unable to load files: ' + e.getMessage());
        }
    }

    private static List<DocumentInfo> buildDocumentInfoList(List<ContentVersion> versions) {
        List<DocumentInfo> result = new List<DocumentInfo>();
        for (ContentVersion cv : versions) {
            String cat = cv.Document_Category_fileupload__c;
            if (String.isBlank(cat) || !ALLOWED_CATEGORIES.contains(cat)) {
                continue;
            }
            DocumentInfo info = new DocumentInfo();
            info.documentId = cv.ContentDocumentId;
            info.contentVersionId = cv.Id;
            info.title = cv.Title;
            info.category = cat;
            info.createdDate = cv.CreatedDate;
            info.createdDateFormatted = cv.CreatedDate.format();
            result.add(info);
        }
        return result;
    }

    /**
     * Creates a ContentVersion from base64 data and links it to the Account.
     * documentTypeLabel: optional, for Other_Supporting only; user-defined type (e.g. "Contract"), max 80 chars; included in file title tag.
     */
    @AuraEnabled
    public static String createContentVersionFromBase64(Id accountId, String base64Data, String fileName, String category, String documentTypeLabel) {
        if (accountId == null || String.isBlank(base64Data) || String.isBlank(fileName) || String.isBlank(category)) {
            throw new AuraHandledException('Missing required parameters.');
        }
        if (!ALLOWED_CATEGORIES.contains(category)) {
            throw new AuraHandledException('Invalid category.');
        }

        if (!Schema.sObjectType.Account.isAccessible()) {
            throw new AuraHandledException('Access denied to Account.');
        }
        List<Account> accounts = [SELECT Id FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
        if (accounts.isEmpty()) {
            throw new AuraHandledException('Account not found.');
        }

        if (!Schema.sObjectType.ContentVersion.isCreateable() || !Schema.sObjectType.ContentDocumentLink.isCreateable()) {
            throw new AuraHandledException('Access denied to create files.');
        }

        String taggedTitle = buildTaggedTitle(fileName, category, documentTypeLabel);

        ContentVersion cv = new ContentVersion();
        cv.Title = taggedTitle;
        cv.VersionData = EncodingUtil.base64Decode(base64Data);
        cv.PathOnClient = fileName;
        cv.Document_Category_fileupload__c = category;

        insert cv;

        // Get ContentDocumentId from the created ContentVersion
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id WITH SECURITY_ENFORCED LIMIT 1];

        ContentDocumentLink cdl = new ContentDocumentLink();
        cdl.ContentDocumentId = cv.ContentDocumentId;
        cdl.LinkedEntityId = accountId;
        cdl.ShareType = 'V';
        cdl.Visibility = 'AllUsers';

        insert cdl;

        updateAccountDocumentSummary(accountId);

        return cv.ContentDocumentId;
    }

    /**
     * Finalizes metadata for files uploaded via lightning-file-upload.
     * Applies category + tagged title to latest versions and refreshes Account summary.
     */
    @AuraEnabled
    public static void finalizeUploadedDocuments(
        Id accountId,
        List<Id> contentDocumentIds,
        String category,
        String documentTypeLabel
    ) {
        try {
            if (accountId == null || contentDocumentIds == null || contentDocumentIds.isEmpty() || String.isBlank(category)) {
                throw new AuraHandledException('Missing required parameters.');
            }
            if (!ALLOWED_CATEGORIES.contains(category)) {
                throw new AuraHandledException('Invalid category.');
            }
            if (!Schema.sObjectType.Account.isAccessible()) {
                throw new AuraHandledException('Access denied to Account.');
            }
            List<Account> accounts = [SELECT Id FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
            if (accounts.isEmpty()) {
                throw new AuraHandledException('Account not found.');
            }
            if (!Schema.sObjectType.ContentVersion.isUpdateable() || !Schema.sObjectType.ContentDocumentLink.isAccessible()) {
                throw new AuraHandledException('Access denied to update files.');
            }
            assertContentVersionFinalizeFieldsUpdateable();

            Set<Id> requestedDocIds = new Set<Id>(contentDocumentIds);
            Set<Id> linkedDocIds = new Set<Id>();
            for (ContentDocumentLink link : [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :accountId
                AND ContentDocumentId IN :requestedDocIds
                WITH SECURITY_ENFORCED
            ]) {
                linkedDocIds.add(link.ContentDocumentId);
            }
            if (linkedDocIds.isEmpty()) {
                throw new AuraHandledException(
                    'Uploaded file is not linked to this Account yet. Please refresh the page and try again.'
                );
            }

            List<ContentVersion> versionsToUpdate = new List<ContentVersion>();
            for (ContentVersion cv : [
                SELECT Id, Title, PathOnClient
                FROM ContentVersion
                WHERE ContentDocumentId IN :linkedDocIds
                AND IsLatest = true
                WITH SECURITY_ENFORCED
            ]) {
                String sourceName = String.isNotBlank(cv.PathOnClient) ? cv.PathOnClient : cv.Title;
                cv.Document_Category_fileupload__c = category;
                cv.Title = buildTaggedTitle(sourceName, category, documentTypeLabel);
                versionsToUpdate.add(cv);
            }
            if (!versionsToUpdate.isEmpty()) {
                update versionsToUpdate;
            }

            updateAccountDocumentSummary(accountId);
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            String msg = e.getMessage() == null ? 'Unknown error' : e.getMessage();
            throw new AuraHandledException('Could not save document details: ' + msg);
        }
    }

    /**
     * Deletes a ContentDocument linked to the given Account (only if the link exists).
     * Updates Account Uploaded_Document_Summary__c after delete.
     */
    @AuraEnabled
    public static void deleteDocument(Id accountId, Id contentDocumentId) {
        if (accountId == null || contentDocumentId == null) {
            throw new AuraHandledException('Missing account or document id.');
        }
        if (!Schema.sObjectType.ContentDocumentLink.isAccessible()) {
            throw new AuraHandledException('Access denied to files.');
        }
        List<ContentDocumentLink> links = [
            SELECT Id, ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :accountId
            AND ContentDocumentId = :contentDocumentId
            AND ContentDocument.IsDeleted = false
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        if (links.isEmpty()) {
            throw new AuraHandledException('Document not found or not linked to this Account.');
        }
        if (!Schema.sObjectType.ContentDocument.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete this file.');
        }
        ContentDocument doc = new ContentDocument(Id = contentDocumentId);
        delete doc;
        updateAccountDocumentSummary(accountId);
    }

    /**
     * Builds the document summary string for an Account from linked ContentVersions.
     * @TestVisible for test coverage of summary logic when Account update is not allowed by FLS.
     */
    @TestVisible
    private static String getAccountDocumentSummary(Id accountId) {
        if (accountId == null) {
            return '';
        }
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :accountId
            AND ContentDocument.IsDeleted = false
            WITH SECURITY_ENFORCED
        ];
        if (links.isEmpty()) {
            return '';
        }
        Set<Id> docIds = new Set<Id>();
        for (ContentDocumentLink link : links) {
            docIds.add(link.ContentDocumentId);
        }
        List<ContentVersion> versions = [
            SELECT Document_Category_fileupload__c
            FROM ContentVersion
            WHERE ContentDocumentId IN :docIds
            AND IsLatest = true
            AND Document_Category_fileupload__c IN :ALLOWED_CATEGORIES
            WITH SECURITY_ENFORCED
        ];
        Map<String, Integer> countByCategory = new Map<String, Integer>();
        for (String cat : ALLOWED_CATEGORIES) {
            countByCategory.put(cat, 0);
        }
        for (ContentVersion cv : versions) {
            String cat = cv.Document_Category_fileupload__c;
            if (String.isNotBlank(cat) && countByCategory.containsKey(cat)) {
                countByCategory.put(cat, countByCategory.get(cat) + 1);
            }
        }
        List<String> parts = new List<String>();
        for (String cat : new List<String>{ 'Dr_Business_Card', 'Sample_Prescription', 'Other_Supporting' }) {
            Integer n = countByCategory.get(cat);
            if (n != null && n > 0) {
                String label = CATEGORY_TAGS.get(cat);
                if (label == null) label = cat;
                parts.add(label + ': ' + n);
            }
        }
        String summary = String.join(parts, '; ');
        if (summary.length() > 255) {
            summary = summary.substring(0, 255);
        }
        return summary;
    }

    /**
     * Recomputes Uploaded_Document_Summary__c on the Account from all linked ContentVersions
     * with Document_Category_fileupload__c set, then updates the Account.
     */
    private static void updateAccountDocumentSummary(Id accountId) {
        if (accountId == null) {
            return;
        }
        try {
            if (!Schema.sObjectType.Account.isUpdateable()) {
                return;
            }
            if (!Schema.sObjectType.Account.fields.Uploaded_Document_Summary__c.isUpdateable()) {
                return;
            }
        } catch (Exception e) {
            return; // field may not exist in org
        }
        String summary = getAccountDocumentSummary(accountId);
        try {
            Account a = new Account(Id = accountId, Uploaded_Document_Summary__c = summary);
            update a;
        } catch (Exception e) {
            // Don't fail the upload if summary update fails (e.g. field not in org)
        }
    }
}