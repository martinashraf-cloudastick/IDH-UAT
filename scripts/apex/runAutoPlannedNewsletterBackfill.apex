// Dry-run count (optional): uncomment to log scope before running.
// Integer needing = VisitAutoPlannedNlBackfillBatch.countVisitsNeedingNewsletters(null, null);
// System.debug('Auto-planned visits needing newsletters: ' + needing);

// Safe defaults: batch size 10. Prunes wrong-company links, then matches missing newsletters.
Id jobId = VisitAutoPlannedNlBackfillBatch.enqueueBackfill(10, null, null);
System.debug('Started VisitAutoPlannedNlBackfillBatch job: ' + jobId);

// Example: December 2026 only
// Date decStart = Date.newInstance(2026, 12, 1);
// Date decEnd = Date.newInstance(2026, 12, 31);
// Id scoped = VisitAutoPlannedNlBackfillBatch.enqueueBackfill(10, decStart, decEnd);