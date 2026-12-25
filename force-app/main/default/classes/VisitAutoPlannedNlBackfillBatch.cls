/**
 * Backfill Visit_Newsletter__c for auto-planned visits using VisitHelperClass.matchNewslettersToVisits.
 * Skips visits that already have at least one newsletter link. Small batch sizes to limit SOQL/DML load.
 */
public without sharing class VisitAutoPlannedNlBackfillBatch implements Database.Batchable<SObject>, Database.Stateful {
  @TestVisible
  private static final Integer DEFAULT_BATCH_SIZE = 10;

  @TestVisible
  private final Date rangeStart;
  @TestVisible
  private final Date rangeEnd;

  @TestVisible
  public Integer visitsProcessed { get; private set; }

  public VisitAutoPlannedNlBackfillBatch() {
    this(null, null);
  }

  public VisitAutoPlannedNlBackfillBatch(Date rangeStart, Date rangeEnd) {
    this.rangeStart = rangeStart;
    this.rangeEnd = rangeEnd;
    this.visitsProcessed = 0;
  }

  public Database.QueryLocator start(Database.BatchableContext context) {
    if (rangeStart != null && rangeEnd != null) {
      DateTime startDt = DateTime.newInstanceGmt(
        rangeStart.year(),
        rangeStart.month(),
        rangeStart.day(),
        0,
        0,
        0
      );
      DateTime endDt = DateTime.newInstanceGmt(
        rangeEnd.year(),
        rangeEnd.month(),
        rangeEnd.day(),
        23,
        59,
        59
      );
      return Database.getQueryLocator([
        SELECT Id
        FROM Visit__c
        WHERE
          Visit_Type__c = 'Planned (Automatically)'
          AND Account__c != NULL
          AND Visit_Date__c >= :startDt
          AND Visit_Date__c <= :endDt
        ORDER BY Visit_Date__c ASC
      ]);
    }
    return Database.getQueryLocator([
      SELECT Id
      FROM Visit__c
      WHERE
        Visit_Type__c = 'Planned (Automatically)'
        AND Account__c != NULL
      ORDER BY Visit_Date__c ASC
    ]);
  }

  public void execute(Database.BatchableContext context, List<SObject> scope) {
    if (scope == null || scope.isEmpty()) {
      return;
    }
    List<Visit__c> visitStubs = new List<Visit__c>();
    for (SObject row : scope) {
      visitStubs.add(new Visit__c(Id = row.Id));
    }
    VisitHelperClass.matchNewslettersToVisits(visitStubs);
    visitsProcessed += visitStubs.size();
  }

  public void finish(Database.BatchableContext context) {
  }

  public static Id enqueueBackfill() {
    return enqueueBackfill(DEFAULT_BATCH_SIZE, null, null);
  }

  public static Id enqueueBackfill(Integer batchSize, Date rangeStart, Date rangeEnd) {
    Integer size = batchSize != null && batchSize > 0 ? batchSize : DEFAULT_BATCH_SIZE;
    if (size > 25) {
      size = 25;
    }
    VisitAutoPlannedNlBackfillBatch job = rangeStart != null && rangeEnd != null
      ? new VisitAutoPlannedNlBackfillBatch(rangeStart, rangeEnd)
      : new VisitAutoPlannedNlBackfillBatch();
    if (Test.isRunningTest()) {
      Database.executeBatch(job, size);
      return null;
    }
    return Database.executeBatch(job, size);
  }

  public static Integer countVisitsNeedingNewsletters(Date rangeStart, Date rangeEnd) {
    if (rangeStart != null && rangeEnd != null) {
      DateTime startDt = DateTime.newInstanceGmt(
        rangeStart.year(),
        rangeStart.month(),
        rangeStart.day(),
        0,
        0,
        0
      );
      DateTime endDt = DateTime.newInstanceGmt(
        rangeEnd.year(),
        rangeEnd.month(),
        rangeEnd.day(),
        23,
        59,
        59
      );
      return [
        SELECT COUNT()
        FROM Visit__c
        WHERE
          Visit_Type__c = 'Planned (Automatically)'
          AND Account__c != NULL
          AND Id NOT IN (
            SELECT Visit__c
            FROM Visit_Newsletter__c
            WHERE Visit__c != NULL
          )
          AND Visit_Date__c >= :startDt
          AND Visit_Date__c <= :endDt
      ];
    }
    return [
      SELECT COUNT()
      FROM Visit__c
      WHERE
        Visit_Type__c = 'Planned (Automatically)'
        AND Account__c != NULL
        AND Id NOT IN (
          SELECT Visit__c
          FROM Visit_Newsletter__c
          WHERE Visit__c != NULL
        )
    ];
  }
}