/**
 * @description Re-syncs director shares for Accounts whose Category changed.
 * Small sets run as a queueable; large sets go to DirectorCategorySharingBatch.
 */
public without sharing class DirectorCategorySharingQueueable implements Queueable {

    public static final Integer MAX_QUEUEABLE_ACCOUNTS = 200;

    private Set<Id> accountIds;

    public DirectorCategorySharingQueueable(Set<Id> accountIds) {
        this.accountIds = accountIds;
    }

    public static void run(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        Boolean canStartBatch = !System.isBatch() && !System.isFuture();
        if (accountIds.size() > MAX_QUEUEABLE_ACCOUNTS && canStartBatch) {
            Database.executeBatch(new DirectorCategorySharingBatch(accountIds), DirectorCategorySharingBatch.SCOPE_SIZE);
        } else if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new DirectorCategorySharingQueueable(accountIds));
        } else {
            DirectorCategorySharingService.syncForAccounts(accountIds);
        }
    }

    public void execute(QueueableContext context) {
        DirectorCategorySharingService.syncForAccounts(accountIds);
    }
}