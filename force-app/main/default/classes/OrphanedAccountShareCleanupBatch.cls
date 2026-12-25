/**
 * @description Batch class to delete residual manual AccountShare records for accounts
 * that no longer have any active Assigned_User__c or Assigned_User_Visits__c records.
 * Chained automatically from
 * AccountSharingRecalculationBatch.finish() so the full recalculation covers both
 * active-user accounts (delete + recreate) and orphaned accounts (delete only).
 *
 * Uses a query-locator-based approach so it scales to any number of AccountShare rows
 * without hitting the 50,000-row in-memory governor limit.
 */
public without sharing class OrphanedAccountShareCleanupBatch implements Database.Batchable<sObject> {

    /**
     * @description Parent Account Ids that received shares via 'Head Client Relationship'
     * assigned users in Batch 1. These must be excluded from deletion.
     */
    private Set<Id> parentAccountIdsToExclude;

    /**
     * @description Optional Account Id scope for targeted recalculations. Null means
     * full cleanup, preserving the original constructor behavior.
     */
    private Set<Id> accountIdsToInclude;

    /**
     * @description Constructor that accepts the set of parent Account Ids to exclude
     * from orphan cleanup. Supplied by AccountSharingRecalculationBatch.finish()
     * which accumulates these Ids across its execute() chunks via Database.Stateful.
     * @param parentAccountIdsToExclude Parent Account Ids that should keep their shares.
     */
    public OrphanedAccountShareCleanupBatch(Set<Id> parentAccountIdsToExclude) {
        this.parentAccountIdsToExclude = (parentAccountIdsToExclude != null)
            ? parentAccountIdsToExclude
            : new Set<Id>();
        this.accountIdsToInclude = null;
    }

    /**
     * @description Constructor that limits orphan cleanup to a known set of
     * Account Ids while still excluding parent accounts that should keep shares.
     * @param parentAccountIdsToExclude Parent Account Ids that should keep their shares.
     * @param accountIdsToInclude Account Ids eligible for orphan share cleanup.
     */
    public OrphanedAccountShareCleanupBatch(Set<Id> parentAccountIdsToExclude, Set<Id> accountIdsToInclude) {
        this.parentAccountIdsToExclude = (parentAccountIdsToExclude != null)
            ? parentAccountIdsToExclude
            : new Set<Id>();
        this.accountIdsToInclude = (accountIdsToInclude != null)
            ? accountIdsToInclude
            : new Set<Id>();
    }

    /**
     * @description Returns all manual AccountShare records whose account has no active
     * Assigned_User__c and is not a parent account that received shares via
     * 'Head Client Relationship'. The NOT IN semi-join is evaluated server-side;
     * the parent exclusion uses a bind variable passed from Batch 1.
     * @param bc The batch context.
     * @return A QueryLocator for orphaned AccountShare records.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('OrphanedAccountShareCleanupBatch.start BEGIN - excluding '
            + parentAccountIdsToExclude.size() + ' parent accounts');

        if (accountIdsToInclude != null) {
            return Database.getQueryLocator([
                SELECT Id, AccountId
                FROM AccountShare
                WHERE RowCause = :Schema.AccountShare.RowCause.Manual
                AND AccountId IN :accountIdsToInclude
                AND AccountId NOT IN (
                    SELECT Account__c FROM Assigned_User__c
                    WHERE Status__c != 'Inactive' AND User__r.IsActive = true
                )
                AND AccountId NOT IN (
                    SELECT Account__c FROM Assigned_User_Visits__c
                    WHERE Status__c = 'Active'
                      AND User__r.IsActive = true
                      AND Account__c != NULL
                )
                AND AccountId NOT IN :parentAccountIdsToExclude
            ]);
        }

        return Database.getQueryLocator([
            SELECT Id, AccountId
            FROM AccountShare
            WHERE RowCause = :Schema.AccountShare.RowCause.Manual
            AND AccountId NOT IN (
                SELECT Account__c FROM Assigned_User__c
                WHERE Status__c != 'Inactive' AND User__r.IsActive = true
            )
            AND AccountId NOT IN (
                SELECT Account__c FROM Assigned_User_Visits__c
                WHERE Status__c = 'Active'
                  AND User__r.IsActive = true
                  AND Account__c != NULL
            )
            AND AccountId NOT IN :parentAccountIdsToExclude
        ]);
    }

    /**
     * @description Deletes the orphaned AccountShare records in the current chunk.
     * Uses allOrNone = false so a locked share does not abort the entire chunk.
     * @param bc The batch context.
     * @param scope A list of orphaned AccountShare records to delete.
     */
    public void execute(Database.BatchableContext bc, List<AccountShare> scope) {
        System.debug('OrphanedAccountShareCleanupBatch.execute START - scope size: ' + scope.size());
        if (scope.isEmpty()) {
            return;
        }

        Database.DeleteResult[] results = Database.delete(scope, false);

        for (Database.DeleteResult dr : results) {
            if (!dr.isSuccess()) {
                for (Database.Error err : dr.getErrors()) {
                    System.debug(LoggingLevel.ERROR,
                        'OrphanedAccountShareCleanupBatch - delete error: ' + err.getMessage());
                }
            }
        }
    }

    /**
     * @description Logs completion of the orphaned share cleanup.
     * @param bc The batch context.
     */
    public void finish(Database.BatchableContext bc) {
        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];
        System.debug('OrphanedAccountShareCleanupBatch.finish - status: ' + job.Status
            + ', processed: ' + job.JobItemsProcessed
            + ', errors: ' + job.NumberOfErrors);
    }
}