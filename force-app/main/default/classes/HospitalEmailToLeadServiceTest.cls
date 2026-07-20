@IsTest
public class HospitalEmailToLeadServiceTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    @IsTest
    static void testHandleInboundEmail() {
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.subject = 'Mohamed ElGindy';
        email.fromAddress = 'mohamed.elgindy@hospital.com';
        email.plainTextBody = 'need to contact';

        Messaging.InboundEnvelope env = new Messaging.InboundEnvelope();
        env.fromAddress = 'mohamed.elgindy@hospital.com';

        Test.startTest();
        HospitalEmailToLeadService handler = new HospitalEmailToLeadService();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(email, env);

        Test.stopTest();
      
    }
}