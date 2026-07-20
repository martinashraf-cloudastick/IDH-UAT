/**
 * Lock/unlock Employee Time Cards for a calendar month (Do_Not_Calculate_Targets__c only).
 */
public without sharing class EmployeeTimeCardLockService {

    private static final Integer UPDATE_CHUNK_SIZE = 200;

    public class ProcessResult {
        public Integer etcCheckboxUpdated = 0;
        public Integer etcLockFailures = 0;
        public Integer autrLockFailures = 0;
        public Integer unlockAttempts = 0;
        public List<String> errorMessages = new List<String>();
    }

    public static ProcessResult processScope(List<Id> etcIds, Integer year, Integer month, Boolean lockRecords) {
        ProcessResult result = new ProcessResult();
        if (etcIds == null || etcIds.isEmpty()) {
            return result;
        }
        if (lockRecords) {
            lockScope(etcIds, result);
        } else {
            unlockScope(etcIds, result);
        }
        return result;
    }

    @TestVisible
    private static void lockScope(List<Id> etcIds, ProcessResult result) {
        for (Integer offset = 0; offset < etcIds.size(); offset += UPDATE_CHUNK_SIZE) {
            setEtcCheckboxChunk(sliceList(etcIds, offset, UPDATE_CHUNK_SIZE), true, result);
        }
    }

    @TestVisible
    private static void unlockScope(List<Id> etcIds, ProcessResult result) {
        result.unlockAttempts = etcIds.size();
        for (Integer offset = 0; offset < etcIds.size(); offset += UPDATE_CHUNK_SIZE) {
            setEtcCheckboxChunk(sliceList(etcIds, offset, UPDATE_CHUNK_SIZE), false, result);
        }
    }

    @TestVisible
    private static void setEtcCheckboxChunk(List<Id> chunk, Boolean locked, ProcessResult result) {
        if (chunk.isEmpty()) {
            return;
        }

        List<Employee_Time_Card__c> updates = new List<Employee_Time_Card__c>();
        for (Id cardId : chunk) {
            updates.add(new Employee_Time_Card__c(
                Id = cardId,
                Do_Not_Calculate_Targets__c = locked
            ));
        }

        try {
            update updates;
            result.etcCheckboxUpdated += chunk.size();
        } catch (Exception e) {
            result.etcLockFailures += chunk.size();
            String verb = locked ? 'lock' : 'unlock';
            result.errorMessages.add('ETC checkbox ' + verb + ' failed: ' + e.getMessage());
        }
    }

    @TestVisible
    private static Date monthStartDate(Integer year, Integer month) {
        return Date.newInstance(year, month, 1);
    }

    @TestVisible
    private static Date monthEndDate(Integer year, Integer month) {
        return monthStartDate(year, month).addMonths(1).addDays(-1);
    }

    public class MonthLockStatusResult {
        @AuraEnabled public Integer totalCards { get; set; }
        @AuraEnabled public Integer lockedCount { get; set; }
        @AuraEnabled public Integer unlockedCount { get; set; }
        @AuraEnabled public String statusCode { get; set; }
        @AuraEnabled public String statusLabel { get; set; }
        @AuraEnabled public String suggestedAction { get; set; }
    }

    /**
     * All time card Ids for a calendar month (lock/unlock scope).
     */
    public static List<Id> queryMonthTimeCardIds(Integer year, Integer month) {
        Date monthStart = monthStartDate(year, month);
        Date monthEnd = monthEndDate(year, month);
        List<Id> etcIds = new List<Id>();
        for (Employee_Time_Card__c card : [
            SELECT Id
            FROM Employee_Time_Card__c
            WHERE Time_Card_Month_Start_Date__c >= :monthStart
              AND Time_Card_Month_Start_Date__c <= :monthEnd
        ]) {
            etcIds.add(card.Id);
        }
        return etcIds;
    }

    /**
     * Reads lock checkbox state for all time cards in a calendar month
     * (same scope as EmployeeTimeCardMonthLockQueueable).
     */
    public static MonthLockStatusResult getMonthLockStatus(Integer year, Integer month) {
        Integer lockedCount = 0;
        Integer unlockedCount = 0;

        Date monthStart = monthStartDate(year, month);
        Date monthEnd = monthEndDate(year, month);

        for (AggregateResult ar : [
            SELECT Do_Not_Calculate_Targets__c lockedFlag, COUNT(Id) cardCount
            FROM Employee_Time_Card__c
            WHERE Time_Card_Month_Start_Date__c >= :monthStart
              AND Time_Card_Month_Start_Date__c <= :monthEnd
            GROUP BY Do_Not_Calculate_Targets__c
        ]) {
            Integer cnt = (Integer) ar.get('cardCount');
            if (ar.get('lockedFlag') == true) {
                lockedCount = cnt;
            } else {
                unlockedCount += cnt;
            }
        }

        MonthLockStatusResult result = new MonthLockStatusResult();
        result.lockedCount = lockedCount;
        result.unlockedCount = unlockedCount;
        result.totalCards = lockedCount + unlockedCount;

        if (result.totalCards == 0) {
            result.statusCode = 'EMPTY';
            result.statusLabel = 'No time cards for this month.';
            result.suggestedAction = 'unlock';
            return result;
        }

        if (lockedCount == result.totalCards) {
            result.statusCode = 'LOCKED';
            result.statusLabel =
                'Locked — ' + lockedCount + ' of ' + result.totalCards + ' card(s) excluded from target/commission calc.';
            result.suggestedAction = 'lock';
        } else if (lockedCount == 0) {
            result.statusCode = 'UNLOCKED';
            result.statusLabel =
                'Unlocked — all ' + result.totalCards + ' card(s) can be calculated.';
            result.suggestedAction = 'unlock';
        } else {
            result.statusCode = 'MIXED';
            result.statusLabel =
                'Mixed — ' + lockedCount + ' locked, ' + unlockedCount + ' unlocked (of ' + result.totalCards + ').';
            result.suggestedAction = lockedCount >= unlockedCount ? 'lock' : 'unlock';
        }
        return result;
    }

    public class BatchJobStatusResult {
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Integer percentComplete { get; set; }
        @AuraEnabled public String statusLabel { get; set; }
        @AuraEnabled public Boolean isComplete { get; set; }
        @AuraEnabled public Boolean isSuccess { get; set; }
        @AuraEnabled public Integer numberOfErrors { get; set; }
    }

    public class AffectedEmployeeRow {
        @AuraEnabled public String employeeId { get; set; }
        @AuraEnabled public String employeeName { get; set; }
    }

    public class AffectedTimeCardRow {
        @AuraEnabled public String timeCardId { get; set; }
        @AuraEnabled public String employeeId { get; set; }
        @AuraEnabled public String employeeReportDetails { get; set; }
        @AuraEnabled public Datetime lastModified { get; set; }
    }

    /**
     * Time cards in the month matching the applied lock state (for live activity feed).
     */
    public static List<AffectedTimeCardRow> getAffectedTimeCards(
        Integer year,
        Integer month,
        Boolean locked,
        Integer limitRows
    ) {
        Boolean lockedFlag = locked == true;
        Integer rowLimit = limitRows != null && limitRows > 0 ? Math.min(limitRows, 200) : 40;
        Date monthStart = monthStartDate(year, month);
        Date monthEnd = monthEndDate(year, month);
        List<AffectedTimeCardRow> rows = new List<AffectedTimeCardRow>();

        for (Employee_Time_Card__c card : [
            SELECT Id, Employee__c, Employee_Report_Details__c, LastModifiedDate
            FROM Employee_Time_Card__c
            WHERE Time_Card_Month_Start_Date__c >= :monthStart
              AND Time_Card_Month_Start_Date__c <= :monthEnd
              AND Do_Not_Calculate_Targets__c = :lockedFlag
            ORDER BY LastModifiedDate DESC
            LIMIT :rowLimit
        ]) {
            AffectedTimeCardRow row = new AffectedTimeCardRow();
            row.timeCardId = card.Id;
            row.employeeId = card.Employee__c;
            row.employeeReportDetails = card.Employee_Report_Details__c;
            row.lastModified = card.LastModifiedDate;
            rows.add(row);
        }
        return rows;
    }

    public static BatchJobStatusResult getBatchJobStatus(String jobId) {
        BatchJobStatusResult result = new BatchJobStatusResult();
        result.percentComplete = 0;
        result.isComplete = false;
        result.isSuccess = false;
        result.numberOfErrors = 0;

        if (String.isBlank(jobId)) {
            result.status = 'Invalid';
            result.statusLabel = 'Job Id is required.';
            result.isComplete = true;
            return result;
        }

        List<AsyncApexJob> jobs = [
            SELECT Status, JobItemsProcessed, TotalJobItems, NumberOfErrors, ExtendedStatus
            FROM AsyncApexJob
            WHERE Id = :jobId
            LIMIT 1
        ];
        if (jobs.isEmpty()) {
            result.status = 'NotFound';
            result.statusLabel = 'Job not found.';
            result.isComplete = true;
            return result;
        }

        AsyncApexJob job = jobs[0];
        result.status = job.Status;
        result.numberOfErrors = job.NumberOfErrors != null ? job.NumberOfErrors : 0;
        result.isComplete = isTerminalBatchStatus(job.Status);
        result.isSuccess = job.Status == 'Completed' && result.numberOfErrors == 0;
        result.percentComplete = calculateBatchPercent(job);
        result.statusLabel = buildBatchStatusLabel(job, result.percentComplete);
        return result;
    }

    /**
     * Employees on time cards in the month that match the applied lock state (after job completes).
     */
    public static List<AffectedEmployeeRow> getAffectedEmployees(
        Integer year,
        Integer month,
        Boolean locked
    ) {
        Boolean lockedFlag = locked == true;
        Date monthStart = monthStartDate(year, month);
        Date monthEnd = monthEndDate(year, month);
        Map<String, AffectedEmployeeRow> byKey = new Map<String, AffectedEmployeeRow>();

        for (Employee_Time_Card__c card : [
            SELECT Employee__c, Employee__r.Name
            FROM Employee_Time_Card__c
            WHERE Time_Card_Month_Start_Date__c >= :monthStart
              AND Time_Card_Month_Start_Date__c <= :monthEnd
              AND Do_Not_Calculate_Targets__c = :lockedFlag
            ORDER BY Employee__r.Name NULLS LAST
        ]) {
            String key = card.Employee__c != null ? String.valueOf(card.Employee__c) : 'UNASSIGNED';
            if (byKey.containsKey(key)) {
                continue;
            }
            AffectedEmployeeRow row = new AffectedEmployeeRow();
            row.employeeId = card.Employee__c;
            row.employeeName = card.Employee__c != null
                ? card.Employee__r.Name
                : '(No employee on time card)';
            byKey.put(key, row);
        }

        List<AffectedEmployeeRow> rows = byKey.values();
        rows.sort(new EmployeeNameComparator());
        return rows;
    }

    @TestVisible
    private static Boolean isTerminalBatchStatus(String status) {
        return status == 'Completed' || status == 'Failed' || status == 'Aborted';
    }

    @TestVisible
    private static Integer calculateBatchPercent(AsyncApexJob job) {
        if (job == null) {
            return 0;
        }
        if (job.Status == 'Completed') {
            return 100;
        }
        if (job.Status == 'Failed' || job.Status == 'Aborted') {
            return 100;
        }
        if (job.TotalJobItems != null && job.TotalJobItems > 0 && job.JobItemsProcessed != null) {
            return Math.min(
                99,
                (Integer) Math.floor(
                    (Decimal.valueOf(job.JobItemsProcessed) / Decimal.valueOf(job.TotalJobItems)) * 100
                )
            );
        }
        if (job.Status == 'Processing') {
            return 25;
        }
        if (job.Status == 'Preparing' || job.Status == 'Queued') {
            return 5;
        }
        return 0;
    }

    @TestVisible
    private static String buildBatchStatusLabel(AsyncApexJob job, Integer percentComplete) {
        if (job == null) {
            return 'Waiting for job…';
        }
        if (job.Status == 'Completed') {
            if (job.NumberOfErrors != null && job.NumberOfErrors > 0) {
                return 'Completed with ' + job.NumberOfErrors + ' error(s).';
            }
            return 'Completed successfully.';
        }
        if (job.Status == 'Failed') {
            return String.isNotBlank(job.ExtendedStatus)
                ? 'Job failed: ' + job.ExtendedStatus
                : 'Job failed.';
        }
        if (job.Status == 'Aborted') {
            return 'Job was aborted.';
        }
        if (job.TotalJobItems != null && job.TotalJobItems > 0) {
            return 'Processing ' + job.JobItemsProcessed + ' of ' + job.TotalJobItems
                + ' chunks (' + percentComplete + '%)…';
        }
        if (job.Status == 'Processing' || job.Status == 'Queued' || job.Status == 'Preparing') {
            return 'Processing time cards for this month…';
        }
        return job.Status + '…';
    }

    private class EmployeeNameComparator implements Comparator<AffectedEmployeeRow> {
        public Integer compare(AffectedEmployeeRow a, AffectedEmployeeRow b) {
            String nameA = a != null && a.employeeName != null ? a.employeeName : '';
            String nameB = b != null && b.employeeName != null ? b.employeeName : '';
            return nameA.toLowerCase().compareTo(nameB.toLowerCase());
        }
    }

    @TestVisible
    private static List<Id> sliceList(List<Id> source, Integer offset, Integer chunkSize) {
        List<Id> slice = new List<Id>();
        if (source == null || offset >= source.size()) {
            return slice;
        }
        Integer endIndex = Math.min(offset + chunkSize, source.size());
        for (Integer i = offset; i < endIndex; i++) {
            slice.add(source[i]);
        }
        return slice;
    }
}