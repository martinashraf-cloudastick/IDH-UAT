/**
 * @description Batch class to recalculate account sharing based on Assigned_User__c records.
 * This class should be scheduled or run manually after significant changes to accounts,
 * users, or assigned user records to ensure sharing rules are up-to-date.
 */
public without sharing class AccountSharingRecalculationBatch implements Database.Batchable<sObject>, Database.Stateful {

    private Id targetUserId;

    /**
     * @description Accumulates parent Account Ids that receive shares via
     * 'Head Client Relationship' assigned users across execute() chunks.
     * Passed to OrphanedAccountShareCleanupBatch in finish() so it can
     * exclude them from deletion. Persisted across chunks via Database.Stateful.
     */
    private Set<Id> parentAccountIdsWithShares = new Set<Id>();

    /**
     * @description Tracks the Account Ids touched by a user-scoped recalculation so
     * orphan cleanup can remain scoped instead of running across the full org.
     */
    private Set<Id> scopedAccountIds = new Set<Id>();

    /**
     * @description Creates a full-org account sharing recalculation batch.
     */
    public AccountSharingRecalculationBatch() {
    }

    /**
     * @description Creates a user-scoped account sharing recalculation batch.
     * @param targetUserId The Assigned_User__c.User__c value whose related accounts
     * should be recalculated.
     */
    public AccountSharingRecalculationBatch(Id targetUserId) {
        this.targetUserId = targetUserId;
    }

    /**
     * @description Gathers all accounts that have at least one active Assigned_User__c
     * record. Accounts with residual manual shares but no active assigned users are
     * handled by OrphanedAccountShareCleanupBatch, which is chained from finish().
     * @param bc The batch context.
     * @return A QueryLocator for Account records with active assigned users.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('AccountSharingRecalculationBatch.start BEGIN');
        if (targetUserId != null) {
            return Database.getQueryLocator([
                SELECT Id, ParentId,
                    (SELECT Id, User__c, Type__c, Account__c, Account__r.ParentId, Account__r.Parent.Parentid FROM Assigned_Users__r WHERE Status__c != 'Inactive' AND User__r.IsActive = true)
                FROM Account
                WHERE Id IN (SELECT Account__c FROM Assigned_User__c WHERE User__c = :targetUserId)
            ]);
        }

        return Database.getQueryLocator([
            SELECT Id, ParentId,
                (SELECT Id, User__c, Type__c, Account__c, Account__r.ParentId, Account__r.Parent.Parentid FROM Assigned_Users__r WHERE Status__c != 'Inactive' AND User__r.IsActive = true)
            FROM Account
            WHERE Id IN (SELECT Account__c FROM Assigned_User__c WHERE Status__c != 'Inactive' AND User__r.IsActive = true)
        ]);
    }
    
    /**
     * @description Processes a chunk of Account records to recalculate sharing.
     * Deletes existing manual shares for each account then recreates them based
     * on the logic in AssignedUserHelperclass.
     * @param bc The batch context.
     * @param scope A list of Account records to process.
     */
    public void execute(Database.BatchableContext bc, List<Account> scope) {
        System.debug('AccountSharingRecalculationBatch.execute START - scope size: ' + scope.size());
        if (scope.isEmpty()) {
            return;
        }

        Set<Id> scopeAccountIds = new Set<Id>();
        if (targetUserId != null) {
            for (Account acc : scope) {
                scopedAccountIds.add(acc.Id);
                scopeAccountIds.add(acc.Id);
                if (acc.ParentId != null) {
                    scopedAccountIds.add(acc.ParentId);
                }
            }
        } else {
            for (Account acc : scope) {
                scopeAccountIds.add(acc.Id);
            }
        }

        // Collect all Assigned_User__c records across every account in this batch chunk
        // so we can delete and re-share in exactly 2 DML statements regardless of batch size.
        List<Assigned_User__c> allAssignedUsers = new List<Assigned_User__c>();
        for (Account acc : scope) {
            if (acc.Assigned_Users__r != null) {
                allAssignedUsers.addAll(acc.Assigned_Users__r);
            }
        }

        List<Assigned_User_Visits__c> visitAssignments = [
            SELECT User__c, Account__c, Status__c, Account__r.AccountType__c
            FROM Assigned_User_Visits__c
            WHERE Account__c IN :scopeAccountIds
            AND Status__c = 'Active'
            AND User__c != NULL
            AND User__r.IsActive = TRUE
        ];

        if (allAssignedUsers.isEmpty() && visitAssignments.isEmpty()) {
            return;
        }

        // Track parent accounts that will receive shares via 'Head Client Relationship'
        // so the chained orphan cleanup batch can exclude them from deletion.
        for (Assigned_User__c au : allAssignedUsers) {
            if (au.Type__c == 'Head Client Relationship' && au.Account__r.ParentId != null) {
                parentAccountIdsWithShares.add(au.Account__r.ParentId);
            }
        }

        AssignedUserHelperclass.deleteManualAccountSharesForAccountIds(scopeAccountIds);
        if (!allAssignedUsers.isEmpty()) {
            AssignedUserHelperclass.giveAccess(allAssignedUsers);
        }
        if (!visitAssignments.isEmpty()) {
            AssignedUserHelperclass.giveAccountAccessFromVisitAssignments(visitAssignments);
        }
    }
    
    /**
     * @description Executes after all batches are complete. Chains
     * OrphanedAccountShareCleanupBatch to purge residual manual shares on accounts
     * that no longer have any active Assigned_User__c records.
     * @param bc The batch context.
     */
    public void finish(Database.BatchableContext bc) {
        System.debug('AccountSharingRecalculationBatch.finish - chaining OrphanedAccountShareCleanupBatch, excluding '
            + parentAccountIdsWithShares.size() + ' parent accounts');
        if (targetUserId == null) {
            Database.executeBatch(new OrphanedAccountShareCleanupBatch(parentAccountIdsWithShares), 200);
        } else {
            Database.executeBatch(new OrphanedAccountShareCleanupBatch(parentAccountIdsWithShares, scopedAccountIds), 200);
        }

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