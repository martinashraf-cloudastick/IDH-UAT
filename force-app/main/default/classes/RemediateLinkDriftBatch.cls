/**
 * @description ONE-TIME remediation of opps that drifted before the prevention trigger existed.
 * Streams LMS Visit opps (optionally bounded by VisitDate__c year/month to limit scope), detects
 * drift via LinkDriftEvaluator, and for each drifted opp: if currently 'Allocated', flips to
 * 'Not Allocated' (so deAllocateAccountRevenue reverses it from the OLD account via oldMap) AND
 * nulls the drifted lookup IN THE SAME UPDATE, then marks Accounts_Mapped__c='No'. Chains
 * OpportunityAccountLinkBatch in finish() to re-link, after which allocation re-homes the revenue.
 * Use a modest chunk size (callers pass 50) because the flip triggers ATR DML in-transaction.
 */
public without sharing class RemediateLinkDriftBatch implements Database.Batchable<SObject> {

    private final Integer targetYear;
    private final Integer targetMonth;
    private final Date rangeStart;
    private final Date rangeEnd;

    /** Remediate all mapped LMS Visit opps. */
    public RemediateLinkDriftBatch() {
        this.targetYear = null;
        this.targetMonth = null;
        this.rangeStart = null;
        this.rangeEnd = null;
    }

    /** Remediate only opps with VisitDate__c in the given year/month (bounds scope). */
    public RemediateLinkDriftBatch(Integer year, Integer month) {
        this.targetYear = year;
        this.targetMonth = month;
        this.rangeStart = null;
        this.rangeEnd = null;
    }

    /**
     * @description Remediate only opps whose VisitDate__c falls within [rangeStart, rangeEnd]
     * (both inclusive). Use for a multi-month window — e.g. a quarter — in a single run, instead of
     * looping the (year, month) constructor month by month. finish() chains the UNBOUNDED link batch
     * (identical to the no-arg run) so every flipped opp is re-linked regardless of month; the
     * range only bounds the remediation scan itself. Keep ranges sensible at production volume.
     * @param rangeStart inclusive lower VisitDate__c bound
     * @param rangeEnd   inclusive upper VisitDate__c bound
     */
    public RemediateLinkDriftBatch(Date rangeStart, Date rangeEnd) {
        this.targetYear = null;
        this.targetMonth = null;
        this.rangeStart = rangeStart;
        this.rangeEnd = rangeEnd;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('RemediateLinkDriftBatch START - year=' + targetYear + ' month=' + targetMonth
            + ' rangeStart=' + rangeStart + ' rangeEnd=' + rangeEnd);
        String soql =
            'SELECT Id, doctorId__c, branchId__c, customerId__c, Customer_Account_Type__c, ' +
            '       Doctor__c, Branch__c, Company__c, ' +
            '       Doctor__r.External_Id__c, Branch__r.External_Id__c, Company__r.External_Id__c, ' +
            '       Revenue_Allocated__c, Accounts_Mapped__c ' +
            'FROM Opportunity ' +
            'WHERE RecordType.Name = \'Lms Visit\' AND Accounts_Mapped__c = \'Yes\'';
        // Bind variables below resolve against these in-scope locals at getQueryLocator() time.
        Date startDate;
        Date endDate;
        if (targetYear != null && targetMonth != null) {
            startDate = Date.newInstance(targetYear, targetMonth, 1);
            endDate = startDate.addMonths(1);
            soql += ' AND VisitDate__c >= :startDate AND VisitDate__c < :endDate'; // [start, nextMonth)
        } else if (rangeStart != null && rangeEnd != null) {
            startDate = rangeStart;
            endDate = rangeEnd;
            soql += ' AND VisitDate__c >= :startDate AND VisitDate__c <= :endDate'; // [start, end] inclusive
        }
        return Database.getQueryLocator(soql);
    }

    public void execute(Database.BatchableContext bc, List<Opportunity> scope) {
        if (scope == null || scope.isEmpty()) return;
        List<Opportunity> toUpdate = new List<Opportunity>();
        for (Opportunity opp : scope) {
            // Evaluate all three drift checks BEFORE nulling any lookup. isCompanyDrifted() consults
            // isBranchDrifted(), which short-circuits to false once Branch__c is null — so nulling
            // Branch__c first would hide a branch-driven company drift. Snapshot the verdicts first.
            Boolean doctorDrifted  = LinkDriftEvaluator.isDoctorDrifted(opp);
            Boolean branchDrifted  = LinkDriftEvaluator.isBranchDrifted(opp);
            Boolean companyDrifted = LinkDriftEvaluator.isCompanyDrifted(opp);
            Boolean nulled = false;
            if (doctorDrifted)  { opp.Doctor__c  = null; nulled = true; }
            if (branchDrifted)  { opp.Branch__c  = null; nulled = true; }
            if (companyDrifted) { opp.Company__c = null; nulled = true; }
            if (!nulled) continue; // not drifted — leave untouched
            // Flip + null in the SAME update so deAllocateAccountRevenue (oldMap) hits the OLD account.
            if (opp.Revenue_Allocated__c == 'Allocated') opp.Revenue_Allocated__c = 'Not Allocated';
            opp.Accounts_Mapped__c = 'No';
            toUpdate.add(opp);
        }
        if (toUpdate.isEmpty()) return;
        try {
            for (Database.SaveResult sr : Database.update(toUpdate, false)) {
                if (!sr.isSuccess()) {
                    for (Database.Error err : sr.getErrors()) {
                        System.debug(LoggingLevel.ERROR, 'RemediateLinkDriftBatch update failed: ' + err.getMessage());
                    }
                }
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'RemediateLinkDriftBatch execute ERROR: ' + e.getMessage() + ' | ' + e.getStackTraceString());
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('RemediateLinkDriftBatch finish - chaining OpportunityAccountLinkBatch: ' + bc.getJobId());
        if (Test.isRunningTest()) return; // keep tests isolated
        try {
            // Propagate the same year/month bound to the chained link batch so a "one month"
            // remediation does NOT relink/allocate the whole org (OpportunityAccountLinkBatch
            // forwards the bound to its own product/account chain).
            if (targetYear != null && targetMonth != null) {
                Database.executeBatch(new OpportunityAccountLinkBatch(targetYear, targetMonth), 100);
            } else {
                Database.executeBatch(new OpportunityAccountLinkBatch(), 100);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'RemediateLinkDriftBatch finish ERROR: ' + e.getMessage());
        }
    }
}