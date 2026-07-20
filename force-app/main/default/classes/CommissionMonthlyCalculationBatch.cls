/**
 * @deprecated This class has been split into two separate batches.
 *             Use CommissionRateCalculationBatch instead — it automatically
 *             chains to CommissionAmountUpdateBatch on completion.
 *
 *             This stub is kept only to prevent compile errors in any existing
 *             scheduled jobs or Anonymous Apex that reference this class name.
 *             Remove once all references have been updated.
 */
global with sharing class CommissionMonthlyCalculationBatch implements Database.Batchable<sObject>{
    
    public Integer currentYear;
    public Integer currentMonth;
    
    public CommissionMonthlyCalculationBatch() {
        this(null, null);
    }
    
    public CommissionMonthlyCalculationBatch(Integer year, Integer month) {
        Date today   = Date.today();
        currentMonth = month != null ? month : today.month();
        currentYear  = year  != null ? year  : today.year();
    }
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        // Delegate to the replacement batch
        //  return new CommissionRateCalculationBatch(currentYear, currentMonth).start(BC);
        return Database.getQueryLocator('SELECT Id FROM User WHERE Id = null'); // No-op query to satisfy return type
    }
    
    public void execute(Database.BatchableContext BC, List<sObject> scope) {
        // No-op — logic has moved to CommissionRateCalculationBatch + CommissionAmountUpdateBatch
    }
    
    public void finish(Database.BatchableContext BC) {
        // Launch the new two-batch pipeline instead
        //    Database.executeBatch(new CommissionRateCalculationBatch(currentYear, currentMonth), 10);
    }
    
}