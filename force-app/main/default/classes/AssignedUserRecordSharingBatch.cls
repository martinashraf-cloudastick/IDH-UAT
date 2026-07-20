/**
 * @description Batch to recalculate manual shares on Assigned_User__c records.
 * Mirrors AccountSharingRecalculationBatch: delete existing manual shares first,
 * then rebuild via AssignedUserHelperclass.giveAssignedUserAccess so that grantee
 * selection (assigned user + manager chain) stays in sync with Account sharing.
 */
public without sharing class AssignedUserRecordSharingBatch implements Database.Batchable<sObject> {

    private Id targetUserId;

    /**
     * @description Creates a full-org Assigned_User__c sharing recalculation batch.
     */
    public AssignedUserRecordSharingBatch() {
    }

    /**
     * @description Creates a user-scoped Assigned_User__c sharing recalculation batch.
     * @param targetUserId The Assigned_User__c.User__c value to recalculate.
     */
    public AssignedUserRecordSharingBatch(Id targetUserId) {
        this.targetUserId = targetUserId;
    }
    
    public Database.QueryLocator start(Database.BatchableContext bc) {
        if (targetUserId != null) {
            return Database.getQueryLocator([
                SELECT Id,
                       User__c,
                       Account__c,
                       Account__r.AccountType__c
                FROM Assigned_User__c
                WHERE User__c = :targetUserId
                  AND Status__c = 'Active'
                  AND User__r.IsActive = true
            ]);
        }

        return Database.getQueryLocator([
            SELECT Id,
                   User__c,
                   Account__c,
                   Account__r.AccountType__c
            FROM Assigned_User__c
            WHERE User__c != null
              AND Status__c = 'Active'
              AND User__r.IsActive = true
            //   and id = 'a1rFV00000IwdXUYAZ'
        ]);
    }
    
    public void execute(Database.BatchableContext bc, List<Assigned_User__c> scope) {
        if (scope.isEmpty()) return;
        
        AssignedUserHelperclass.deleteManualAssignedUserShares(scope);
        AssignedUserHelperclass.giveAssignedUserAccess(scope);
    }
    
    public void finish(Database.BatchableContext bc) {
        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedBy.Email
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];
        
        String subject = 'Assigned_User__c Sharing Recalculation Batch: ' + job.Status;
        String body = 'Completed recalculation of manual shares for Assigned_User__c records.<br/><br/>' +
            'Total records processed: ' + job.TotalJobItems + '<br/>' +
            'Records with errors: ' + job.NumberOfErrors + '<br/><br/>' +
            'This is an automated notification.';
        
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new String[] { job.CreatedBy.Email });
        mail.setSubject(subject);
        mail.setHtmlBody(body);
        System.debug('Batch job finished. Status: ' + job.Status + ', Total: ' + job.TotalJobItems + ', Errors: ' + job.NumberOfErrors);
        // Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
    }
}