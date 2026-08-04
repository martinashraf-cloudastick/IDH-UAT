/**
 * Meta WhatsApp Cloud API callout layer (template notify).
 * Activate via WhatsApp_Config__mdt.Default after Phone Number Id, Access Token,
 * Template Name and Template Language are set in the org.
 */
public with sharing class WhatsAppMessagingService {
    public class SendResult {
        public Boolean success;
        public String metaMessageId;
        public String errorMessage;
        public Integer statusCode;
    }

    @TestVisible
    private static WhatsApp_Config__mdt testConfigOverride;

    @TestVisible
    private static Boolean skipCalloutInTest = false;

    /** Last request body — tests assert type=template and no components/body. */
    @TestVisible
    private static String lastRequestBody;

    public static Boolean isConfigured() {
        WhatsApp_Config__mdt config = getConfig();
        return config != null
            && config.Is_Active__c == true
            && String.isNotBlank(config.Phone_Number_Id__c)
            && String.isNotBlank(config.Access_Token__c)
            && String.isNotBlank(config.Template_Name__c)
            && String.isNotBlank(config.Template_Language__c);
    }

    public static String configurationGapMessage() {
        WhatsApp_Config__mdt config = getConfig();
        if (config == null) {
            return 'WhatsApp is not configured. Create WhatsApp Config custom metadata record Default.';
        }
        List<String> gaps = new List<String>();
        if (config.Is_Active__c != true) {
            gaps.add('Is Active = true');
        }
        if (String.isBlank(config.Phone_Number_Id__c)) {
            gaps.add('Phone Number Id');
        }
        if (String.isBlank(config.Access_Token__c)) {
            gaps.add('Access Token');
        }
        if (String.isBlank(config.Template_Name__c)) {
            gaps.add('Template Name');
        }
        if (String.isBlank(config.Template_Language__c)) {
            gaps.add('Template Language');
        }
        if (gaps.isEmpty()) {
            return null;
        }
        return 'WhatsApp Meta setup incomplete. Provide: ' + String.join(gaps, ', ') + '.';
    }

    public static SendResult sendTemplateMessage(String recipientPhoneE164) {
        SendResult result = new SendResult();
        result.success = false;

        if (!isConfigured()) {
            result.errorMessage = configurationGapMessage();
            return result;
        }
        if (String.isBlank(recipientPhoneE164)) {
            result.errorMessage = 'Recipient phone is required.';
            return result;
        }

        if (Test.isRunningTest() && skipCalloutInTest) {
            result.success = true;
            result.metaMessageId = 'test-message-id';
            result.statusCode = 200;
            lastRequestBody = JSON.serialize(buildTemplatePayload(recipientPhoneE164, 'test', 'en'));
            return result;
        }

        WhatsApp_Config__mdt config = getConfig();
        String apiVersion = String.isNotBlank(config.Api_Version__c) ? config.Api_Version__c : 'v21.0';
        String endpoint =
            'https://graph.facebook.com/'
            + apiVersion
            + '/'
            + config.Phone_Number_Id__c.trim()
            + '/messages';

        Map<String, Object> body = buildTemplatePayload(
            recipientPhoneE164,
            config.Template_Name__c,
            config.Template_Language__c
        );
        String serialized = JSON.serialize(body);
        lastRequestBody = serialized;

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', 'Bearer ' + config.Access_Token__c.trim());
        req.setTimeout(20000);
        req.setBody(serialized);

        try {
            HttpResponse res = new Http().send(req);
            result.statusCode = res.getStatusCode();
            String responseBody = res.getBody();
            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                result.success = true;
                result.metaMessageId = extractMessageId(responseBody);
            } else {
                result.errorMessage = enrichMetaError(
                    extractErrorMessage(responseBody, res.getStatus())
                );
            }
        } catch (Exception e) {
            result.errorMessage = e.getMessage();
        }
        return result;
    }

    /** Clarify common Meta template-send errors. */
    private static String enrichMetaError(String message) {
        if (String.isBlank(message)) {
            return message;
        }
        String lower = message.toLowerCase();
        if (
            lower.contains('131030')
            || lower.contains('132000')
            || lower.contains('132001')
            || lower.contains('template')
        ) {
            return message
                + ' Verify the Meta template is APPROVED and Template_Name__c / Template_Language__c '
                + 'match exactly; template approval can take time.';
        }
        return message;
    }

    @TestVisible
    private static Map<String, Object> buildTemplatePayload(
        String recipientPhoneE164,
        String templateName,
        String templateLanguage
    ) {
        return new Map<String, Object>{
            'messaging_product' => 'whatsapp',
            'recipient_type' => 'individual',
            'to' => digitsOnly(recipientPhoneE164),
            'type' => 'template',
            'template' => new Map<String, Object>{
                'name' => templateName,
                'language' => new Map<String, Object>{
                    'code' => String.isNotBlank(templateLanguage) ? templateLanguage : 'en'
                }
            }
        };
    }

    private static String digitsOnly(String phoneE164) {
        if (String.isBlank(phoneE164)) {
            return phoneE164;
        }
        return phoneE164.replaceAll('[^0-9]', '');
    }

    private static String extractMessageId(String responseBody) {
        if (String.isBlank(responseBody)) {
            return null;
        }
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(responseBody);
            Object messagesObj = root.get('messages');
            if (messagesObj instanceof List<Object>) {
                List<Object> messages = (List<Object>) messagesObj;
                if (!messages.isEmpty() && messages[0] instanceof Map<String, Object>) {
                    return (String) ((Map<String, Object>) messages[0]).get('id');
                }
            }
        } catch (Exception e) {
            return null;
        }
        return null;
    }

    private static String extractErrorMessage(String responseBody, String httpStatus) {
        if (String.isNotBlank(responseBody)) {
            try {
                Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(responseBody);
                Object errObj = root.get('error');
                if (errObj instanceof Map<String, Object>) {
                    Map<String, Object> err = (Map<String, Object>) errObj;
                    Object message = err.get('message');
                    if (message != null) {
                        return String.valueOf(message);
                    }
                }
            } catch (Exception e) {
                // fall through
            }
            return responseBody.length() > 500 ? responseBody.substring(0, 500) : responseBody;
        }
        return 'WhatsApp API error: ' + httpStatus;
    }

    private static WhatsApp_Config__mdt getConfig() {
        if (Test.isRunningTest() && testConfigOverride != null) {
            return testConfigOverride;
        }
        List<WhatsApp_Config__mdt> rows = [
            SELECT Is_Active__c,
                   Phone_Number_Id__c,
                   Access_Token__c,
                   Template_Name__c,
                   Template_Language__c,
                   Api_Version__c
            FROM WhatsApp_Config__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }
}