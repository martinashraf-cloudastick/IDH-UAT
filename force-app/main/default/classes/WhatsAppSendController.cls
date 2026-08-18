/**
 * Aura-enabled controller for WhatsApp newsletter notify from visitNewsletterDocuments.
 * Sends one Cequens template message per selected *document* (ContentDocument or Files__c URL).
 * A Newsletter with multiple Files must not stamp the whole Visit_NewsLetter as sent.
 */
public with sharing class WhatsAppSendController {
    private static final String EGYPT_COUNTRY_CODE = '20';
    private static final Integer MAX_SELECTED = 20;
    private static final String URL_DOC_SUFFIX = 'url';

    public class SendContext {
        @AuraEnabled public Id visitId;
        @AuraEnabled public Id accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public Boolean optIn;
        @AuraEnabled public Boolean isConfigured;
        @AuraEnabled public String configurationMessage;
        @AuraEnabled public String defaultPhone;
        @AuraEnabled public List<SendStatusItem> sendStatuses;
    }

    public class SendStatusItem {
        @AuraEnabled public Id visitNewsletterId;
        @AuraEnabled public String contentDocumentId;
        @AuraEnabled public String documentKey;
        @AuraEnabled public Boolean whatsAppSent;
        @AuraEnabled public Datetime whatsAppSentDate;
        @AuraEnabled public String whatsAppRecipientPhone;
    }

    /** One selected file from the LWC (documentKey = visitNewsletterId + '-' + contentDocumentId|url). */
    public class DocumentSelection {
        @AuraEnabled public Id visitNewsletterId { get; set; }
        @AuraEnabled public String contentDocumentId { get; set; }
        @AuraEnabled public String documentKey { get; set; }
    }

    public class ItemResult {
        @AuraEnabled public Id visitNewsletterId;
        @AuraEnabled public String contentDocumentId;
        @AuraEnabled public String documentKey;
        @AuraEnabled public Boolean success;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public String metaMessageId;
    }

    public class SendBatchResult {
        @AuraEnabled public Integer sentCount;
        @AuraEnabled public Integer failedCount;
        @AuraEnabled public List<ItemResult> items;
        @AuraEnabled public Boolean optIn;
    }

    @AuraEnabled
    public static SendContext getSendContext(Id visitId) {
        if (visitId == null) {
            throw new AuraHandledException('Visit Id is required.');
        }

        List<Visit__c> visits = [
            SELECT Id,
                   Account__c,
                   Account__r.Name,
                   Account__r.Mobile__c,
                   Account__r.WhatsApp_Opt_In__c,
                   Account__r.WhatsApp_Opt_In_Date__c
            FROM Visit__c
            WHERE Id = :visitId
            LIMIT 1
        ];
        visits = (List<Visit__c>) Security.stripInaccessible(
            AccessType.READABLE,
            visits
        ).getRecords();
        if (visits.isEmpty()) {
            throw new AuraHandledException('Visit was not found.');
        }
        Visit__c visit = visits[0];

        SendContext ctx = new SendContext();
        ctx.visitId = visit.Id;
        ctx.accountId = visit.Account__c;
        ctx.accountName = visit.Account__r != null ? visit.Account__r.Name : null;
        ctx.optIn = isAccountOptedIn(visit.Account__r);
        String userCompany = getCurrentUserCompany();
        ctx.isConfigured = WhatsAppMessagingService.isConfigured(userCompany);
        ctx.configurationMessage = WhatsAppMessagingService.configurationGapMessage(userCompany);
        ctx.defaultPhone = resolveDefaultPhone(visit.Account__r);
        if (ctx.defaultPhone == null) {
            ctx.defaultPhone = '';
        }
        ctx.sendStatuses = loadSendStatuses(visitId);
        return ctx;
    }

    @AuraEnabled
    public static SendBatchResult sendNewslettersToDoctor(
        Id visitId,
        List<DocumentSelection> selections,
        String recipientPhoneE164
    ) {
        if (visitId == null) {
            throw new AuraHandledException('Visit Id is required.');
        }
        if (selections == null || selections.isEmpty()) {
            throw new AuraHandledException('Select at least one newsletter document.');
        }

        String normalizedPhone = normalizePhone(recipientPhoneE164);
        if (String.isBlank(normalizedPhone)) {
            throw new AuraHandledException(
                'Enter a valid phone number (e.g. 01xxxxxxxxx or +20...).'
            );
        }

        enforceSendPermissions();

        List<Visit__c> visits = [
            SELECT Id,
                   Account__c,
                   Account__r.Name,
                   Account__r.Mobile__c,
                   Account__r.WhatsApp_Opt_In__c
            FROM Visit__c
            WHERE Id = :visitId
            LIMIT 1
        ];
        visits = (List<Visit__c>) Security.stripInaccessible(
            AccessType.READABLE,
            visits
        ).getRecords();
        if (visits.isEmpty()) {
            throw new AuraHandledException('Visit was not found.');
        }
        Visit__c visit = visits[0];
        if (visit.Account__c == null) {
            throw new AuraHandledException('Visit has no Account (doctor).');
        }

        List<DocumentSelection> uniqueSelections = normalizeSelections(selections);
        if (uniqueSelections.size() > MAX_SELECTED) {
            throw new AuraHandledException(
                'Select at most ' + MAX_SELECTED + ' documents.'
            );
        }

        Set<Id> junctionIds = new Set<Id>();
        for (DocumentSelection sel : uniqueSelections) {
            junctionIds.add(sel.visitNewsletterId);
        }

        List<Visit_NewsLetter__c> junctionRows = (List<Visit_NewsLetter__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id,
                       Visit__c,
                       Newsletter__c,
                       Newsletter__r.Name,
                       Newsletter__r.Files__c
                FROM Visit_NewsLetter__c
                WHERE Id IN :junctionIds
                  AND Visit__c = :visitId
            ]
        ).getRecords();
        Map<Id, Visit_NewsLetter__c> junctionsById = new Map<Id, Visit_NewsLetter__c>(junctionRows);
        if (junctionsById.size() != junctionIds.size()) {
            throw new AuraHandledException(
                'One or more selected newsletters do not belong to this visit.'
            );
        }

        Set<String> alreadySentKeys = loadAlreadySentDocumentKeys(visitId, junctionIds, normalizedPhone);
        List<DocumentSelection> toSend = new List<DocumentSelection>();
        for (DocumentSelection sel : uniqueSelections) {
            if (!alreadySentKeys.contains(sel.documentKey)) {
                toSend.add(sel);
            }
        }
        if (toSend.isEmpty()) {
            throw new AuraHandledException(
                'The selected documents were already sent via WhatsApp.'
            );
        }

        String accountMobile = resolveDefaultPhone(visit.Account__r);
        String source =
            (accountMobile != null && accountMobile == normalizedPhone)
                ? 'Account.Mobile__c'
                : 'Manual';

        SendBatchResult batch = new SendBatchResult();
        batch.sentCount = 0;
        batch.failedCount = 0;
        batch.items = new List<ItemResult>();
        batch.optIn = false;

        String userCompany = getCurrentUserCompany();
        if (!WhatsAppMessagingService.isConfigured(userCompany)) {
            // Fail the whole batch fast — no point resolving document URLs.
            SendBatchResult uncfg = new SendBatchResult();
            uncfg.sentCount = 0;
            uncfg.failedCount = toSend.size();
            uncfg.optIn = false;
            String cfgMsg = WhatsAppMessagingService.configurationGapMessage(userCompany);
            List<WhatsApp_Send_Log__c> cfgLogs = new List<WhatsApp_Send_Log__c>();
            uncfg.items = new List<ItemResult>();
            for (DocumentSelection sel : toSend) {
                ItemResult item = new ItemResult();
                item.visitNewsletterId = sel.visitNewsletterId;
                item.contentDocumentId = sel.contentDocumentId;
                item.documentKey = sel.documentKey;
                item.success = false;
                item.errorMessage = cfgMsg;
                uncfg.items.add(item);
                cfgLogs.add(
                    buildLog(
                        visit, junctionsById.get(sel.visitNewsletterId),
                        normalizedPhone, source, 'Failed', cfgMsg, null,
                        sel.contentDocumentId, null
                    )
                );
            }
            Database.insert(cfgLogs, false);
            return uncfg;
        }

        DocResolveOutcome docs = resolveDocumentRefs(junctionsById, toSend);
        if (docs.createdDistributions) {
            return buildRetryBatch(visit, junctionsById, toSend, normalizedPhone, source);
        }

        Map<String, WhatsAppMessagingService.SendResult> apiByKey =
            new Map<String, WhatsAppMessagingService.SendResult>();
        for (DocumentSelection sel : toSend) {
            DocumentRef doc = docs.byDocumentKey.get(sel.documentKey);
            if (doc == null || String.isBlank(doc.url)) {
                WhatsAppMessagingService.SendResult missing = new WhatsAppMessagingService.SendResult();
                missing.success = false;
                missing.errorMessage =
                    'No public document URL for this file. '
                    + 'Attach a File on the Newsletter, or set Newsletter Files URL.';
                apiByKey.put(sel.documentKey, missing);
                continue;
            }
            apiByKey.put(
                sel.documentKey,
                WhatsAppMessagingService.sendTemplateMessage(
                    normalizedPhone,
                    doc.url,
                    doc.filename,
                    userCompany
                )
            );
        }

        List<WhatsApp_Send_Log__c> logs = new List<WhatsApp_Send_Log__c>();
        for (DocumentSelection sel : toSend) {
            Visit_NewsLetter__c junction = junctionsById.get(sel.visitNewsletterId);
            WhatsAppMessagingService.SendResult apiResult = apiByKey.get(sel.documentKey);
            DocumentRef doc = docs.byDocumentKey.get(sel.documentKey);

            ItemResult item = new ItemResult();
            item.visitNewsletterId = sel.visitNewsletterId;
            item.contentDocumentId = sel.contentDocumentId;
            item.documentKey = sel.documentKey;
            item.metaMessageId = apiResult != null ? apiResult.metaMessageId : null;

            if (apiResult != null && apiResult.success) {
                item.success = true;
                batch.sentCount++;
                logs.add(
                    buildLog(
                        visit,
                        junction,
                        normalizedPhone,
                        source,
                        'Sent',
                        null,
                        item.metaMessageId,
                        sel.contentDocumentId,
                        doc != null ? doc.url : null
                    )
                );
            } else {
                item.success = false;
                item.errorMessage = apiResult != null ? apiResult.errorMessage : 'No API result';
                batch.failedCount++;
                logs.add(
                    buildLog(
                        visit,
                        junction,
                        normalizedPhone,
                        source,
                        'Failed',
                        item.errorMessage,
                        item.metaMessageId,
                        sel.contentDocumentId,
                        doc != null ? doc.url : null
                    )
                );
            }
            batch.items.add(item);
        }

        if (!logs.isEmpty()) {
            Database.insert(logs, false);
        }
        if (batch.sentCount > 0) {
            tryMarkOptIn(visit.Account__c, visit.Account__r);
            batch.optIn = true;
        }
        return batch;
    }

    private static List<DocumentSelection> normalizeSelections(List<DocumentSelection> selections) {
        List<DocumentSelection> unique = new List<DocumentSelection>();
        Set<String> seen = new Set<String>();
        for (DocumentSelection raw : selections) {
            if (raw == null || raw.visitNewsletterId == null) {
                continue;
            }
            DocumentSelection sel = new DocumentSelection();
            sel.visitNewsletterId = raw.visitNewsletterId;
            sel.contentDocumentId = String.isNotBlank(raw.contentDocumentId)
                ? raw.contentDocumentId.trim()
                : null;
            sel.documentKey = String.isNotBlank(raw.documentKey)
                ? raw.documentKey.trim()
                : buildDocumentKey(sel.visitNewsletterId, sel.contentDocumentId);
            if (seen.contains(sel.documentKey)) {
                continue;
            }
            seen.add(sel.documentKey);
            unique.add(sel);
        }
        return unique;
    }

    @TestVisible
    private static String buildDocumentKey(Id visitNewsletterId, String contentDocumentId) {
        String suffix = String.isNotBlank(contentDocumentId) ? contentDocumentId : URL_DOC_SUFFIX;
        return String.valueOf(visitNewsletterId) + '-' + suffix;
    }

    private static Set<String> loadAlreadySentDocumentKeys(
        Id visitId,
        Set<Id> junctionIds,
        String normalizedPhone
    ) {
        Set<String> keys = new Set<String>();
        for (WhatsApp_Send_Log__c logRow : [
            SELECT Visit_Newsletter__c, Content_Document_Id__c, Recipient_Phone__c
            FROM WhatsApp_Send_Log__c
            WHERE Visit__c = :visitId
              AND Visit_Newsletter__c IN :junctionIds
              AND Status__c = 'Sent'
        ]) {
            if (!phonesMatch(logRow.Recipient_Phone__c, normalizedPhone)) {
                continue;
            }
            keys.add(buildDocumentKey(logRow.Visit_Newsletter__c, logRow.Content_Document_Id__c));
        }
        return keys;
    }

    private static SendBatchResult buildRetryBatch(
        Visit__c visit,
        Map<Id, Visit_NewsLetter__c> junctionsById,
        List<DocumentSelection> toSend,
        String normalizedPhone,
        String source
    ) {
        SendBatchResult retryBatch = new SendBatchResult();
        retryBatch.sentCount = 0;
        retryBatch.failedCount = toSend.size();
        retryBatch.items = new List<ItemResult>();
        retryBatch.optIn = false;
        List<WhatsApp_Send_Log__c> retryLogs = new List<WhatsApp_Send_Log__c>();
        String retryMsg =
            'Public document links were prepared. Tap Send again to deliver via WhatsApp.';
        for (DocumentSelection sel : toSend) {
            ItemResult item = new ItemResult();
            item.visitNewsletterId = sel.visitNewsletterId;
            item.contentDocumentId = sel.contentDocumentId;
            item.documentKey = sel.documentKey;
            item.success = false;
            item.errorMessage = retryMsg;
            retryBatch.items.add(item);
            retryLogs.add(
                buildLog(
                    visit,
                    junctionsById.get(sel.visitNewsletterId),
                    normalizedPhone,
                    source,
                    'Failed',
                    retryMsg,
                    null,
                    sel.contentDocumentId,
                    null
                )
            );
        }
        Database.insert(retryLogs, false);
        return retryBatch;
    }

    @TestVisible
    private static Set<String> loadAlreadySentDocumentKeysForTest(
        Id visitId,
        Set<Id> junctionIds,
        String normalizedPhone
    ) {
        return loadAlreadySentDocumentKeys(visitId, junctionIds, normalizedPhone);
    }

    /** Best-effort; never throws after a successful Cequens send. */
    private static void tryMarkOptIn(Id accountId, Account accountRow) {
        if (accountId == null) {
            return;
        }
        if (isAccountOptedIn(accountRow)) {
            return;
        }
        if (!Schema.sObjectType.Account.isUpdateable()
            || !Schema.sObjectType.Account.fields.WhatsApp_Opt_In__c.isUpdateable()
            || !Schema.sObjectType.Account.fields.WhatsApp_Opt_In_Date__c.isUpdateable()) {
            return;
        }
        try {
            update new Account(
                Id = accountId,
                WhatsApp_Opt_In__c = true,
                WhatsApp_Opt_In_Date__c = Date.today()
            );
        } catch (Exception e) {
            // ponytail: message already sent; opt-in can be fixed manually.
        }
    }

    private static void enforceSendPermissions() {
        if (!Schema.sObjectType.WhatsApp_Send_Log__c.isCreateable()) {
            throw new AuraHandledException(
                'You do not have permission to send or record WhatsApp newsletter notifications.'
            );
        }
    }

    /** Per-document sent status from successful send logs (not Visit_NewsLetter.WhatsApp_Sent__c). */
    private static List<SendStatusItem> loadSendStatuses(Id visitId) {
        List<SendStatusItem> statuses = new List<SendStatusItem>();
        for (WhatsApp_Send_Log__c logRow : [
            SELECT Visit_Newsletter__c,
                   Content_Document_Id__c,
                   CreatedDate,
                   Recipient_Phone__c
            FROM WhatsApp_Send_Log__c
            WHERE Visit__c = :visitId
              AND Status__c = 'Sent'
            ORDER BY CreatedDate ASC
        ]) {
            if (logRow.Visit_Newsletter__c == null) {
                continue;
            }
            SendStatusItem item = new SendStatusItem();
            item.visitNewsletterId = logRow.Visit_Newsletter__c;
            item.contentDocumentId = logRow.Content_Document_Id__c;
            item.documentKey = buildDocumentKey(
                logRow.Visit_Newsletter__c,
                logRow.Content_Document_Id__c
            );
            item.whatsAppSent = true;
            item.whatsAppSentDate = logRow.CreatedDate;
            item.whatsAppRecipientPhone = logRow.Recipient_Phone__c;
            statuses.add(item);
        }
        return statuses;
    }

    private static WhatsApp_Send_Log__c buildLog(
        Visit__c visit,
        Visit_NewsLetter__c junction,
        String phone,
        String phoneSource,
        String status,
        String errorMessage,
        String metaMessageId,
        String contentDocumentId,
        String documentUrl
    ) {
        WhatsApp_Send_Log__c logRow = new WhatsApp_Send_Log__c();
        logRow.Visit__c = visit.Id;
        if (junction != null) {
            logRow.Visit_Newsletter__c = junction.Id;
            logRow.Newsletter__c = junction.Newsletter__c;
        }
        logRow.Account__c = visit.Account__c;
        logRow.Recipient_Phone__c = phone;
        logRow.Phone_Source__c = phoneSource;
        logRow.Status__c = status;
        logRow.Error_Message__c = errorMessage;
        logRow.Sent_By__c = UserInfo.getUserId();
        logRow.Meta_Message_Id__c = metaMessageId;
        logRow.Content_Document_Id__c = contentDocumentId;
        logRow.Document_URL__c = documentUrl;
        return logRow;
    }

    private class DocumentRef {
        String url;
        String filename;
    }

    private class DocResolveOutcome {
        Map<String, DocumentRef> byDocumentKey = new Map<String, DocumentRef>();
        Boolean createdDistributions = false;
    }

    /**
     * Resolve a public URL for each selection.
     * - URL-only (no contentDocumentId): Newsletter.Files__c when http(s)
     * - contentDocumentId: that specific ContentDocument's ContentDistribution download URL
     */
    private static DocResolveOutcome resolveDocumentRefs(
        Map<Id, Visit_NewsLetter__c> junctionsById,
        List<DocumentSelection> selections
    ) {
        DocResolveOutcome outcome = new DocResolveOutcome();
        Set<Id> newsletterIds = new Set<Id>();
        Set<Id> requestedCdIds = new Set<Id>();

        for (DocumentSelection sel : selections) {
            Visit_NewsLetter__c junction = junctionsById.get(sel.visitNewsletterId);
            if (junction != null && junction.Newsletter__c != null) {
                newsletterIds.add(junction.Newsletter__c);
            }
            if (String.isBlank(sel.contentDocumentId)) {
                String filesUrl = junction != null && junction.Newsletter__r != null
                    ? junction.Newsletter__r.Files__c
                    : null;
                if (String.isNotBlank(filesUrl)
                    && (filesUrl.startsWith('http://') || filesUrl.startsWith('https://'))) {
                    DocumentRef ref = new DocumentRef();
                    ref.url = filesUrl.trim();
                    ref.filename = junction.Newsletter__r != null
                        && String.isNotBlank(junction.Newsletter__r.Name)
                        ? junction.Newsletter__r.Name + '.pdf'
                        : 'newsletter.pdf';
                    outcome.byDocumentKey.put(sel.documentKey, ref);
                }
            } else {
                try {
                    requestedCdIds.add((Id) sel.contentDocumentId);
                } catch (Exception e) {
                    // invalid id — left unresolved
                }
            }
        }

        if (requestedCdIds.isEmpty()) {
            return outcome;
        }

        Map<Id, List<ContentDocumentLink>> linksByNewsletter =
            NewsletterViewTimeWriter.getDocumentLinks(newsletterIds);

        Map<String, Id> keyToCv = new Map<String, Id>();
        Map<Id, String> filenameByCv = new Map<Id, String>();
        Set<Id> contentVersionIds = new Set<Id>();

        for (DocumentSelection sel : selections) {
            if (String.isBlank(sel.contentDocumentId) || outcome.byDocumentKey.containsKey(sel.documentKey)) {
                continue;
            }
            Visit_NewsLetter__c junction = junctionsById.get(sel.visitNewsletterId);
            if (junction == null || junction.Newsletter__c == null) {
                continue;
            }
            List<ContentDocumentLink> links = linksByNewsletter.get(junction.Newsletter__c);
            if (links == null) {
                continue;
            }
            ContentDocumentLink match = null;
            for (ContentDocumentLink link : links) {
                if (String.valueOf(link.ContentDocumentId) == sel.contentDocumentId) {
                    match = link;
                    break;
                }
            }
            if (match == null || match.ContentDocument.LatestPublishedVersionId == null) {
                continue;
            }
            Id cvId = match.ContentDocument.LatestPublishedVersionId;
            keyToCv.put(sel.documentKey, cvId);
            contentVersionIds.add(cvId);
            String title = match.ContentDocument.Title;
            String ext = match.ContentDocument.FileExtension;
            if (String.isNotBlank(title) && String.isNotBlank(ext)
                && !title.toLowerCase().endsWith('.' + ext.toLowerCase())) {
                filenameByCv.put(cvId, title + '.' + ext);
            } else if (String.isNotBlank(title)) {
                filenameByCv.put(cvId, title);
            } else {
                filenameByCv.put(cvId, 'newsletter.pdf');
            }
        }

        if (contentVersionIds.isEmpty()) {
            return outcome;
        }

        Map<Id, ContentDistribution> distByCv = new Map<Id, ContentDistribution>();
        for (ContentDistribution cd : [
            SELECT ContentVersionId, DistributionPublicUrl, ContentDownloadUrl
            FROM ContentDistribution
            WHERE ContentVersionId IN :contentVersionIds
            ORDER BY CreatedDate ASC
        ]) {
            distByCv.put(cd.ContentVersionId, cd);
        }

        Set<Id> missingCvs = new Set<Id>();
        for (Id cvId : contentVersionIds) {
            if (!distByCv.containsKey(cvId)) {
                missingCvs.add(cvId);
            }
        }
        if (!missingCvs.isEmpty()) {
            NewsletterViewTimeWriter.resolvePublicViewUrls(missingCvs);
            outcome.createdDistributions = true;
            for (ContentDistribution cd : [
                SELECT ContentVersionId, DistributionPublicUrl, ContentDownloadUrl
                FROM ContentDistribution
                WHERE ContentVersionId IN :missingCvs
                ORDER BY CreatedDate ASC
            ]) {
                distByCv.put(cd.ContentVersionId, cd);
            }
        }

        for (String documentKey : keyToCv.keySet()) {
            Id cvId = keyToCv.get(documentKey);
            ContentDistribution cd = distByCv.get(cvId);
            if (cd == null) {
                continue;
            }
            String url = String.isNotBlank(cd.ContentDownloadUrl)
                ? cd.ContentDownloadUrl
                : cd.DistributionPublicUrl;
            if (String.isBlank(url)) {
                continue;
            }
            DocumentRef ref = new DocumentRef();
            ref.url = url;
            ref.filename = filenameByCv.containsKey(cvId) ? filenameByCv.get(cvId) : 'newsletter.pdf';
            outcome.byDocumentKey.put(documentKey, ref);
        }
        return outcome;
    }

    /** Running user's Company__c — drives CMDT config selection per company. */
    private static String getCurrentUserCompany() {
        List<User> users = [SELECT Company__c FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        return users.isEmpty() ? null : users[0].Company__c;
    }

    /** Account Mobile only — safe after stripInaccessible. */
    @TestVisible
    private static String resolveDefaultPhone(Account acc) {
        if (acc == null) {
            return null;
        }
        Object raw = acc.getPopulatedFieldsAsMap().get('Mobile__c');
        return normalizePhone(raw == null ? null : String.valueOf(raw));
    }

    @TestVisible
    private static Boolean isAccountOptedIn(Account acc) {
        if (acc == null) {
            return false;
        }
        Object raw = acc.getPopulatedFieldsAsMap().get('WhatsApp_Opt_In__c');
        return raw == true;
    }

    /**
     * Normalize for WhatsApp. If the user provides an explicit +country code, keep it.
     * Otherwise default to Egypt (+20), stripping a leading local 0 when present.
     */
    @TestVisible
    private static String normalizePhone(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        String trimmed = raw.trim();
        String digits = trimmed.replaceAll('[^0-9]', '');
        if (digits.length() < 8) {
            return null;
        }

        if (trimmed.startsWith('+')) {
            return '+' + digits;
        }
        if (digits.startsWith(EGYPT_COUNTRY_CODE)) {
            return '+' + digits;
        }
        if (digits.startsWith('0')) {
            return '+' + EGYPT_COUNTRY_CODE + digits.substring(1);
        }
        return '+' + EGYPT_COUNTRY_CODE + digits;
    }

    private static String phoneDigits(String phone) {
        return String.isBlank(phone) ? '' : phone.replaceAll('[^0-9]', '');
    }

    private static Boolean phonesMatch(String left, String right) {
        String leftDigits = phoneDigits(left);
        String rightDigits = phoneDigits(right);
        return String.isNotBlank(leftDigits) && leftDigits == rightDigits;
    }
}