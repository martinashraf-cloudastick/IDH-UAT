/**
 * @description Batch class to recalculate account sharing based on Assigned_User__c records.
 * This class should be scheduled or run manually after significant changes to accounts,
 * users, or assigned user records to ensure sharing rules are up-to-date.
 */
public without sharing class VisitSharingRecalculationbatch implements Database.Batchable<sObject> {

    private Id targetUserId;

    /**
     * @description Creates a full-org visit sharing recalculation batch.
     */
    public VisitSharingRecalculationbatch() {
    }

    /**
     * @description Creates a user-scoped visit sharing recalculation batch.
     * Visit sharing is calculated from Visit__c.OwnerId in VisitHelperClass.
     * @param targetUserId The Visit__c owner whose visits should be recalculated.
     */
    public VisitSharingRecalculationbatch(Id targetUserId) {
        this.targetUserId = targetUserId;
    }

    /**
     * @description Gathers all Assigned_User__c records to be processed.
     * @param bc The batch context.
     * @return A QueryLocator for all Assigned_User__c records.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        DateTime lookbackStart = VisitHelperClass.bulkVisitSharingLookbackStart();
        if (targetUserId != null) {
            return Database.getQueryLocator([
                SELECT Account__c, Assigned_To__c, Assigned_To__r.ManagerId, OwnerId, Account__r.AccountType__c
                FROM Visit__c
                WHERE OwnerId = :targetUserId
                AND Visit_Date__c >= :lookbackStart
            ]);
        }

        return Database.getQueryLocator([
            SELECT Account__c, Assigned_To__c, Assigned_To__r.ManagerId, OwnerId, Account__r.AccountType__c
            FROM Visit__c
            WHERE Visit_Date__c >= :lookbackStart
        ]);
    }
    
    /**
     * @description Processes a chunk of Visit__c records to recalculate sharing.
     * It first deletes existing manual shares for the related accounts and then
     * re-creates them based on the logic in VisitHelperclass.
     * @param bc The batch context.
     * @param scope A list of Visit__cVisit__c records to process.
     */
    public void execute(Database.BatchableContext bc, List<Visit__c> scope) {
        if (scope.isEmpty()) {
            return;
        }
        
        VisitHelperClass.deleteManualVisitShares(scope);
        VisitHelperClass.giveVisitAccess(scope);
        VisitHelperClass.giveGeofenceBypassManagerVisitAccess(scope, null);
    }
    
    /**
     * @description Executes after all batches are complete. Sends a summary email.
     * @param bc The batch context.
     */
    public void finish(Database.BatchableContext bc) {
        // Optional: Send a completion email to the administrator.
        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedBy.Email
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];
        
        String subject = 'Account Sharing Recalculation Batch Completed: ' + job.Status;
        String body = 'The batch job to recalculate account sharing has completed.<br/><br/>' +
            'Total records processed: ' + job.TotalJobItems + '<br/>' +
            'Records with errors: ' + job.NumberOfErrors + '<br/><br/>' +
            'This is an automated notification.';
        
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new String[] { job.CreatedBy.Email });
        mail.setSubject(subject);
        mail.setHtmlBody(body);
        //Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
    }
}