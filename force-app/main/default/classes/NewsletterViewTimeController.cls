/**
 * Tracks newsletter document view time (minutes) on Visit_NewsLetter__c and Visit__c.
 * Sharing is enforced for reads; time writes use elevated DML after record-level checks.
 * Documents are resolved from Newsletter__c Files (ContentDocument) and optional Files__c URL.
 */
public with sharing class NewsletterViewTimeController {

    private static final Decimal MAX_DURATION_MINUTES = 240;

    public class NewsletterViewItem {
        @AuraEnabled public Id visitNewsletterId;
        @AuraEnabled public Id newsletterId;
        @AuraEnabled public String newsletterName;
        @AuraEnabled public String documentTitle;
        @AuraEnabled public String filesUrl;
        @AuraEnabled public String viewUrl;
        @AuraEnabled public String publicViewUrl;
        @AuraEnabled public String newsletterFilesUrl;
        @AuraEnabled public String thumbnailUrl;
        @AuraEnabled public String thumbnailBase64;
        @AuraEnabled public String fileExtension;
        @AuraEnabled public Id contentDocumentId;
        @AuraEnabled public Id contentVersionId;
        @AuraEnabled public String documentKey;
        @AuraEnabled public Decimal documentViewTimeMinutes;
        @AuraEnabled public Boolean hasDocument;
    }

    public class DocumentPreview {
        @AuraEnabled public String base64Data;
        @AuraEnabled public String mimeType;
        @AuraEnabled public String fileName;
    }

    public class ViewTimeResult {
        @AuraEnabled public Decimal visitTotalMinutes;
        @AuraEnabled public Decimal documentTotalMinutes;
        @AuraEnabled public Id visitNewsletterId;
    }

    @AuraEnabled(cacheable=true)
    public static List<NewsletterViewItem> getNewslettersForVisit(Id visitId) {
        if (visitId == null) {
            throw new AuraHandledException('Visit Id is required.');
        }

        List<Visit_NewsLetter__c> rows = [
            SELECT Id,
                   Name,
                   Newsletter__c,
                   Newsletter__r.Name,
                   Newsletter__r.Files__c,
                   Document_View_Time_Mins__c
            FROM Visit_NewsLetter__c
            WHERE Visit__c = :visitId
            ORDER BY Name ASC
        ];

        Set<Id> newsletterIds = new Set<Id>();
        for (Visit_NewsLetter__c row : rows) {
            if (row.Newsletter__c != null) {
                newsletterIds.add(row.Newsletter__c);
            }
        }

        Map<Id, List<ContentDocumentLink>> filesByNewsletter =
            NewsletterViewTimeWriter.getDocumentLinks(newsletterIds);

        List<NewsletterViewItem> results = new List<NewsletterViewItem>();

        for (Visit_NewsLetter__c row : rows) {
            Decimal viewMinutes =
                row.Document_View_Time_Mins__c == null ? 0 : row.Document_View_Time_Mins__c;
            String newsletterName =
                row.Newsletter__r != null ? row.Newsletter__r.Name : row.Name;
            List<ContentDocumentLink> links =
                row.Newsletter__c == null
                    ? new List<ContentDocumentLink>()
                    : filesByNewsletter.get(row.Newsletter__c);

            if (links != null && !links.isEmpty()) {
                String newsletterFilesUrl =
                    row.Newsletter__r != null ? row.Newsletter__r.Files__c : null;
                for (ContentDocumentLink link : links) {
                    NewsletterViewItem item = baseItem(row, newsletterName, viewMinutes);
                    item.newsletterFilesUrl = newsletterFilesUrl;
                    item.publicViewUrl = resolveNewsletterPublicUrl(newsletterFilesUrl);
                    item.contentDocumentId = link.ContentDocumentId;
                    item.contentVersionId = link.ContentDocument.LatestPublishedVersionId;
                    item.documentTitle = buildDocumentTitle(link);
                    item.documentKey = String.valueOf(row.Id) + '-' + String.valueOf(link.ContentDocumentId);
                    item.fileExtension = link.ContentDocument.FileExtension;
                    item.filesUrl = buildDownloadUrl(link.ContentDocumentId);
                    item.viewUrl = buildViewUrl(
                        link.ContentDocument.LatestPublishedVersionId,
                        link.ContentDocument.FileExtension
                    );
                    item.thumbnailUrl = buildThumbnailUrl(
                        link.ContentDocument.LatestPublishedVersionId,
                        link.ContentDocument.FileExtension
                    );
                    item.hasDocument = true;
                    results.add(item);
                }
            } else if (row.Newsletter__r != null && String.isNotBlank(row.Newsletter__r.Files__c)) {
                NewsletterViewItem item = baseItem(row, newsletterName, viewMinutes);
                item.documentTitle = newsletterName;
                item.documentKey = String.valueOf(row.Id) + '-url';
                item.newsletterFilesUrl = row.Newsletter__r.Files__c;
                item.filesUrl = row.Newsletter__r.Files__c;
                item.viewUrl = row.Newsletter__r.Files__c;
                item.publicViewUrl = row.Newsletter__r.Files__c;
                item.thumbnailUrl = null;
                item.hasDocument = true;
                results.add(item);
            } else {
                NewsletterViewItem item = baseItem(row, newsletterName, viewMinutes);
                item.documentTitle = newsletterName;
                item.documentKey = String.valueOf(row.Id) + '-empty';
                item.hasDocument = false;
                results.add(item);
            }
        }
        return results;
    }

    private static NewsletterViewItem baseItem(
        Visit_NewsLetter__c row,
        String newsletterName,
        Decimal viewMinutes
    ) {
        NewsletterViewItem item = new NewsletterViewItem();
        item.visitNewsletterId = row.Id;
        item.newsletterId = row.Newsletter__c;
        item.newsletterName = newsletterName;
        item.documentViewTimeMinutes = viewMinutes;
        return item;
    }

    private static String buildDownloadUrl(Id contentDocumentId) {
        return '/sfc/servlet.shepherd/document/download/'
            + contentDocumentId
            + '?operationContext=S1';
    }

    private static String buildRenditionUrl(Id contentVersionId, String rendition) {
        return '/sfc/servlet.shepherd/version/renditionDownload?rendition='
            + rendition
            + '&versionId='
            + contentVersionId
            + '&operationContext=S1';
    }

    private static String buildViewUrl(Id contentVersionId, String fileExtension) {
        String extension = String.isBlank(fileExtension) ? '' : fileExtension.toLowerCase();
        if (extension == 'pdf') {
            return buildRenditionUrl(contentVersionId, 'PDF');
        }
        if (extension == 'png' || extension == 'jpg' || extension == 'jpeg' || extension == 'gif') {
            return buildRenditionUrl(contentVersionId, 'THUMB720BY480');
        }
        return buildRenditionUrl(contentVersionId, 'SVGZ');
    }

    private static String buildThumbnailUrl(Id contentVersionId, String fileExtension) {
        String extension = String.isBlank(fileExtension) ? '' : fileExtension.toLowerCase();
        if (extension == 'png' || extension == 'jpg' || extension == 'jpeg' || extension == 'gif') {
            return buildRenditionUrl(contentVersionId, 'THUMB240BY180');
        }
        return buildRenditionUrl(contentVersionId, 'THUMB120BY90');
    }

    private static String resolveMimeType(String fileExtension) {
        String extension = String.isBlank(fileExtension) ? '' : fileExtension.toLowerCase();
        if (extension == 'pdf') {
            return 'application/pdf';
        }
        if (extension == 'png') {
            return 'image/png';
        }
        if (extension == 'jpg' || extension == 'jpeg') {
            return 'image/jpeg';
        }
        if (extension == 'gif') {
            return 'image/gif';
        }
        return 'application/octet-stream';
    }

    private static String resolveNewsletterPublicUrl(String newsletterFilesUrl) {
        if (String.isBlank(newsletterFilesUrl)) {
            return null;
        }
        String trimmed = newsletterFilesUrl.trim();
        if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
            return trimmed;
        }
        return null;
    }

    @AuraEnabled
    public static String getPublicDocumentUrl(Id contentVersionId, String newsletterFilesUrl) {
        return NewsletterViewTimeWriter.resolvePublicViewUrl(contentVersionId, newsletterFilesUrl);
    }

    @AuraEnabled
    public static Map<Id, String> getPublicDocumentUrls(List<Id> contentVersionIds) {
        if (contentVersionIds == null || contentVersionIds.isEmpty()) {
            return new Map<Id, String>();
        }
        return NewsletterViewTimeWriter.resolvePublicViewUrls(new Set<Id>(contentVersionIds));
    }

    @AuraEnabled
    public static DocumentPreview getDocumentPreview(Id contentVersionId) {
        if (contentVersionId == null) {
            throw new AuraHandledException('Content version Id is required.');
        }

        List<ContentVersion> versions = [
            SELECT Id, Title, FileExtension, ContentSize, VersionData
            FROM ContentVersion
            WHERE Id = :contentVersionId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        if (versions.isEmpty()) {
            throw new AuraHandledException('Document not found or not accessible.');
        }

        ContentVersion version = versions[0];
        if (version.ContentSize != null && version.ContentSize > 6000000) {
            throw new AuraHandledException('File is too large to preview in the app.');
        }
        if (version.VersionData == null || version.VersionData.size() == 0) {
            throw new AuraHandledException('Document content is empty.');
        }

        DocumentPreview preview = new DocumentPreview();
        preview.base64Data = EncodingUtil.base64Encode(version.VersionData);
        preview.mimeType = resolveMimeType(version.FileExtension);
        preview.fileName = version.Title;
        return preview;
    }

    private static String buildDocumentTitle(ContentDocumentLink link) {
        String title = link.ContentDocument.Title;
        if (String.isBlank(title)) {
            return 'Document';
        }
        if (String.isNotBlank(link.ContentDocument.FileExtension)
            && !title.toLowerCase().endsWith('.' + link.ContentDocument.FileExtension.toLowerCase())) {
            return title + '.' + link.ContentDocument.FileExtension;
        }
        return title;
    }

    @AuraEnabled
    public static ViewTimeResult recordDocumentViewSession(
        Id visitId,
        Id visitNewsletterId,
        Decimal durationMinutes
    ) {
        if (visitId == null || visitNewsletterId == null) {
            throw new AuraHandledException('Visit and Visit Newsletter Ids are required.');
        }
        if (durationMinutes == null || durationMinutes <= 0) {
            throw new AuraHandledException('Duration must be greater than zero.');
        }
        if (durationMinutes > MAX_DURATION_MINUTES) {
            throw new AuraHandledException(
                'Duration cannot exceed ' + MAX_DURATION_MINUTES + ' minutes.'
            );
        }

        durationMinutes = durationMinutes.setScale(2, RoundingMode.HALF_UP);

        List<Visit_NewsLetter__c> accessible = [
            SELECT Id, Visit__c
            FROM Visit_NewsLetter__c
            WHERE Id = :visitNewsletterId AND Visit__c = :visitId
            LIMIT 1
        ];
        if (accessible.isEmpty()) {
            throw new AuraHandledException(
                'Visit Newsletter was not found or does not belong to the specified Visit.'
            );
        }

        return NewsletterViewTimeWriter.apply(visitId, visitNewsletterId, durationMinutes);
    }
}