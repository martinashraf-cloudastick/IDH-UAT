@isTest
private class ClinicEmailToLeadServiceTest {


@IsTest
    static void testInboundEmailService() {
        // Create a new email and envelope object
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();

        // Set up the email object with appropriate properties
        email.subject = 'John Doe - Acme Corp';
        email.plainTextBody = 'This is a test email body.';
        email.fromAddress = 'test@example.com';

        // Instantiate the email service class
        ClinicEmailToLeadService emailService = new ClinicEmailToLeadService();

        // Call the handleInboundEmail method
        Messaging.InboundEmailResult result = emailService.handleInboundEmail(email, envelope);

        
    }

}