public class AuBulkManagerAssignBatch implements Database.Batchable<AuBulkManagerService.AssignBatchItem>, Database.Stateful {
  private final Boolean isAuv;
  private Integer totalProcessed = 0;
  private final List<AuBulkManagerService.AssignBatchItem> workItems;

  public AuBulkManagerAssignBatch(
    Boolean isAuv,
    List<AuBulkManagerService.AssignBatchItem> workItems
  ) {
    this.isAuv = isAuv;
    this.workItems = workItems == null
      ? new List<AuBulkManagerService.AssignBatchItem>()
      : workItems;
  }

  public Iterable<AuBulkManagerService.AssignBatchItem> start(
    Database.BatchableContext context
  ) {
    return workItems;
  }

  public void execute(
    Database.BatchableContext context,
    List<AuBulkManagerService.AssignBatchItem> scope
  ) {
    totalProcessed += AuBulkManagerService.assignPairs(scope, isAuv);
  }

  public void finish(Database.BatchableContext context) {
    AuBulkManagerService.notifyBatchFinished(
      context.getJobId(),
      'AU Bulk Manager assign',
      totalProcessed
    );
  }

  public Integer getTotalProcessed() {
    return totalProcessed;
  }
}