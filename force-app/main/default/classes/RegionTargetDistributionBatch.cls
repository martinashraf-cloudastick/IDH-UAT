public class RegionTargetDistributionBatch implements Database.Batchable<SObject>, Database.Stateful {
    
    private String subCompany;
    private String targetType;
    private String branchTargetField;
    private String revenueField;
    private Map<String, Decimal> areaToNewTarget;
    private Map<String, Decimal> areaToTotalLastYear;
    private Map<Id, Decimal> accountToLastYearRevenue;
    private Map<Id, Decimal> accountToLastYearWalkinRevenue;
    private Map<Id, Decimal> accountToLastYearCorporateRevenue;
    private Integer totalRecordsProcessed;
    private Integer totalRecordsUpdated;
    private List<String> errors;
    
    private static final Integer currentYear = Date.today().year();
    private static final Integer lastYear = Date.today().year() - 1;
    
    public RegionTargetDistributionBatch(Map<String, Decimal> areaToNewTarget, String subCompany, String targetType) {
        this.areaToNewTarget = areaToNewTarget;
        this.subCompany = subCompany;
        this.targetType = targetType;
        this.branchTargetField = RegionPlanningController.getTargetFieldName(subCompany, targetType);
        this.revenueField = RegionPlanningController.getRevenueFieldName(subCompany, targetType);
        this.areaToTotalLastYear = new Map<String, Decimal>();
        this.accountToLastYearRevenue = new Map<Id, Decimal>();
        this.accountToLastYearWalkinRevenue = new Map<Id, Decimal>();
        this.accountToLastYearCorporateRevenue = new Map<Id, Decimal>();
        this.totalRecordsProcessed = 0;
        this.totalRecordsUpdated = 0;
        this.errors = new List<String>();
        
        // Pre-calculate last year revenue totals per area
        calculateLastYearRevenues();
    }
    
    private void calculateLastYearRevenues() {
        Set<String> areaNames = areaToNewTarget.keySet();
        
        String branchLastYearQuery =
            'SELECT Account__c, Account__r.Name, Account__r.Area__c, ' + revenueField + ', Walkin_Revenue__c, Corporate_Revenue__c ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Type__c = \'Year\' ' +
            'AND Year__c = :lastYear ' +
            'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
            'AND Account__r.Sub_Company__c = :subCompany ' +
            'AND Account__r.Area__c IN :areaNames';
        
        List<AccountTargetRevenue__c> branchLastYearRecords = Database.query(branchLastYearQuery);
        
        for (AccountTargetRevenue__c record : branchLastYearRecords) {
            String areaName = record.Account__r.Area__c;
            Decimal lastYearRev = (Decimal)record.get(revenueField);
            if (lastYearRev != null) {
                if (!areaToTotalLastYear.containsKey(areaName)) {
                    areaToTotalLastYear.put(areaName, 0);
                }
                areaToTotalLastYear.put(areaName, areaToTotalLastYear.get(areaName) + lastYearRev);
                accountToLastYearRevenue.put(record.Account__c, lastYearRev);
            }
            // Store walkin and corporate revenue for later split calculation
            if (record.Walkin_Revenue__c != null) {
                accountToLastYearWalkinRevenue.put(record.Account__c, record.Walkin_Revenue__c);
            }
            if (record.Corporate_Revenue__c != null) {
                accountToLastYearCorporateRevenue.put(record.Account__c, record.Corporate_Revenue__c);
            }
        }
    }
    
    public Database.QueryLocator start(Database.BatchableContext bc) {
        Set<String> areaNames = areaToNewTarget.keySet();
        
        String query =
            'SELECT Id, Account__c, Account__r.Name, Account__r.Area__c, ' + branchTargetField + ' ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Type__c = \'Year\' ' +
            'AND Year__c = :currentYear ' +
            'AND Account__r.Record_Type_Name__c = \'Branch\' ' +
            'AND Account__r.Sub_Company__c = :subCompany ' +
            'AND Account__r.Area__c IN :areaNames';
        
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext bc, List<AccountTargetRevenue__c> scope) {
        List<AccountTargetRevenue__c> recordsToUpdate = new List<AccountTargetRevenue__c>();
        
        // Collect all year ATR IDs to query monthly records
        Set<Id> yearAtrIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : scope) {
            yearAtrIds.add(atr.Id);
        }
        
        // Query last year ATRs for the same accounts to get monthly records
        Set<Id> accountIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : scope) {
            accountIds.add(atr.Account__c);
        }
        
        // Get last year yearly ATRs
        String lastYearQuery =
            'SELECT Id, Account__c ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Type__c = \'Year\' ' +
            'AND Year__c = :lastYear ' +
            'AND Account__c IN :accountIds';
        List<AccountTargetRevenue__c> lastYearAtrs = Database.query(lastYearQuery);
        
        Map<Id, Id> accountToLastYearAtrId = new Map<Id, Id>();
        Set<Id> lastYearAtrIds = new Set<Id>();
        for (AccountTargetRevenue__c atr : lastYearAtrs) {
            accountToLastYearAtrId.put(atr.Account__c, atr.Id);
            lastYearAtrIds.add(atr.Id);
        }
        
        // Combine all year ATR IDs for monthly query
        Set<Id> allYearAtrIds = new Set<Id>();
        allYearAtrIds.addAll(yearAtrIds);
        allYearAtrIds.addAll(lastYearAtrIds);
        
        // Query monthly ATRs for both years
        String monthAtrsQuery =
            'SELECT Id, Month__c, Year__c, ' + revenueField + ', Walkin_Revenue__c, Corporate_Revenue__c, Yearly_Account_Revenue__c ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Yearly_Account_Revenue__c IN :allYearAtrIds ' +
            'AND Month__c != null';
        List<AccountTargetRevenue__c> monthAtrs = Database.query(monthAtrsQuery);
        
        // Build map of yearly ATR Id -> list of monthly ATRs
        Map<Id, List<AccountTargetRevenue__c>> yearAtrToMonthAtrs = new Map<Id, List<AccountTargetRevenue__c>>();
        for (AccountTargetRevenue__c atr : monthAtrs) {
            if (!yearAtrToMonthAtrs.containsKey(atr.Yearly_Account_Revenue__c)) {
                yearAtrToMonthAtrs.put(atr.Yearly_Account_Revenue__c, new List<AccountTargetRevenue__c>());
            }
            yearAtrToMonthAtrs.get(atr.Yearly_Account_Revenue__c).add(atr);
        }
        
        // First pass: identify new branches (no last year revenue) and sum their existing targets per area
        Map<String, Decimal> batchAreaPreserved = new Map<String, Decimal>();
        Set<Id> newBranchAtrIds = new Set<Id>();
        
        for (AccountTargetRevenue__c atr : scope) {
            Decimal branchLastYear = accountToLastYearRevenue.get(atr.Account__c);
            if (branchLastYear == null || branchLastYear == 0) {
                newBranchAtrIds.add(atr.Id);
                String areaName = atr.Account__r.Area__c;
                Decimal existingTarget = (Decimal)atr.get(branchTargetField);
                if (existingTarget == null) {
                    existingTarget = 0;
                }
                if (!batchAreaPreserved.containsKey(areaName)) {
                    batchAreaPreserved.put(areaName, 0);
                }
                batchAreaPreserved.put(areaName, batchAreaPreserved.get(areaName) + existingTarget);
                System.debug('New branch preserved - Account: ' + atr.Account__r.Name + ', Area: ' + areaName + ', Target: ' + existingTarget);
            }
        }
        
        // Second pass: distribute targets, skipping new branches
        for (AccountTargetRevenue__c atr : scope) {
            totalRecordsProcessed++;
            
            // Skip new branches — keep their existing target unchanged
            if (newBranchAtrIds.contains(atr.Id)) {
                System.debug('Skipping new branch ATR: ' + atr.Id + ' for Account: ' + atr.Account__r.Name);
                continue;
            }
            
            String areaName = atr.Account__r.Area__c;
            Decimal areaNewTarget = areaToNewTarget.get(areaName);
            if (areaNewTarget == null) {
                areaNewTarget = 0;
            }
            Decimal preserved = batchAreaPreserved.containsKey(areaName) ? batchAreaPreserved.get(areaName) : 0;
            Decimal distributableTarget = areaNewTarget - preserved;
            
            Decimal areaTotalLastYear = areaToTotalLastYear.get(areaName);
            Decimal branchLastYear = accountToLastYearRevenue.get(atr.Account__c);
            
            Decimal newBranchTarget = 0;
            if (areaTotalLastYear != null && areaTotalLastYear > 0 && branchLastYear != null && distributableTarget > 0) {
                // Branch new target = (branch last year share in area) * distributable target
                newBranchTarget = (branchLastYear / areaTotalLastYear) * distributableTarget;
            }
            
            System.debug('Branch target distribution - Account: ' + atr.Account__r.Name + ', Area: ' + areaName +
                ', AreaTarget: ' + areaNewTarget + ', Preserved: ' + preserved + ', Distributable: ' + distributableTarget +
                ', NewBranchTarget: ' + newBranchTarget);
            
            atr.put(branchTargetField, newBranchTarget);
            
            // Distribute targets into Walkin and Corporate using static function
            AnnualBranchPlanning.applyWalkinCorporateSplit(
                atr,
            newBranchTarget,
            branchLastYear,
            accountToLastYearWalkinRevenue.get(atr.Account__c),
            accountToLastYearCorporateRevenue.get(atr.Account__c),
            targetType
                );
            
            recordsToUpdate.add(atr);
            
            // Distribute to monthly records
            Id lastYearAtrId = accountToLastYearAtrId.get(atr.Account__c);
            if (lastYearAtrId != null &&
                yearAtrToMonthAtrs.containsKey(lastYearAtrId) &&
            yearAtrToMonthAtrs.containsKey(atr.Id)) {
                
                List<AccountTargetRevenue__c> lastYearMonthAtrs = yearAtrToMonthAtrs.get(lastYearAtrId);
                List<AccountTargetRevenue__c> currentYearMonthAtrs = yearAtrToMonthAtrs.get(atr.Id);
                
                List<AccountTargetRevenue__c> updatedMonthlyRecords = AnnualBranchPlanning.distributeMonthlyTargets(
                    lastYearMonthAtrs,
                currentYearMonthAtrs,
                newBranchTarget,
                branchLastYear,
                revenueField,
                branchTargetField,
                targetType
                    );
                recordsToUpdate.addAll(updatedMonthlyRecords);
            }
        }
        
        if (!recordsToUpdate.isEmpty()) {
            List<Database.SaveResult> results = Database.update(recordsToUpdate, false);
            
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].isSuccess()) {
                    totalRecordsUpdated++;
                } else {
                    for (Database.Error err : results[i].getErrors()) {
                        errors.add('Error updating record ' + recordsToUpdate[i].Id + ': ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        System.debug('Region Target Distribution Batch completed.');
        System.debug('Total records processed: ' + totalRecordsProcessed);
        System.debug('Total records updated: ' + totalRecordsUpdated);
        
        if (!errors.isEmpty()) {
            System.debug('Errors encountered: ' + errors.size());
            for (String error : errors) {
                System.debug(error);
            }
        }
        
        // Optionally send email notification
        AsyncApexJob job = [SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedBy.Email
                           FROM AsyncApexJob WHERE Id = :bc.getJobId()];
        
        String subject = 'Region Target Distribution Batch ' + job.Status;
        String body = 'The Region Target Distribution batch job has completed.\n\n' +
            'Status: ' + job.Status + '\n' +
            'Records Processed: ' + totalRecordsProcessed + '\n' +
            'Records Updated: ' + totalRecordsUpdated + '\n' +
            'Errors: ' + errors.size() + '\n';
        
        if (!errors.isEmpty()) {
            body += '\nError Details:\n';
            Integer errorCount = Math.min(errors.size(), 10); // Limit to first 10 errors
            for (Integer i = 0; i < errorCount; i++) {
                body += '- ' + errors[i] + '\n';
            }
            if (errors.size() > 10) {
                body += '... and ' + (errors.size() - 10) + ' more errors.';
            }
        }
        
        // Send email to job creator
        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(new String[] { job.CreatedBy.Email });
        email.setSubject(subject);
        email.setPlainTextBody(body);
        
        try {
            Messaging.sendEmail(new Messaging.SingleEmailMessage[] { email });
        } catch (Exception e) {
            System.debug('Failed to send completion email: ' + e.getMessage());
        }
    }
}