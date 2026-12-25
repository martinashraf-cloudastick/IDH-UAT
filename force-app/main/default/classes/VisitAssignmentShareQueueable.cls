/**
 * Continues assignment-based visit sharing (one account / one queueable; chains backlog).
 */
public without sharing class VisitAssignmentShareQueueable implements Queueable {

  private final Id accountId;
  private final Id afterVisitId;
  private final List<Id> pendingAccountIds;

  public VisitAssignmentShareQueueable(Id accountId, Id afterVisitId) {
    this(accountId, afterVisitId, new List<Id>());
  }

  public VisitAssignmentShareQueueable(
    Id accountId,
    Id afterVisitId,
    List<Id> pendingAccountIds
  ) {
    this.accountId = accountId;
    this.afterVisitId = afterVisitId;
    this.pendingAccountIds = pendingAccountIds != null
      ? new List<Id>(pendingAccountIds)
      : new List<Id>();
  }

  public void execute(QueueableContext context) {
    if (accountId == null) {
      chainNextAccount();
      return;
    }
    Id resumeCursor = VisitHelperClass.giveVisitAccessForAccount(
      accountId,
      afterVisitId
    );
    if (resumeCursor != null) {
      VisitAssignmentShareQueueable next = new VisitAssignmentShareQueueable(
        accountId,
        resumeCursor,
        pendingAccountIds
      );
      enqueueOrRunSynchronously(next);
      return;
    }
    chainNextAccount();
  }

  private void chainNextAccount() {
    if (pendingAccountIds == null || pendingAccountIds.isEmpty()) {
      return;
    }
    List<Id> rest = new List<Id>(pendingAccountIds);
    Id nextAccount = rest.remove(0);
    VisitAssignmentShareQueueable next = new VisitAssignmentShareQueueable(
      nextAccount,
      null,
      rest
    );
    enqueueOrRunSynchronously(next);
  }

  private static void enqueueOrRunSynchronously(VisitAssignmentShareQueueable job) {
    if (Test.isRunningTest()) {
      job.execute(null);
    } else {
      System.enqueueJob(job);
    }
  }
}