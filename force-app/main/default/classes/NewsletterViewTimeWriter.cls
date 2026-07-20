/**
 * System-mode writer for newsletter view-time increments after record-level access checks.
 */
public without sharing class NewsletterViewTimeWriter {
    public static NewsletterViewTimeController.ViewTimeResult apply(
        Id visitId,
        Id visitNewsletterId,
        Decimal durationMinutes
    ) {
        List<Visit_NewsLetter__c> junctions = [
            SELECT Id, Visit__c, Document_View_Time_Mins__c
            FROM Visit_NewsLetter__c
            WHERE Id = :visitNewsletterId
            FOR UPDATE
        ];
        if (junctions.isEmpty()) {
            throw new AuraHandledException('Visit Newsletter record was not found.');
        }
        Visit_NewsLetter__c junction = junctions[0];

        List<Visit__c> visits = [
            SELECT Id, Newsletter_View_Time_Mins__c
            FROM Visit__c
            WHERE Id = :visitId
            FOR UPDATE
        ];
        if (visits.isEmpty()) {
            throw new AuraHandledException('Visit record was not found.');
        }
        Visit__c visit = visits[0];

        Decimal currentDoc =
            junction.Document_View_Time_Mins__c == null
                ? 0
                : junction.Document_View_Time_Mins__c;
        Decimal currentVisit =
            visit.Newsletter_View_Time_Mins__c == null
                ? 0
                : visit.Newsletter_View_Time_Mins__c;

        junction.Document_View_Time_Mins__c =
            (currentDoc + durationMinutes).setScale(2, RoundingMode.HALF_UP);
        visit.Newsletter_View_Time_Mins__c =
            (currentVisit + durationMinutes).setScale(2, RoundingMode.HALF_UP);

        try {
            update junction;
            update visit;
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }

        NewsletterViewTimeController.ViewTimeResult result =
            new NewsletterViewTimeController.ViewTimeResult();
        result.visitNewsletterId = junction.Id;
        result.documentTotalMinutes = junction.Document_View_Time_Mins__c;
        result.visitTotalMinutes = visit.Newsletter_View_Time_Mins__c;
        return result;
    }

    public static Map<Id, List<ContentDocumentLink>> getDocumentLinks(Set<Id> newsletterIds) {
        Map<Id, List<ContentDocumentLink>> filesByNewsletter =
            new Map<Id, List<ContentDocumentLink>>();
        if (newsletterIds == null || newsletterIds.isEmpty()) {
            return filesByNewsletter;
        }
        for (ContentDocumentLink link : [
            SELECT LinkedEntityId,
                   ContentDocumentId,
                   ContentDocument.Title,
                   ContentDocument.FileExtension,
                   ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :newsletterIds
            ORDER BY ContentDocument.Title ASC
        ]) {
            if (!filesByNewsletter.containsKey(link.LinkedEntityId)) {
                filesByNewsletter.put(link.LinkedEntityId, new List<ContentDocumentLink>());
            }
            filesByNewsletter.get(link.LinkedEntityId).add(link);
        }
        return filesByNewsletter;
    }

    public static String resolvePublicViewUrl(Id contentVersionId, String newsletterFilesUrl) {
        String publicNewsletterUrl = normalizePublicUrl(newsletterFilesUrl);
        if (String.isNotBlank(publicNewsletterUrl)) {
            return publicNewsletterUrl;
        }
        if (contentVersionId == null) {
            return null;
        }

        List<ContentDistribution> existing = [
            SELECT DistributionPublicUrl, ContentDownloadUrl
            FROM ContentDistribution
            WHERE ContentVersionId = :contentVersionId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return pickDistributionUrl(existing[0]);
        }

        ContentDistribution distribution = new ContentDistribution();
        distribution.Name = 'Newsletter View';
        distribution.ContentVersionId = contentVersionId;
        distribution.PreferencesAllowViewInBrowser = true;
        distribution.PreferencesAllowOriginalDownload = true;
        distribution.PreferencesNotifyOnVisit = false;
        insert distribution;

        distribution = [
            SELECT DistributionPublicUrl, ContentDownloadUrl
            FROM ContentDistribution
            WHERE Id = :distribution.Id
            LIMIT 1
        ];
        return pickDistributionUrl(distribution);
    }

    private static String normalizePublicUrl(String url) {
        if (String.isBlank(url)) {
            return null;
        }
        String trimmed = url.trim();
        if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
            return trimmed;
        }
        return null;
    }

    private static String pickDistributionUrl(ContentDistribution distribution) {
        if (distribution == null) {
            return null;
        }
        if (String.isNotBlank(distribution.DistributionPublicUrl)) {
            return distribution.DistributionPublicUrl;
        }
        if (String.isNotBlank(distribution.ContentDownloadUrl)) {
            return distribution.ContentDownloadUrl;
        }
        return null;
    }
}