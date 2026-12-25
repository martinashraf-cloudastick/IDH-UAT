/**
 * Rebuilds manual Account_Activity__c shares for the user hierarchy permission engine.
 */
public without sharing class AccountActivitySharingRecalculationBatch implements Database.Batchable<sObject> {

    private Id targetUserId;

    public AccountActivitySharingRecalculationBatch() {
    }

    public AccountActivitySharingRecalculationBatch(Id targetUserId) {
        this.targetUserId = targetUserId;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        if (targetUserId != null) {
            return Database.getQueryLocator([
                SELECT Id, OwnerId, Account__c, Account__r.AccountType__c
                FROM Account_Activity__c
                WHERE OwnerId = :targetUserId
            ]);
        }
        return Database.getQueryLocator([
            SELECT Id, OwnerId, Account__c, Account__r.AccountType__c
            FROM Account_Activity__c
            WHERE OwnerId != null
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Account_Activity__c> scope) {
        if (scope.isEmpty()) {
            return;
        }
        AccountActivityHelperClass.deleteManualAccountActivityShares(scope);
        AccountActivityHelperClass.giveAccountActivityAccess(scope);
    }

    public void finish(Database.BatchableContext bc) {
        System.debug(
            'AccountActivitySharingRecalculationBatch finished. JobId=' + bc.getJobId()
        );
    }
}
