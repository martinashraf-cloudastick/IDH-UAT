global class ClinicEmailToLeadService implements Messaging.InboundEmailHandler {
    global Messaging.InboundEmailResult handleInboundEmail(Messaging.InboundEmail email, Messaging.InboundEnvelope envelope) {
        // Result to return
        Messaging.InboundEmailResult result = new Messaging.InboundEmailResult();

        try {
            // Parse email subject and body for lead information
            // Subject fromatted as [FirstName LastName - Company]
            String subject = email.subject;
            //List<String> splittedStrList = subject.split(' - ');
            List<String> splittedStrList = subject.split(' ');
            //List<String> splitNameStrList = splittedStrList[0].split(' '); //Split firstname and lastname by space
            
            String body = email.plainTextBody;

            // Create a new Lead record
            Lead newLead = new Lead();
            newLead.FirstName = splittedStrList[0] != null ? splittedStrList[0] : 'Unknown'; // Example: use subject as LastName
            newLead.LastName = splittedStrList[1] != null ? splittedStrList[1] : 'Unknown'; // Example: use subject as LastName
            newLead.Company = splittedStrList[1] != null ? splittedStrList[1] : 'Unknown'; //'Unknown'; // Default value (required field)
            //newLead.Company = 'N/A';
            newLead.Description = body;
            newLead.LeadSource = 'Email to Lead';
            newLead.Lead_Type__c = 'Clinic Lead';
            
            
            // Additional parsing logic for other fields, if needed
            // Example: Parse for Email
            if (email.fromAddress != null) {
                newLead.Email = email.fromAddress;
            }

            //Fetching the assignment rules on lead
            AssignmentRule AR = new AssignmentRule();
            AR = [select id from AssignmentRule where SobjectType = 'Lead' and Active = true limit 1];
            
            //Creating the DMLOptions for "Assign using active assignment rules" checkbox
            Database.DMLOptions dmlOpts = new Database.DMLOptions();
            dmlOpts.assignmentRuleHeader.assignmentRuleId= AR.id;
            
            //Setting the DMLOption on Case instance
            newLead.setOptions(dmlOpts);
            
  
            // Insert Lead
            insert newLead;
            

            // Log success
            System.debug('Lead created successfully: ' + newLead.Id);

            // Set the email service to be successful
            result.success = true;

        } catch (Exception ex) {
            // Log the error
            System.debug('Error creating Lead: ' + ex.getMessage());
            result.success = false;
        }

        return result;
    }
    
}