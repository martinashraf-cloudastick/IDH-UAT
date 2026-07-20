/**
 * Aggregate AssignedUserTargetRevenue__c metrics for Employee Time Card target flows.
 * Replaces Flow Get Records + loop + Add assignments.
 *
 * Every Month AUTR matching UserId__c + Month__c + Year__c is included exactly once by
 * summing per Assigned_User__c (or one global SUM when the full scope fits in one scan).
 *
 * Filters: UserId__c, Month__c, Year__c, Type__c = 'Month'
 */
public without sharing class EmployeeTimeCardTargetAutrAggregator {

    public static final String STATUS_COMPLETE = 'COMPLETE';
    public static final String STATUS_QUEUED = 'QUEUED';
    public static final String STATUS_FAILED = 'FAILED';

    @TestVisible
    private static final Integer QUERY_ROW_BUDGET = 50000;
    @TestVisible
    private static final Integer QUERY_ROW_BUFFER = 1500;
    /** Leave headroom for Flow elements already executed before Apex (Get ETC, etc.). */
    @TestVisible
    private static final Integer SYNC_MAX_SOQL = 20;
    @TestVisible
    private static final Integer ASYNC_MAX_SOQL = 85;
    @TestVisible
    private static final Integer AUTR_ID_BATCH_SIZE_MAX = 12000;
    @TestVisible
    private static final Integer AUTR_ID_BATCH_SIZE_MIN = 200;
    /** Above this, skip sync work and queue when employeeTimeCardId is provided. */
    @TestVisible
    private static final Integer DEFER_TO_QUEUE_AUTR_COUNT = 5000;
    @TestVisible
    private static final String AUTR_TYPE_MONTH = 'Month';
    @TestVisible
    private static final String ACCOUNT_TYPE_DR_LEAD_NORMALIZED = 'dr lead';
    private static final String ACCOUNT_TYPE_WALK_IN_NORMALIZED = 'walk-in';
    @TestVisible
    private static Boolean forceIdBatchForTest = false;
    @TestVisible
    private static Integer autrIdBatchSizeOverride;
    @TestVisible
    private static Integer autrCountOverride;
    /** When >0 (tests only), that many assigned-user passes return QUEUED before decrementing. */
    @TestVisible
    private static Integer forcedQueueResponsesRemaining = 0;

    @InvocableMethod(
        label='Sum AUTR Target Metrics'
        description='Returns summed walk-in and corporate ACT/TRG metrics for an employee user and month/year.'
    )
    public static List<Result> sumAutrMetrics(List<Request> requests) {
        List<Result> results = new List<Result>();
        if (requests == null || requests.isEmpty()) {
            return results;
        }

        Map<String, ScopeKey> keyByString = new Map<String, ScopeKey>();
        Map<String, List<Integer>> indexesByKey = new Map<String, List<Integer>>();
        Map<String, Id> etcIdByKey = new Map<String, Id>();

        for (Integer i = 0; i < requests.size(); i++) {
            results.add(wrapResult(zeroResult(), STATUS_COMPLETE));
            Request req = requests[i];
            if (req == null || req.employeeUserId == null || req.month == null || req.year == null) {
                continue;
            }
            ScopeKey scope = new ScopeKey(req.employeeUserId, req.month, req.year);
            String key = scope.toKey();
            if (!keyByString.containsKey(key)) {
                keyByString.put(key, scope);
                indexesByKey.put(key, new List<Integer>());
                etcIdByKey.put(key, req.employeeTimeCardId);
            }
            indexesByKey.get(key).add(i);
        }

        for (String key : keyByString.keySet()) {
            ScopeKey scope = keyByString.get(key);
            Id employeeTimeCardId = resolveEmployeeTimeCardId(scope, etcIdByKey.get(key));
            try {
                AggregationState state = aggregateAllMatchingRows(
                    scope,
                    employeeTimeCardId,
                    null,
                    null,
                    true
                );
                if (
                    state.completionStatus == STATUS_COMPLETE
                    && employeeTimeCardId != null
                ) {
                    String incompleteMessage = ETCTargetAggregationRunner.validateAggregationComplete(
                        scope.userId,
                        scope.month,
                        scope.year,
                        state.result
                    );
                    if (incompleteMessage != null) {
                        EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                            employeeTimeCardId,
                            incompleteMessage,
                            state.result,
                            state.lastAutrId
                        );
                        Result failed = wrapFailedResult(incompleteMessage);
                        for (Integer idx : indexesByKey.get(key)) {
                            results[idx] = failed;
                        }
                        continue;
                    }
                    EmployeeTimeCardTargetCalculationService.applyAchievementsToTimeCard(
                        employeeTimeCardId,
                        state.result
                    );
                }
                Result wrapped = wrapResult(state.result, state.completionStatus);
                for (Integer idx : indexesByKey.get(key)) {
                    results[idx] = wrapped;
                }
            } catch (Exception ex) {
                String errMsg = formatInvocableException(ex);
                if (employeeTimeCardId != null) {
                    EmployeeTimeCardTargetCalculationService.markTargetCalculationFailed(
                        employeeTimeCardId,
                        errMsg
                    );
                    Result failed = wrapFailedResult(errMsg);
                    for (Integer idx : indexesByKey.get(key)) {
                        results[idx] = failed;
                    }
                } else {
                    throw ex;
                }
            }
        }

        return results;
    }

    /**
     * Uses the invocable Id when provided; otherwise looks up the card for employee + month/year.
     */
    @TestVisible
    private static Id resolveEmployeeTimeCardId(ScopeKey scope, Id employeeTimeCardId) {
        if (employeeTimeCardId != null) {
            return employeeTimeCardId;
        }
        if (scope == null || scope.userId == null || scope.month == null || scope.year == null) {
            return null;
        }
        Date monthStart = Date.newInstance(scope.year, scope.month, 1);
        List<Employee_Time_Card__c> cards = [
            SELECT Id
            FROM Employee_Time_Card__c
            WHERE Employee__c = :scope.userId
              AND Time_Card_Month_Start_Date__c = :monthStart
            LIMIT 1
        ];
        return cards.isEmpty() ? null : cards[0].Id;
    }

    /**
     * Entry point for Queueable continuation after a partial synchronous run.
     */
    public static AggregationState continueByAssignedUser(
        Id employeeUserId,
        Integer month,
        Integer year,
        Id employeeTimeCardId,
        Id lastAutrId,
        Result partialResult
    ) {
        ScopeKey scope = new ScopeKey(employeeUserId, month, year);
        return aggregateAllMatchingRows(scope, employeeTimeCardId, lastAutrId, partialResult, false);
    }

    @TestVisible
    private static AggregationState aggregateAllMatchingRowsForTest(
        ScopeKey scope,
        Id employeeTimeCardId,
        Id resumeAfterAutrId,
        Result accumulated
    ) {
        return aggregateAllMatchingRows(scope, employeeTimeCardId, resumeAfterAutrId, accumulated, true);
    }

    private static AggregationState aggregateAllMatchingRows(
        ScopeKey scope,
        Id employeeTimeCardId,
        Id resumeAfterAutrId,
        Result accumulated,
        Boolean syncTransaction
    ) {
        if (accumulated == null) {
            accumulated = zeroResult();
        }

        employeeTimeCardId = resolveEmployeeTimeCardId(scope, employeeTimeCardId);

        if (forceIdBatchForTest) {
            return aggregateByAutrIdBatchesState(scope, employeeTimeCardId, null, accumulated, syncTransaction);
        }

        Boolean resuming = resumeAfterAutrId != null;

        if (!resuming) {
            // Only the Flow/sync interview defers; async jobs must paginate immediately.
            if (syncTransaction && shouldDeferToQueue(scope)) {
                if (employeeTimeCardId == null) {
                    throw new AuraHandledException(
                        'Cannot finish summing all AUTR rows in one run. Pass employeeTimeCardId on the invocable request so processing can continue asynchronously.'
                    );
                }
                return pauseAggregation(scope, employeeTimeCardId, null, accumulated, true);
            }

            if (syncTransaction && !shouldDeferToQueue(scope)) {
                try {
                    Result globalTotals = aggregateGlobalSum(scope);
                    return new AggregationState(globalTotals, STATUS_COMPLETE, null);
                } catch (Exception ex) {
                    if (!isQueryRowLimit(ex) && !isHeapLimit(ex)) {
                        throw ex;
                    }
                }
            }
        }

        return aggregateByAutrIdBatchesState(scope, employeeTimeCardId, resumeAfterAutrId, accumulated, syncTransaction);
    }

    private static Boolean shouldDeferToQueue(ScopeKey scope) {
        if (autrCountOverride != null) {
            return autrCountOverride > DEFER_TO_QUEUE_AUTR_COUNT;
        }
        Integer autrCount = countAutrInScope(scope);
        return autrCount == 0 ? false : autrCount > DEFER_TO_QUEUE_AUTR_COUNT;
    }

    /**
     * Sync path: mark pending and start async work (respects 1 queueable / 1 batch per transaction).
     * Async path: return checkpoint only; caller chains or loops without enqueueing again.
     */
    private static AggregationState pauseAggregation(
        ScopeKey scope,
        Id employeeTimeCardId,
        Id lastAutrId,
        Result accumulated,
        Boolean syncTransaction
    ) {
        if (employeeTimeCardId == null) {
            throw new AuraHandledException(
                'Cannot finish summing all AUTR rows in one run. Pass employeeTimeCardId on the invocable request so processing can continue asynchronously.'
            );
        }

        if (!syncTransaction) {
            return new AggregationState(accumulated, STATUS_QUEUED, lastAutrId);
        }

        if (!Test.isRunningTest()) {
            EmployeeTimeCardTargetCalculationService.markTargetCalculationPending(employeeTimeCardId);
            scheduleAsyncAggregation(scope, employeeTimeCardId, lastAutrId, accumulated);
        }

        return new AggregationState(accumulated, STATUS_QUEUED, lastAutrId);
    }

    @TestVisible
    private static void scheduleAsyncAggregation(
        ScopeKey scope,
        Id employeeTimeCardId,
        Id lastAutrId,
        Result accumulated
    ) {
        if (!Test.isRunningTest()) {
            ETCTargetAggCheckpointService.save(
                employeeTimeCardId,
                lastAutrId,
                accumulated
            );
        }
        ETCTargetAggregationRunner.scheduleContinuation(employeeTimeCardId);
    }

    private static Boolean isQueueableLimitException(Exception ex) {
        return ex.getMessage() != null
            && ex.getMessage().contains('Too many queueable jobs');
    }

    private static Boolean isBatchLimitException(Exception ex) {
        return ex.getMessage() != null
            && ex.getMessage().contains('batch jobs');
    }

    private static Boolean isRowBudgetExhausted() {
        return Limits.getQueryRows() >= (QUERY_ROW_BUDGET - QUERY_ROW_BUFFER);
    }

    private static Boolean isSoqlBudgetExhausted(Boolean syncTransaction) {
        Integer cap = syncTransaction ? SYNC_MAX_SOQL : ASYNC_MAX_SOQL;
        return Limits.getQueries() >= cap;
    }

    public static Integer countAutrInScopeForEmployee(Id employeeUserId, Integer month, Integer year) {
        if (employeeUserId == null || month == null || year == null) {
            return 0;
        }
        return countAutrInScope(new ScopeKey(employeeUserId, month, year));
    }

    private static Integer countAutrInScope(ScopeKey scope) {
        if (autrCountOverride != null) {
            return autrCountOverride;
        }
        return [
            SELECT COUNT()
            FROM AssignedUserTargetRevenue__c
            WHERE UserId__c = :scope.userIdText
              AND Month__c = :scope.month
              AND Year__c = :scope.year
              AND Type__c = :AUTR_TYPE_MONTH
        ];
    }

    private static Boolean isQueryRowLimit(Exception ex) {
        return ex instanceof LimitException
            && ex.getMessage() != null
            && ex.getMessage().contains('Too many query rows');
    }

    private static Boolean isHeapLimit(Exception ex) {
        return ex instanceof LimitException
            && ex.getMessage() != null
            && ex.getMessage().contains('heap size');
    }

    private static Result aggregateGlobalSum(ScopeKey scope) {
        List<AssignedUserTargetRevenue__c> rows = [
            SELECT Assigned_User__c,
                   Assigned_User__r.Account__r.AccountType__c,
                   AlMokhtabarWalkInRevenue__c,
                   AlBorgWalkInRevenue__c,
                   AlBorgScanWalkInRevenue__c,
                   AlMokhtabarWalkInRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c,
                   AlMokhtabarWalkInVisits__c,
                   AlBorgWalkInVisits__c,
                   AlBorgScanWalkInVisits__c,
                   AlMokhtabarWalkInVisitsTarget__c,
                   AlBorgWalkInVisitsTarget__c,
                   AlBorgScanWalkInVisitsTarget__c,
                   AlMokhtabarCorporateRevenue__c,
                   AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgCorporateRevenue__c,
                   AlBorgCorporateRevenueTarget__c,
                   AlBorgScanCorporateRevenue__c,
                   AlBorgScanCorporateRevenueTarget__c,
                   AlMokhtabarCorporateVisits__c,
                   AlMokhtabarCorporateVisitsTarget__c,
                   AlBorgCorporateVisits__c,
                   AlBorgCorporateVisitsTarget__c,
                   AlBorgScanCorporateVisits__c,
                   AlBorgScanCorporateVisitsTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE UserId__c = :scope.userIdText
              AND Month__c = :scope.month
              AND Year__c = :scope.year
              AND Type__c = :AUTR_TYPE_MONTH
        ];
        Result out = sumRowsByAccountType(rows, buildAccountTypeByAssignedUserId(rows));
        out.autrRecordsProcessed = rows.size();
        return out;
    }

    /**
     * Page through all Month AUTR Ids (2 SOQL per page) so every row is summed once.
     */
    private static AggregationState aggregateByAutrIdBatchesState(
        ScopeKey scope,
        Id employeeTimeCardId,
        Id resumeAfterAutrId,
        Result accumulated,
        Boolean syncTransaction
    ) {
        Id lastId = resumeAfterAutrId;
        Boolean finished = false;

        while (!finished) {
            if (isSoqlBudgetExhausted(syncTransaction) || isRowBudgetExhausted()) {
                if (employeeTimeCardId != null) {
                    return pauseAggregation(scope, employeeTimeCardId, lastId, accumulated, syncTransaction);
                }
                throw new AuraHandledException(
                    'Cannot sum all AUTR rows in one transaction. Pass employeeTimeCardId so aggregation can continue in Queueable jobs.'
                );
            }

            Integer idBatchSize = idBatchSizeForRemainingRows(syncTransaction);
            if (idBatchSize <= 0) {
                if (employeeTimeCardId != null) {
                    return pauseAggregation(scope, employeeTimeCardId, lastId, accumulated, syncTransaction);
                }
                throw new AuraHandledException(
                    'Cannot sum all AUTR rows within governor row limits for this employee/month.'
                );
            }

            List<AssignedUserTargetRevenue__c> idPage = queryAutrIdPage(scope, null, lastId, idBatchSize);
            if (idPage.isEmpty()) {
                finished = true;
                break;
            }

            List<Id> autrIds = new List<Id>();
            for (AssignedUserTargetRevenue__c stub : idPage) {
                autrIds.add(stub.Id);
            }
            lastId = idPage[idPage.size() - 1].Id;

            accumulated.autrRecordsProcessed = nvlInt(accumulated.autrRecordsProcessed) + idPage.size();
            accumulated = mergeResults(accumulated, aggregateSumForAutrIds(autrIds, scope));

            if (Test.isRunningTest() && forcedQueueResponsesRemaining > 0) {
                forcedQueueResponsesRemaining--;
                return pauseAggregation(scope, employeeTimeCardId, lastId, accumulated, syncTransaction);
            }

            if (idPage.size() < idBatchSize) {
                finished = true;
            } else if (!syncTransaction && employeeTimeCardId != null) {
                // Async batch/queueable: one Id page per transaction, then chain via checkpoint.
                return pauseAggregation(scope, employeeTimeCardId, lastId, accumulated, syncTransaction);
            }
        }

        return new AggregationState(accumulated, STATUS_COMPLETE, null);
    }

    private static Integer idBatchSizeForRemainingRows(Boolean syncTransaction) {
        if (autrIdBatchSizeOverride != null && autrIdBatchSizeOverride > 0) {
            return autrIdBatchSizeOverride;
        }
        Integer remaining = QUERY_ROW_BUDGET - QUERY_ROW_BUFFER - Limits.getQueryRows();
        Integer cap = syncTransaction ? AUTR_ID_BATCH_SIZE_MAX : 3000;
        return Math.max(AUTR_ID_BATCH_SIZE_MIN, Math.min(cap, remaining / 2));
    }

    private static List<AssignedUserTargetRevenue__c> queryAutrIdPage(
        ScopeKey scope,
        List<Id> assignedUserIds,
        Id lastId,
        Integer batchSize
    ) {
        if (assignedUserIds == null || assignedUserIds.isEmpty()) {
            if (lastId == null) {
                return [
                    SELECT Id
                    FROM AssignedUserTargetRevenue__c
                    WHERE UserId__c = :scope.userIdText
                      AND Month__c = :scope.month
                      AND Year__c = :scope.year
                      AND Type__c = :AUTR_TYPE_MONTH
                    ORDER BY Id
                    LIMIT :batchSize
                ];
            }
            return [
                SELECT Id
                FROM AssignedUserTargetRevenue__c
                WHERE UserId__c = :scope.userIdText
                  AND Month__c = :scope.month
                  AND Year__c = :scope.year
                  AND Type__c = :AUTR_TYPE_MONTH
                  AND Id > :lastId
                ORDER BY Id
                LIMIT :batchSize
            ];
        }

        if (lastId == null) {
            return [
                SELECT Id
                FROM AssignedUserTargetRevenue__c
                WHERE Assigned_User__c IN :assignedUserIds
                  AND Month__c = :scope.month
                  AND Year__c = :scope.year
                  AND Type__c = :AUTR_TYPE_MONTH
                ORDER BY Id
                LIMIT :batchSize
            ];
        }
        return [
            SELECT Id
            FROM AssignedUserTargetRevenue__c
            WHERE Assigned_User__c IN :assignedUserIds
              AND Month__c = :scope.month
              AND Year__c = :scope.year
              AND Type__c = :AUTR_TYPE_MONTH
              AND Id > :lastId
            ORDER BY Id
            LIMIT :batchSize
        ];
    }

    private static Result aggregateSumForAutrIds(List<Id> autrIds, ScopeKey scope) {
        if (autrIds.isEmpty()) {
            return zeroResult();
        }

        List<AssignedUserTargetRevenue__c> rows = [
            SELECT Assigned_User__c,
                   Assigned_User__r.Account__r.AccountType__c,
                   AlMokhtabarWalkInRevenue__c,
                   AlBorgWalkInRevenue__c,
                   AlBorgScanWalkInRevenue__c,
                   AlMokhtabarWalkInRevenueTarget__c,
                   AlBorgWalkInRevenueTarget__c,
                   AlBorgScanWalkInRevenueTarget__c,
                   AlMokhtabarWalkInVisits__c,
                   AlBorgWalkInVisits__c,
                   AlBorgScanWalkInVisits__c,
                   AlMokhtabarWalkInVisitsTarget__c,
                   AlBorgWalkInVisitsTarget__c,
                   AlBorgScanWalkInVisitsTarget__c,
                   AlMokhtabarCorporateRevenue__c,
                   AlMokhtabarCorporateRevenueTarget__c,
                   AlBorgCorporateRevenue__c,
                   AlBorgCorporateRevenueTarget__c,
                   AlBorgScanCorporateRevenue__c,
                   AlBorgScanCorporateRevenueTarget__c,
                   AlMokhtabarCorporateVisits__c,
                   AlMokhtabarCorporateVisitsTarget__c,
                   AlBorgCorporateVisits__c,
                   AlBorgCorporateVisitsTarget__c,
                   AlBorgScanCorporateVisits__c,
                   AlBorgScanCorporateVisitsTarget__c
            FROM AssignedUserTargetRevenue__c
            WHERE Id IN :autrIds
              AND Month__c = :scope.month
              AND Year__c = :scope.year
              AND Type__c = :AUTR_TYPE_MONTH
        ];
        return sumRowsByAccountType(rows, buildAccountTypeByAssignedUserId(rows));
    }

    private static Result wrapResult(Result metrics, String completionStatus) {
        Result out = metrics == null ? zeroResult() : metrics;
        out.completionStatus = completionStatus == null ? STATUS_COMPLETE : completionStatus;
        out.errorMessage = null;
        return out;
    }

    private static Result wrapFailedResult(String errorMessage) {
        Result out = zeroResult();
        out.completionStatus = STATUS_FAILED;
        out.errorMessage = errorMessage;
        return out;
    }

    @TestVisible
    private static String formatInvocableException(Exception ex) {
        if (ex == null) {
            return 'Unknown error during target calculation.';
        }
        String message = ex.getMessage();
        if (String.isBlank(message)) {
            message = ex.getTypeName();
        }
        return message;
    }

    private static Result sumRowsByAccountType(
        List<AssignedUserTargetRevenue__c> rows,
        Map<Id, String> accountTypeByAssignedUserId
    ) {
        Result out = zeroResult();
        for (AssignedUserTargetRevenue__c row : rows) {
            String accountType = resolveAccountType(row, accountTypeByAssignedUserId);
            if (isWalkInChannelAccountType(accountType)) {
                out.ACT_AlMokhtabarWalkInRev += nvl(row.AlMokhtabarWalkInRevenue__c);
                out.TRG_AlMokhtabarWalkInRev += nvl(row.AlMokhtabarWalkInRevenueTarget__c);
                out.ACT_AlBorgWalkInRev += nvl(row.AlBorgWalkInRevenue__c);
                out.TRG_AlBorgWalkInRev += nvl(row.AlBorgWalkInRevenueTarget__c);
                out.ACT_AlBorgScanWalkInRev += nvl(row.AlBorgScanWalkInRevenue__c);
                out.TRG_AlBorgScanWalkInRev += nvl(row.AlBorgScanWalkInRevenueTarget__c);
                out.ACT_AlMokhtabarWalkInVis += nvl(row.AlMokhtabarWalkInVisits__c);
                out.TRG_AlMokhtabarWalkInVis += nvl(row.AlMokhtabarWalkInVisitsTarget__c);
                out.ACT_AlBorgWalkInVis += nvl(row.AlBorgWalkInVisits__c);
                out.TRG_AlBorgWalkInVis += nvl(row.AlBorgWalkInVisitsTarget__c);
                out.ACT_AlBorgScanWalkInVis += nvl(row.AlBorgScanWalkInVisits__c);
                out.TRG_AlBorgScanWalkInVis += nvl(row.AlBorgScanWalkInVisitsTarget__c);
                out.ACTWalkinRevenue += nvl(row.AlMokhtabarWalkInRevenue__c) + nvl(row.AlBorgWalkInRevenue__c) + nvl(row.AlBorgScanWalkInRevenue__c);
                out.TRGWalkinRevenue += nvl(row.AlMokhtabarWalkInRevenueTarget__c) + nvl(row.AlBorgWalkInRevenueTarget__c) + nvl(row.AlBorgScanWalkInRevenueTarget__c);
                out.ACTWalkinVisits += nvl(row.AlMokhtabarWalkInVisits__c) + nvl(row.AlBorgWalkInVisits__c) + nvl(row.AlBorgScanWalkInVisits__c);
                out.TRGWalkInVisits += nvl(row.AlMokhtabarWalkInVisitsTarget__c) + nvl(row.AlBorgWalkInVisitsTarget__c) + nvl(row.AlBorgScanWalkInVisitsTarget__c);
            } else {
                out.ACT_AlMokhtabarCorpRev += nvl(row.AlMokhtabarCorporateRevenue__c);
                out.TRG_AlMokhtabarCorpRev += nvl(row.AlMokhtabarCorporateRevenueTarget__c);
                out.ACT_AlBorgCorpRev += nvl(row.AlBorgCorporateRevenue__c);
                out.TRG_AlBorgCorpRev += nvl(row.AlBorgCorporateRevenueTarget__c);
                out.ACT_AlBorgScanCorpRev += nvl(row.AlBorgScanCorporateRevenue__c);
                out.TRG_AlBorgScanCorpRev += nvl(row.AlBorgScanCorporateRevenueTarget__c);
                out.ACT_AlMokhtabarCorpVis += nvl(row.AlMokhtabarCorporateVisits__c);
                out.TRG_AlMokhtabarCorpVis += nvl(row.AlMokhtabarCorporateVisitsTarget__c);
                out.ACT_AlBorgCorpVis += nvl(row.AlBorgCorporateVisits__c);
                out.TRG_AlBorgCorpVis += nvl(row.AlBorgCorporateVisitsTarget__c);
                out.ACT_AlBorgScanCorpVis += nvl(row.AlBorgScanCorporateVisits__c);
                out.TRG_AlBorgScanCorpVis += nvl(row.AlBorgScanCorporateVisitsTarget__c);
            }
        }
        return out;
    }

    private static Map<Id, String> buildAccountTypeByAssignedUserId(List<AssignedUserTargetRevenue__c> rows) {
        Set<Id> assignedUserIds = new Set<Id>();
        for (AssignedUserTargetRevenue__c row : rows) {
            if (row != null && row.Assigned_User__c != null) {
                assignedUserIds.add(row.Assigned_User__c);
            }
        }
        return queryAccountTypesByAssignedUserIds(assignedUserIds);
    }

    private static Map<Id, String> queryAccountTypesByAssignedUserIds(Set<Id> assignedUserIds) {
        Map<Id, String> accountTypesByAssignedUserId = new Map<Id, String>();
        if (assignedUserIds == null || assignedUserIds.isEmpty()) {
            return accountTypesByAssignedUserId;
        }
        for (Assigned_User__c assignedUser : [
            SELECT Id, Account__r.AccountType__c
            FROM Assigned_User__c
            WHERE Id IN :assignedUserIds
        ]) {
            if (assignedUser.Account__r != null) {
                accountTypesByAssignedUserId.put(
                    assignedUser.Id,
                    assignedUser.Account__r.AccountType__c
                );
            }
        }
        return accountTypesByAssignedUserId;
    }

    private static String resolveAccountType(
        AssignedUserTargetRevenue__c row,
        Map<Id, String> accountTypeByAssignedUserId
    ) {
        if (row == null) {
            return null;
        }
        if (row.Assigned_User__r != null && row.Assigned_User__r.Account__r != null) {
            return row.Assigned_User__r.Account__r.AccountType__c;
        }
        if (row.Assigned_User__c != null && accountTypeByAssignedUserId != null) {
            return accountTypeByAssignedUserId.get(row.Assigned_User__c);
        }
        return null;
    }

    @TestVisible
    private static Boolean isWalkInChannelAccountType(String accountType) {
        if (String.isBlank(accountType)) {
            return false;
        }
        String normalized = normalizeAccountType(accountType);
        return normalized == ACCOUNT_TYPE_DR_LEAD_NORMALIZED
            || normalized == ACCOUNT_TYPE_WALK_IN_NORMALIZED;
    }

    private static String normalizeAccountType(String accountType) {
        return accountType.trim().toLowerCase().replaceAll('\\s+', ' ');
    }

    @TestVisible
    public static Result zeroResultForTest() {
        return zeroResult();
    }

    private static Result mergeResults(Result accumulated, Result batch) {
        accumulated.ACT_AlMokhtabarWalkInRev += nvl(batch.ACT_AlMokhtabarWalkInRev);
        accumulated.TRG_AlMokhtabarWalkInRev += nvl(batch.TRG_AlMokhtabarWalkInRev);
        accumulated.ACT_AlBorgWalkInRev += nvl(batch.ACT_AlBorgWalkInRev);
        accumulated.TRG_AlBorgWalkInRev += nvl(batch.TRG_AlBorgWalkInRev);
        accumulated.ACT_AlBorgScanWalkInRev += nvl(batch.ACT_AlBorgScanWalkInRev);
        accumulated.TRG_AlBorgScanWalkInRev += nvl(batch.TRG_AlBorgScanWalkInRev);
        accumulated.ACT_AlMokhtabarWalkInVis += nvl(batch.ACT_AlMokhtabarWalkInVis);
        accumulated.TRG_AlMokhtabarWalkInVis += nvl(batch.TRG_AlMokhtabarWalkInVis);
        accumulated.ACT_AlBorgWalkInVis += nvl(batch.ACT_AlBorgWalkInVis);
        accumulated.TRG_AlBorgWalkInVis += nvl(batch.TRG_AlBorgWalkInVis);
        accumulated.ACT_AlBorgScanWalkInVis += nvl(batch.ACT_AlBorgScanWalkInVis);
        accumulated.TRG_AlBorgScanWalkInVis += nvl(batch.TRG_AlBorgScanWalkInVis);
        accumulated.ACTWalkinRevenue += nvl(batch.ACTWalkinRevenue);
        accumulated.TRGWalkinRevenue += nvl(batch.TRGWalkinRevenue);
        accumulated.ACTWalkinVisits += nvl(batch.ACTWalkinVisits);
        accumulated.TRGWalkInVisits += nvl(batch.TRGWalkInVisits);
        accumulated.ACT_AlMokhtabarCorpRev += nvl(batch.ACT_AlMokhtabarCorpRev);
        accumulated.TRG_AlMokhtabarCorpRev += nvl(batch.TRG_AlMokhtabarCorpRev);
        accumulated.ACT_AlBorgCorpRev += nvl(batch.ACT_AlBorgCorpRev);
        accumulated.TRG_AlBorgCorpRev += nvl(batch.TRG_AlBorgCorpRev);
        accumulated.ACT_AlBorgScanCorpRev += nvl(batch.ACT_AlBorgScanCorpRev);
        accumulated.TRG_AlBorgScanCorpRev += nvl(batch.TRG_AlBorgScanCorpRev);
        accumulated.ACT_AlMokhtabarCorpVis += nvl(batch.ACT_AlMokhtabarCorpVis);
        accumulated.TRG_AlMokhtabarCorpVis += nvl(batch.TRG_AlMokhtabarCorpVis);
        accumulated.ACT_AlBorgCorpVis += nvl(batch.ACT_AlBorgCorpVis);
        accumulated.TRG_AlBorgCorpVis += nvl(batch.TRG_AlBorgCorpVis);
        accumulated.ACT_AlBorgScanCorpVis += nvl(batch.ACT_AlBorgScanCorpVis);
        accumulated.TRG_AlBorgScanCorpVis += nvl(batch.TRG_AlBorgScanCorpVis);
        accumulated.autrRecordsProcessed = nvlInt(accumulated.autrRecordsProcessed)
            + nvlInt(batch.autrRecordsProcessed);
        return accumulated;
    }

    private static Decimal nvl(Decimal value) {
        return value == null ? 0 : value;
    }

    private static Integer nvlInt(Integer value) {
        return value == null ? 0 : value;
    }

    private static Result zeroResult() {
        Result out = new Result();
        out.ACT_AlMokhtabarWalkInRev = 0;
        out.TRG_AlMokhtabarWalkInRev = 0;
        out.ACT_AlBorgWalkInRev = 0;
        out.TRG_AlBorgWalkInRev = 0;
        out.ACT_AlBorgScanWalkInRev = 0;
        out.TRG_AlBorgScanWalkInRev = 0;
        out.ACT_AlMokhtabarWalkInVis = 0;
        out.TRG_AlMokhtabarWalkInVis = 0;
        out.ACT_AlBorgWalkInVis = 0;
        out.TRG_AlBorgWalkInVis = 0;
        out.ACT_AlBorgScanWalkInVis = 0;
        out.TRG_AlBorgScanWalkInVis = 0;
        out.ACTWalkinRevenue = 0;
        out.TRGWalkinRevenue = 0;
        out.ACTWalkinVisits = 0;
        out.TRGWalkInVisits = 0;
        out.ACT_AlMokhtabarCorpRev = 0;
        out.TRG_AlMokhtabarCorpRev = 0;
        out.ACT_AlBorgCorpRev = 0;
        out.TRG_AlBorgCorpRev = 0;
        out.ACT_AlBorgScanCorpRev = 0;
        out.TRG_AlBorgScanCorpRev = 0;
        out.ACT_AlMokhtabarCorpVis = 0;
        out.TRG_AlMokhtabarCorpVis = 0;
        out.ACT_AlBorgCorpVis = 0;
        out.TRG_AlBorgCorpVis = 0;
        out.ACT_AlBorgScanCorpVis = 0;
        out.TRG_AlBorgScanCorpVis = 0;
        out.autrRecordsProcessed = 0;
        out.completionStatus = STATUS_COMPLETE;
        return out;
    }

    public class AggregationState {
        public Result result;
        public String completionStatus;
        public Id lastAutrId;

        public AggregationState(Result result, String completionStatus, Id lastAutrId) {
            this.result = result;
            this.completionStatus = completionStatus;
            this.lastAutrId = lastAutrId;
        }
    }

    /**
     * AUTR.UserId__c is CASESAFEID(Assigned_User__r.User__c); resolve to 18-char text for SOQL.
     */
    @TestVisible
    private static String normalizeUserIdText(Id userId) {
        if (userId == null) {
            return null;
        }
        List<User> users = [SELECT Id FROM User WHERE Id = :userId LIMIT 1];
        return users.isEmpty() ? String.valueOf(userId) : String.valueOf(users[0].Id);
    }

    private class ScopeKey {
        Id userId;
        String userIdText;
        Integer month;
        Integer year;

        ScopeKey(Id userId, Integer month, Integer year) {
            this.userId = userId;
            this.userIdText = normalizeUserIdText(userId);
            this.month = month;
            this.year = year;
        }

        String toKey() {
            return userIdText + '|' + month + '|' + year;
        }
    }

    public class Request {
        @InvocableVariable(required=true label='Employee User Id')
        public Id employeeUserId;
        @InvocableVariable(required=true label='Month')
        public Integer month;
        @InvocableVariable(required=true label='Year')
        public Integer year;
        @InvocableVariable(
            label='Employee Time Card Id'
            description='Time card to update when totals finish (sync or async). Optional if the card can be resolved from employee + month/year.'
        )
        public Id employeeTimeCardId;
    }

    public class Result {
        @InvocableVariable(label='Completion Status')
        public String completionStatus;
        @InvocableVariable(label='AUTR Records Processed')
        public Integer autrRecordsProcessed;
        @InvocableVariable(label='Error Message')
        public String errorMessage;
        @InvocableVariable(label='ACT Walk-in Revenue')
        public Decimal ACTWalkinRevenue;
        @InvocableVariable(label='TRG Walk-in Revenue')
        public Decimal TRGWalkinRevenue;
        @InvocableVariable(label='ACT Walk-in Visits')
        public Decimal ACTWalkinVisits;
        @InvocableVariable(label='TRG Walk-in Visits')
        public Decimal TRGWalkInVisits;
        @InvocableVariable(label='ACT Al Mokhtabar Walk-in Revenue')
        public Decimal ACT_AlMokhtabarWalkInRev;
        @InvocableVariable(label='TRG Al Mokhtabar Walk-in Revenue')
        public Decimal TRG_AlMokhtabarWalkInRev;
        @InvocableVariable(label='ACT Al Borg Walk-in Revenue')
        public Decimal ACT_AlBorgWalkInRev;
        @InvocableVariable(label='TRG Al Borg Walk-in Revenue')
        public Decimal TRG_AlBorgWalkInRev;
        @InvocableVariable(label='ACT Al Borg Scan Walk-in Revenue')
        public Decimal ACT_AlBorgScanWalkInRev;
        @InvocableVariable(label='TRG Al Borg Scan Walk-in Revenue')
        public Decimal TRG_AlBorgScanWalkInRev;
        @InvocableVariable(label='ACT Al Mokhtabar Walk-in Visits')
        public Decimal ACT_AlMokhtabarWalkInVis;
        @InvocableVariable(label='TRG Al Mokhtabar Walk-in Visits')
        public Decimal TRG_AlMokhtabarWalkInVis;
        @InvocableVariable(label='ACT Al Borg Walk-in Visits')
        public Decimal ACT_AlBorgWalkInVis;
        @InvocableVariable(label='TRG Al Borg Walk-in Visits')
        public Decimal TRG_AlBorgWalkInVis;
        @InvocableVariable(label='ACT Al Borg Scan Walk-in Visits')
        public Decimal ACT_AlBorgScanWalkInVis;
        @InvocableVariable(label='TRG Al Borg Scan Walk-in Visits')
        public Decimal TRG_AlBorgScanWalkInVis;
        @InvocableVariable(label='ACT Al Mokhtabar Corporate Revenue')
        public Decimal ACT_AlMokhtabarCorpRev;
        @InvocableVariable(label='TRG Al Mokhtabar Corporate Revenue')
        public Decimal TRG_AlMokhtabarCorpRev;
        @InvocableVariable(label='ACT Al Borg Corporate Revenue')
        public Decimal ACT_AlBorgCorpRev;
        @InvocableVariable(label='TRG Al Borg Corporate Revenue')
        public Decimal TRG_AlBorgCorpRev;
        @InvocableVariable(label='ACT Al Borg Scan Corporate Revenue')
        public Decimal ACT_AlBorgScanCorpRev;
        @InvocableVariable(label='TRG Al Borg Scan Corporate Revenue')
        public Decimal TRG_AlBorgScanCorpRev;
        @InvocableVariable(label='ACT Al Mokhtabar Corporate Visits')
        public Decimal ACT_AlMokhtabarCorpVis;
        @InvocableVariable(label='TRG Al Mokhtabar Corporate Visits')
        public Decimal TRG_AlMokhtabarCorpVis;
        @InvocableVariable(label='ACT Al Borg Corporate Visits')
        public Decimal ACT_AlBorgCorpVis;
        @InvocableVariable(label='TRG Al Borg Corporate Visits')
        public Decimal TRG_AlBorgCorpVis;
        @InvocableVariable(label='ACT Al Borg Scan Corporate Visits')
        public Decimal ACT_AlBorgScanCorpVis;
        @InvocableVariable(label='TRG Al Borg Scan Corporate Visits')
        public Decimal TRG_AlBorgScanCorpVis;
    }
}