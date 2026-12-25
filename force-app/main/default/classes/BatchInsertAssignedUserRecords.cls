global class BatchInsertAssignedUserRecords implements Database.Batchable<Assigned_User__c> {
    private List<Assigned_User__c> recordsToInsert;
    private Id userId;
    private Integer totalRecords;
    private Integer successfulRecords = 0;
    private List<String> errors = new List<String>();
    private static Map<String,Assigned_User__c> UniqueKeyMap = new Map<String,Assigned_User__c>();
    // No longer used for finish email, but can be kept for debugging if needed
    // Pass the records to insert via the constructor
    global BatchInsertAssignedUserRecords(List<Assigned_User__c> recordsToInsert) {
        this.recordsToInsert = recordsToInsert;
        this.userId = UserInfo.getUserId();
        this.totalRecords = recordsToInsert.size();
    }
    
    global Iterable<Assigned_User__c> start(Database.BatchableContext bc) {
        // Return the list as an iterable for batching
        return recordsToInsert;
    }
    
    global void execute(Database.BatchableContext bc, List<Assigned_User__c> scope) {
        // Collect Account Ids for the current batch
        
        Set<Id> accountIds = new Set<Id>();
        for (Assigned_User__c rec : scope) {
            if (rec.Account__c != null) {
                accountIds.add(rec.Account__c);
                rec.Status__c = 'Active';
            }
        }
        List<Assigned_User__c> validScope = new List<Assigned_User__c>();
        List<String> batchErrors = AssignedUserAssignmentValidator.validateBatchScope(scope, validScope);
        for (String err : batchErrors) {
            errors.add(err);
        }
        if (validScope.isEmpty()) {
            return;
        }
        for (Assigned_User__c rec : validScope) {
            if (rec.Account__c != null && String.isNotBlank(rec.TF_uniqueKey__c)) {
                uniqueKeymap.put(rec.TF_uniqueKey__c, rec);
            }
        }
        deleteAssignedUsersWithNoTotal_Revenue(new List<Id>(accountIds));
        upsert validScope TF_UniqueKey__c;
        successfulRecords += validScope.size();
        
    }
    
    global void finish(Database.BatchableContext bc) {
        // Send email notification to the user who started the batch
        sendCompletionEmail(bc);
    }
    
    private static void deleteAssignedUsersWithNoTotal_Revenue(List<id> accountsIds){
        system.debug('uniqueKeymap in method deleteAssignedUsersWithNoTotal_Revenue>> '+uniqueKeymap);
        if (accountsIds == null || accountsIds.isEmpty()) {
            return;
        }
        List<Assigned_User__c> assignedUsers = [SELECT Id, Status__c, Total_Revenue_Calculated__c,TF_UniqueKey__c FROM Assigned_User__c WHERE Account__c IN :accountsIds];
        List<Assigned_User__c> usersToDelete = new List<Assigned_User__c>();
        List<Assigned_User__c> usersToUpdate = new List<Assigned_User__c>();
        
        for (Assigned_User__c user : assignedUsers) {
            if ((user.Total_Revenue_Calculated__c == null || user.Total_Revenue_Calculated__c <= 0)&& uniqueKeyMap.get(user.TF_uniqueKey__c)==null ) {
                usersToDelete.add(user);
            }else if(uniqueKeyMap.get(user.TF_uniqueKey__c)!=null){
                user.Status__c = 'Active';
                usersToUpdate.add(user);
            }
            else {
                user.Status__c = 'Inactive';
                usersToUpdate.add(user);
            }
        }
        if (!usersToDelete.isEmpty()) {
            delete usersToDelete;
        }
        if (!usersToUpdate.isEmpty()) {
            update usersToUpdate;
        }
    }
    
    private void sendCompletionEmail(Database.BatchableContext bc) {
        try {
            AsyncApexJob job = [SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedDate, CompletedDate 
                               FROM AsyncApexJob WHERE Id = :bc.getJobId()];
            
            User currentUser = [SELECT Id, Email, Name FROM User WHERE Id = :userId LIMIT 1];
            
            String subject;
            String body;
            Boolean hasErrors = job.Status != 'Completed' || job.NumberOfErrors > 0;
            if (!hasErrors) {
                subject = '✅ CSV Import Completed Successfully!';
                body = 'Dear ' + currentUser.Name + ',\n\n';
                body += '🎉 Your CSV import has completed successfully!\n\n';
                body += '📊 Summary:\n';
                body += '• Total records processed: ' + totalRecords + '\n';
                body += '• Successfully inserted: ' + successfulRecords + '\n';
                body += '• Job started: ' + job.CreatedDate + '\n';
                body += '• Job completed: ' + job.CompletedDate + '\n\n';
                body += 'Best regards,\nSalesforce System 😎';
            } else {
                subject = '❌ CSV Import Failed or Completed with Errors';
                body = 'Dear ' + currentUser.Name + ',\n\n';
                body += '⛔ Your CSV import has completed with errors or failed.\n\n';
                body += '📊 Summary:\n';
                body += '• Total records to process: ' + totalRecords + '\n';
                body += '• Successfully inserted: ' + successfulRecords + '\n';
                body += '• Job status: ' + job.Status + '\n';
                body += '• Number of failed batch scopes: ' + job.NumberOfErrors + '\n';
                body += '• Job started: ' + job.CreatedDate + '\n';
                if (job.CompletedDate != null) {
                    body += '• Job completed: ' + job.CompletedDate + '\n';
                }
                body += '\nPlease review your data and try again.\n\n';
                body += 'Best regards,\nSalesforce System ';
            }
            
            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new String[] { currentUser.Email });
            mail.setSubject(subject);
            mail.setPlainTextBody(body);
            mail.setSaveAsActivity(false);
            
            Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
            
        } catch (Exception e) {
            System.debug('Error sending completion email: ' + e.getMessage());
        }
    }
}