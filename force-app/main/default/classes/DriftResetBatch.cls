/**
 * @description Step 0 of the controlled allocation chain. For opps flagged TF_Needs_Relink__c,
 * nulls ONLY the lookups whose linkage code no longer matches the linked account's External_Id__c,
 * and marks the opp Accounts_Mapped__c='No' so OpportunityAccountLinkBatch re-resolves it, then
 * clears the flag.
 *
 * Normally the opp is already 'Not Allocated' (the upsert flipped + de-allocated it). But
 * AllocateAccountRevenueBatch has a SECOND entry point (BatchUpdateProductAssignedUsers.finish),
 * so an opp can be re-allocated onto the stale lookup before this batch runs. To stay correct, if a
 * drifted opp is still 'Allocated' we flip it to 'Not Allocated' IN THE SAME UPDATE as the null —
 * deAllocateAccountRevenue then reverses it from the OLD (stale) account via oldMap. Under the
 * confirmed flip invariant the amount is exactly what was allocated, so no residue/double-count.
 * Chains the link batch in finish().
 */
public without sharing class DriftResetBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('DriftResetBatch START');
        return Database.getQueryLocator([
            SELECT Id, doctorId__c, branchId__c, customerId__c, Customer_Account_Type__c,
                   Doctor__c, Branch__c, Company__c,
                   Doctor__r.External_Id__c, Branch__r.External_Id__c, Company__r.External_Id__c,
                   Revenue_Allocated__c, Accounts_Mapped__c, TF_Needs_Relink__c
            FROM Opportunity
            WHERE TF_Needs_Relink__c = true AND RecordType.Name = 'Lms Visit'
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Opportunity> scope) {
        System.debug('DriftResetBatch execute - scope size: ' + (scope == null ? 0 : scope.size()));
        if (scope == null || scope.isEmpty()) return;

        List<Opportunity> toUpdate = new List<Opportunity>();
        for (Opportunity opp : scope) {
            // Evaluate all three drift checks BEFORE nulling any lookup. isCompanyDrifted() consults
            // isBranchDrifted(), which short-circuits to false once Branch__c is null — so nulling
            // Branch__c first would hide a branch-driven company drift (the non-Lab company key embeds
            // branch detail). Snapshot the verdicts first, then null.
            Boolean doctorDrifted  = LinkDriftEvaluator.isDoctorDrifted(opp);
            Boolean branchDrifted  = LinkDriftEvaluator.isBranchDrifted(opp);
            Boolean companyDrifted = LinkDriftEvaluator.isCompanyDrifted(opp);
            Boolean nulled = false;
            if (doctorDrifted)  { opp.Doctor__c  = null; nulled = true; }
            if (branchDrifted)  { opp.Branch__c  = null; nulled = true; }
            if (companyDrifted) { opp.Company__c = null; nulled = true; }
            if (nulled) {
                // Edge case: opp got re-allocated onto the stale lookup before we ran (second
                // allocate entry point). Flip + null in the SAME update so deAllocateAccountRevenue
                // (oldMap) removes it from the OLD account before the lookup is lost.
                if (opp.Revenue_Allocated__c == 'Allocated') opp.Revenue_Allocated__c = 'Not Allocated';
                opp.Accounts_Mapped__c = 'No';
            }
            opp.TF_Needs_Relink__c = false;
            toUpdate.add(opp);
        }

        try {
            for (Database.SaveResult sr : Database.update(toUpdate, false)) {
                if (!sr.isSuccess()) {
                    for (Database.Error err : sr.getErrors()) {
                        System.debug(LoggingLevel.ERROR, 'DriftResetBatch update failed: ' + err.getMessage());
                    }
                }
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'DriftResetBatch execute ERROR: ' + e.getMessage() + ' | ' + e.getStackTraceString());
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('DriftResetBatch finish - chaining OpportunityAccountLinkBatch: ' + bc.getJobId());
        if (Test.isRunningTest()) return; // keep tests isolated to DriftReset (don't run the whole chain)
        try {
            Id jobId = Database.executeBatch(new OpportunityAccountLinkBatch(), 100);
            System.debug('DriftResetBatch finish - enqueued OpportunityAccountLinkBatch jobId=' + jobId);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'DriftResetBatch finish ERROR: ' + e.getMessage());
        }
    }
}