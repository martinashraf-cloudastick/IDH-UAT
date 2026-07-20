/**
 * @description Calculates Walk-In Achieved Rate for each Assigned_User__c record.
 *
 *              Scope: Batch_Job_Setting__mdt record CK_WalkInAchievedRateBatch
 *                  Process_All_Records__c = true  → all Assigned_User__c rows
 *                  Process_All_Records__c = false → Scope_Record_Id__c (Salesforce User Id)
 *                  Active__c = false → no records processed
 *
 *              Setup: Custom Metadata Types → Batch Job Settings → CK Walk-In Achieved Rate Batch
 *
 *              Run:
 *                  Integer size = CK_BatchJobSettingService.getBatchSize(
 *                      CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH);
 *                  Database.executeBatch(
 *                      new CK_WalkInAchievedRateBatch(Date.today().year(), Date.today().month()),
 *                      size);
 */
public with sharing class CK_WalkInAchievedRateBatch
        implements Database.Batchable<SObject>, Database.Stateful {

    private Integer currentYear;
    private Integer currentMonth;
    private Boolean processAllAssignedUsers;
    private Id filterUserId;
    private Boolean jobRunnable = true;

    private Map<Id, Decimal[]> accumulator = new Map<Id, Decimal[]>();

    public CK_WalkInAchievedRateBatch(Integer year, Integer month) {
        this(year, month, null);
    }

    /**
     * @param userFilter When non-null, Salesforce User Id — only that user's assignments (ignores CMDT for this run).
     */
    public CK_WalkInAchievedRateBatch(Integer year, Integer month, Id userFilter) {
        this.currentYear  = year;
        this.currentMonth = month;

        if (userFilter != null) {
            processAllAssignedUsers = false;
            filterUserId            = userFilter;
            jobRunnable             = true;
        } else {
            applyScopeFromSettings();
        }
    }

    private void applyScopeFromSettings() {
        CK_BatchJobSettingService.AssignedUserScope scope =
            CK_BatchJobSettingService.resolveAssignedUserScope(
                CK_BatchJobSettingService.WALK_IN_ACHIEVED_RATE_BATCH
            );

        jobRunnable             = scope.runnable;
        processAllAssignedUsers = scope.processAll;
        filterUserId            = scope.userId;

        if (!scope.active) {
            System.debug(
                LoggingLevel.WARN,
                'CK_WalkInAchievedRateBatch: Batch_Job_Setting__mdt Active__c is false. No records will be processed.'
            );
        }
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        if (!jobRunnable) {
            return Database.getQueryLocator(
                'SELECT Id FROM AssignedUserTargetRevenue__c WHERE Id = null'
            );
        }

        String query =
            'SELECT Assigned_User__c, ' +
            '       Walkin_Revenue__c, ' +
            '       AlBorgWalkInRevenueTarget__c, ' +
            '       AlMokhtabarWalkInRevenueTarget__c, ' +
            '       AlBorgScanWalkInRevenueTarget__c ' +
            'FROM AssignedUserTargetRevenue__c ' +
            'WHERE Month__c = :currentMonth ' +
            '  AND Year__c  = :currentYear';

        if (processAllAssignedUsers) {
            return Database.getQueryLocator(query);
        }

        if (filterUserId != null) {
            query += ' AND Assigned_User__r.User__c = :filterUserId';
            return Database.getQueryLocator(query);
        }

        return Database.getQueryLocator(
            'SELECT Id FROM AssignedUserTargetRevenue__c WHERE Id = null'
        );
    }

    public void execute(Database.BatchableContext bc, List<AssignedUserTargetRevenue__c> autrRows) {
        for (AssignedUserTargetRevenue__c autr : autrRows) {
            if (autr.Assigned_User__c == null) continue;

            if (!accumulator.containsKey(autr.Assigned_User__c)) {
                accumulator.put(autr.Assigned_User__c, new Decimal[]{ 0, 0 });
            }

            Decimal[] totals = accumulator.get(autr.Assigned_User__c);
            totals[0] += (autr.Walkin_Revenue__c                 != null ? autr.Walkin_Revenue__c                 : 0);
            totals[1] += (autr.AlBorgWalkInRevenueTarget__c      != null ? autr.AlBorgWalkInRevenueTarget__c      : 0)
                       + (autr.AlMokhtabarWalkInRevenueTarget__c != null ? autr.AlMokhtabarWalkInRevenueTarget__c : 0)
                       + (autr.AlBorgScanWalkInRevenueTarget__c  != null ? autr.AlBorgScanWalkInRevenueTarget__c  : 0);
        }
    }

    public void finish(Database.BatchableContext bc) {
        List<Assigned_User__c> toUpdate = new List<Assigned_User__c>();

        for (Id auId : accumulator.keySet()) {
            Decimal[] totals = accumulator.get(auId);
            Decimal rev  = totals[0];
            Decimal tgt  = totals[1];
            Decimal rate = (tgt != null && tgt > 0) ? (rev / tgt) * 100 : 0;

            toUpdate.add(new Assigned_User__c(
                Id                        = auId,
                WalkInRevenue_Total__c    = rev,
                WalkInTarget_Total__c     = tgt,
                UserWalkInAchievedRate__c = rate
            ));
        }

        if (!toUpdate.isEmpty()) {
            Database.update(toUpdate, false);
        }

        System.debug('CK_WalkInAchievedRateBatch finished. Updated ' + toUpdate.size() + ' Assigned_User__c records.');
    }
}