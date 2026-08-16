/**
 * Cequens WhatsApp Business API callout layer (template notify).
 * Endpoint: https://apis.cequens.com/conversation/wab/v1/messages/
 * Auth:     Bearer token from WhatsApp_Config__mdt, looked up by User_Company__c.
 * Config:   One WhatsApp_Config__mdt record per company — set Is_Active, Access_Token,
 *           Template_Name, Template_Language, User_Company__c (e.g. 'Al Mokhtabar').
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

    /** Last request body captured for test assertions. */
    @TestVisible
    private static String lastRequestBody;

    private static final String NC_ENDPOINT = 'callout:Cequens_WhatsApp/conversation/wab/v1/messages/';

    public static Boolean isConfigured(String company) {
        return isConfiguredWith(getConfigForCompany(company));
    }

    public static String configurationGapMessage(String company) {
        return gapMessage(getConfigForCompany(company), company);
    }

    /**
     * Send one Cequens template message to a recipient.
     * @param recipientPhoneE164  E.164 phone string, e.g. "+201272782195"
     * @param documentUrl         Public URL for the DOCUMENT header component (required by
     *                            templates that have a document header, e.g. mk_newsletter_share).
     *                            Pass null/blank for templates with no header or a text header.
     * @param documentFilename    Filename shown in WhatsApp (e.g. "Newsletter Q3.pdf").
     *                            Ignored when documentUrl is blank.
     * @param company             User.Company__c of the sending rep — selects the correct CMDT row.
     */
    public static SendResult sendTemplateMessage(
        String recipientPhoneE164,
        String documentUrl,
        String documentFilename,
        String company
    ) {
        SendResult result = new SendResult();
        result.success = false;

        WhatsApp_Config__mdt config = getConfigForCompany(company);
        if (!isConfiguredWith(config)) {
            result.errorMessage = gapMessage(config, company);
            return result;
        }
        if (String.isBlank(recipientPhoneE164)) {
            result.errorMessage = 'Recipient phone is required.';
            return result;
        }

        Map<String, Object> body = buildCequensPayload(
            recipientPhoneE164,
            config.Template_Name__c,
            config.Template_Language__c,
            documentUrl,
            documentFilename
        );
        String serialized = JSON.serialize(body);
        lastRequestBody = serialized;

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NC_ENDPOINT);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('accept', 'application/json');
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
                result.errorMessage = extractErrorMessage(responseBody, res.getStatus());
            }
        } catch (Exception e) {
            result.errorMessage = e.getMessage();
        }
        return result;
    }

    /**
     * Cequens WAB template payload.
     * Includes a DOCUMENT header component when documentUrl is provided (required by
     * templates like mk_newsletter_share that have a document header).
     */
    @TestVisible
    private static Map<String, Object> buildCequensPayload(
        String recipientPhoneE164,
        String templateName,
        String templateLanguage,
        String documentUrl,
        String documentFilename
    ) {
        List<Object> components = new List<Object>();
        if (String.isNotBlank(documentUrl)) {
            Map<String, Object> docParam = new Map<String, Object>{
                'type'     => 'document',
                'document' => new Map<String, Object>{
                    'link'     => documentUrl,
                    'filename' => String.isNotBlank(documentFilename) ? documentFilename : 'newsletter.pdf'
                }
            };
            components.add(new Map<String, Object>{
                'type'       => 'header',
                'parameters' => new List<Object>{ docParam }
            });
        }

        return new Map<String, Object>{
            'type'           => 'template',
            'to'             => digitsOnly(recipientPhoneE164),
            'recipient_type' => 'individual',
            'template'       => new Map<String, Object>{
                'name'       => templateName,
                'language'   => new Map<String, Object>{
                    'policy' => 'deterministic',
                    'code'   => String.isNotBlank(templateLanguage) ? templateLanguage : 'en_US'
                },
                'components' => components
            },
            'isTemplateWithFlow' => false
        };
    }

    private static Boolean isConfiguredWith(WhatsApp_Config__mdt config) {
        return config != null
            && config.Is_Active__c == true
            && String.isNotBlank(config.Access_Token__c)
            && String.isNotBlank(config.Template_Name__c)
            && String.isNotBlank(config.Template_Language__c);
    }

    private static String gapMessage(WhatsApp_Config__mdt config, String company) {
        if (config == null) {
            String label = String.isNotBlank(company) ? company : 'this company';
            return 'WhatsApp is not configured for ' + label
                + '. Create a WhatsApp_Config__mdt record with User Company = \'' + label + '\'.';
        }
        List<String> gaps = new List<String>();
        if (config.Is_Active__c != true)                 { gaps.add('Is Active = true'); }
        if (String.isBlank(config.Access_Token__c))      { gaps.add('Access Token'); }
        if (String.isBlank(config.Template_Name__c))     { gaps.add('Template Name'); }
        if (String.isBlank(config.Template_Language__c)) { gaps.add('Template Language'); }
        return gaps.isEmpty() ? null : 'WhatsApp setup incomplete. Provide: ' + String.join(gaps, ', ') + '.';
    }

    private static String digitsOnly(String phoneE164) {
        if (String.isBlank(phoneE164)) { return phoneE164; }
        return phoneE164.replaceAll('[^0-9]', '');
    }

    private static String extractMessageId(String responseBody) {
        if (String.isBlank(responseBody)) { return null; }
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
                // Meta-style: {"error":{"message":"..."}}
                Object errObj = root.get('error');
                if (errObj instanceof Map<String, Object>) {
                    Object message = ((Map<String, Object>) errObj).get('message');
                    if (message != null) { return String.valueOf(message); }
                }
                // Cequens-style: {"errors":[{"message":"...","details":"..."}]}
                Object errorsObj = root.get('errors');
                if (errorsObj instanceof List<Object>) {
                    List<Object> errors = (List<Object>) errorsObj;
                    if (!errors.isEmpty() && errors[0] instanceof Map<String, Object>) {
                        Map<String, Object> first = (Map<String, Object>) errors[0];
                        Object message = first.get('message');
                        Object details = first.get('details');
                        if (message != null && details != null) {
                            return String.valueOf(message) + ' — ' + String.valueOf(details);
                        }
                        if (message != null) {
                            return String.valueOf(message);
                        }
                    }
                }
            } catch (Exception e) {
                // fall through
            }
            return responseBody.length() > 500 ? responseBody.substring(0, 500) : responseBody;
        }
        return 'WhatsApp API error: ' + httpStatus;
    }

    /**
     * User.Company__c 'IDH' has no WhatsApp_Config__mdt row — use Al Mokhtabar.
     */
    @TestVisible
    public static String resolveCompanyForConfig(String company) {
        if (company != null && company.trim().equalsIgnoreCase('IDH')) {
            return 'Al Mokhtabar';
        }
        return company;
    }

    /**
     * Load the active CMDT config for the given User.Company__c value.
     * Returns null when no active record exists for that company.
     * ponytail: SOQL (not getInstance) because lookup is by User_Company__c, not DeveloperName.
     *           ORDER BY DeveloperName keeps the result deterministic if duplicates exist.
     */
    private static WhatsApp_Config__mdt getConfigForCompany(String company) {
        if (Test.isRunningTest() && testConfigOverride != null) {
            return testConfigOverride;
        }
        String configCompany = resolveCompanyForConfig(company);
        List<WhatsApp_Config__mdt> rows = [
            SELECT Is_Active__c,
                   Phone_Number_Id__c,
                   Access_Token__c,
                   Template_Name__c,
                   Template_Language__c,
                   Api_Version__c,
                   User_Company__c
            FROM WhatsApp_Config__mdt
            WHERE User_Company__c = :configCompany
            ORDER BY DeveloperName ASC
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }
}