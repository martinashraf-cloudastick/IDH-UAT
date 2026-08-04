/**
 * Aura-enabled controller for WhatsApp newsletter notify from visitNewsletterDocuments.
 * Sends one Meta template message per Send (template has no variables). No document attachments.
 */
public with sharing class WhatsAppSendController {
    private static final String EGYPT_COUNTRY_CODE = '20';
    private static final Integer MAX_SELECTED = 20;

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
        @AuraEnabled public Boolean whatsAppSent;
        @AuraEnabled public Datetime whatsAppSentDate;
        @AuraEnabled public String whatsAppRecipientPhone;
    }

    public class ItemResult {
        @AuraEnabled public Id visitNewsletterId;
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
        ctx.optIn = visit.Account__r != null && visit.Account__r.WhatsApp_Opt_In__c == true;
        ctx.isConfigured = WhatsAppMessagingService.isConfigured();
        ctx.configurationMessage = WhatsAppMessagingService.configurationGapMessage();
        ctx.defaultPhone = normalizePhone(
            visit.Account__r != null ? visit.Account__r.Mobile__c : null
        );
        if (ctx.defaultPhone == null) {
            ctx.defaultPhone = '';
        }
        ctx.sendStatuses = loadSendStatuses(visitId);
        return ctx;
    }

    @AuraEnabled
    public static SendBatchResult sendNewslettersToDoctor(
        Id visitId,
        List<Id> visitNewsletterIds,
        String recipientPhoneE164
    ) {
        if (visitId == null) {
            throw new AuraHandledException('Visit Id is required.');
        }
        if (visitNewsletterIds == null || visitNewsletterIds.isEmpty()) {
            throw new AuraHandledException('Select at least one newsletter.');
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
        if (visit.Account__c == null) {
            throw new AuraHandledException('Visit has no Account (doctor).');
        }

        // De-dupe while preserving order.
        List<Id> uniqueJunctionIds = new List<Id>();
        Set<Id> seen = new Set<Id>();
        for (Id junctionId : visitNewsletterIds) {
            if (junctionId != null && !seen.contains(junctionId)) {
                seen.add(junctionId);
                uniqueJunctionIds.add(junctionId);
            }
        }
        if (uniqueJunctionIds.size() > MAX_SELECTED) {
            throw new AuraHandledException(
                'Select at most ' + MAX_SELECTED + ' newsletters.'
            );
        }

        // Skip junctions already delivered so a re-click cannot message the doctor twice.
        List<Visit_NewsLetter__c> junctionRows = (List<Visit_NewsLetter__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id,
                       Visit__c,
                       Newsletter__c,
                       WhatsApp_Sent__c,
                       WhatsApp_Sent_Date__c,
                       WhatsApp_Recipient_Phone__c
                FROM Visit_NewsLetter__c
                WHERE Id IN :uniqueJunctionIds
                  AND Visit__c = :visitId
                  AND WhatsApp_Sent__c != true
            ]
        ).getRecords();
        Map<Id, Visit_NewsLetter__c> junctionsById = new Map<Id, Visit_NewsLetter__c>(junctionRows);

        if (junctionsById.isEmpty()) {
            throw new AuraHandledException(
                'The selected newsletters were already sent via WhatsApp.'
            );
        }
        if (junctionsById.size() != uniqueJunctionIds.size()) {
            throw new AuraHandledException(
                'One or more selected newsletters do not belong to this visit or were already sent via WhatsApp.'
            );
        }

        String accountMobile = normalizePhone(
            visit.Account__r != null ? visit.Account__r.Mobile__c : null
        );
        // Source recorded on the log: Account.Mobile__c when it matches, Manual otherwise.
        String source =
            (accountMobile != null && accountMobile == normalizedPhone)
                ? 'Account.Mobile__c'
                : 'Manual';

        SendBatchResult batch = new SendBatchResult();
        batch.sentCount = 0;
        batch.failedCount = 0;
        batch.items = new List<ItemResult>();
        batch.optIn = false;

        // Callout before any DML.
        WhatsAppMessagingService.SendResult apiResult =
            WhatsAppMessagingService.sendTemplateMessage(normalizedPhone);

        List<WhatsApp_Send_Log__c> logs = new List<WhatsApp_Send_Log__c>();
        List<Visit_NewsLetter__c> junctionsToUpdate = new List<Visit_NewsLetter__c>();

        if (apiResult.success) {
            for (Id junctionId : uniqueJunctionIds) {
                Visit_NewsLetter__c junction = junctionsById.get(junctionId);
                junction.WhatsApp_Sent__c = true;
                junction.WhatsApp_Sent_Date__c = System.now();
                junction.WhatsApp_Recipient_Phone__c = normalizedPhone;
                junctionsToUpdate.add(junction);
            }
        }

        // Persist send outcome first; opt-in is best-effort so a failed Account update
        // cannot drop junction stamps / logs after Meta already accepted the message.
        Map<Id, String> stampErrorsById = new Map<Id, String>();
        if (!junctionsToUpdate.isEmpty()) {
            List<Database.SaveResult> updateResults = Database.update(junctionsToUpdate, false);
            Integer i = 0;
            for (Database.SaveResult saveResult : updateResults) {
                Visit_NewsLetter__c junction = junctionsToUpdate[i++];
                if (!saveResult.isSuccess()) {
                    List<String> messages = new List<String>();
                    for (Database.Error err : saveResult.getErrors()) {
                        messages.add(err.getMessage());
                    }
                    stampErrorsById.put(junction.Id, String.join(messages, '; '));
                }
            }
        }

        for (Id junctionId : uniqueJunctionIds) {
            Visit_NewsLetter__c junction = junctionsById.get(junctionId);
            ItemResult item = new ItemResult();
            item.visitNewsletterId = junctionId;
            item.metaMessageId = apiResult.metaMessageId;

            String stampError = stampErrorsById.get(junctionId);
            if (apiResult.success && stampError == null) {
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
                        apiResult.metaMessageId
                    )
                );
            } else {
                item.success = false;
                item.errorMessage = apiResult.success
                    ? 'Meta accepted the message but the junction stamp failed: ' + stampError
                    : apiResult.errorMessage;
                batch.failedCount++;
                logs.add(
                    buildLog(
                        visit,
                        junction,
                        normalizedPhone,
                        source,
                        'Failed',
                        item.errorMessage,
                        apiResult.metaMessageId
                    )
                );
            }
            batch.items.add(item);
        }

        if (!logs.isEmpty()) {
            // Best-effort audit trail; a log failure must not fail the send.
            Database.insert(logs, false);
        }
        if (batch.sentCount > 0) {
            tryMarkOptIn(visit.Account__c, visit.Account__r);
            batch.optIn = true;
        }
        return batch;
    }

    /** Best-effort; never throws after a successful Meta send. */
    private static void tryMarkOptIn(Id accountId, Account accountRow) {
        if (accountId == null) {
            return;
        }
        if (accountRow != null && accountRow.WhatsApp_Opt_In__c == true) {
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

    /** CRUD/FLS guard for the mutating send path; fail fast before any callout. */
    private static void enforceSendPermissions() {
        if (!Schema.sObjectType.Visit_NewsLetter__c.isUpdateable()
            || !Schema.sObjectType.Visit_NewsLetter__c.fields.WhatsApp_Sent__c.isUpdateable()
            || !Schema.sObjectType.WhatsApp_Send_Log__c.isCreateable()) {
            throw new AuraHandledException(
                'You do not have permission to send or record WhatsApp newsletter notifications.'
            );
        }
    }

    private static List<SendStatusItem> loadSendStatuses(Id visitId) {
        List<SendStatusItem> statuses = new List<SendStatusItem>();
        List<Visit_NewsLetter__c> rows = (List<Visit_NewsLetter__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, WhatsApp_Sent__c, WhatsApp_Sent_Date__c, WhatsApp_Recipient_Phone__c
                FROM Visit_NewsLetter__c
                WHERE Visit__c = :visitId
            ]
        ).getRecords();
        for (Visit_NewsLetter__c row : rows) {
            SendStatusItem item = new SendStatusItem();
            item.visitNewsletterId = row.Id;
            item.whatsAppSent = row.WhatsApp_Sent__c == true;
            item.whatsAppSentDate = row.WhatsApp_Sent_Date__c;
            item.whatsAppRecipientPhone = row.WhatsApp_Recipient_Phone__c;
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
        String metaMessageId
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
        return logRow;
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
}