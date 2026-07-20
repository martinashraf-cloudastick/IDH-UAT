public class OpportunityAccountLinkBatch implements Database.Batchable<SObject> {

    public class BatchFilterException extends Exception {}

    // Constants
    private static final String DR_TYPE = '_Dr Lead';
    private static final String CORP_TYPE = '_Corporate Lead';
    private static final String HOSP_TYPE = '_Hospital lead';
    private static final String CLIN_TYPE = '_Clinic Lead';
    private static final String LAB_TYPE = '_Lab Lead';
    private static final String PART_TYPE = '_Partner Lead';
    private static final String WALKIN_TYPE = '_Walk-In';
    private static final String BRANCH_TYPE = '_Branch';

    // Suffix Map
    private static final Map<String, String> SUFFIX_MAP = new Map<String, String>{
        'Corporate' => CORP_TYPE,
        'Hospitals' => HOSP_TYPE,
        'Clinics' => CLIN_TYPE,
        'Lab' => LAB_TYPE,
        'Partnership' => PART_TYPE,
        'Walk-In' => WALKIN_TYPE
    };

    private Integer targetYear;
    private Integer targetMonth;

    /**
     * Default constructor - processes all unmapped LMS Visit Opportunities.
     */
    public OpportunityAccountLinkBatch() {}

    /**
     * Optional override filter - restricts scope to Opportunities whose VisitDate__c
     * falls within the supplied year/month.
     * @param year  4-digit year (required)
     * @param month Month 1-12 (required)
     */
    public OpportunityAccountLinkBatch(Integer year, Integer month) {
        System.debug('OpportunityAccountLinkBatch override filter - year: ' + year + ', month: ' + month);
        if (year == null) {
            throw new BatchFilterException('Year is required.');
        }
        if (month == null || month < 1 || month > 12) {
            throw new BatchFilterException('Month must be between 1 and 12.');
        }
        this.targetYear  = year;
        this.targetMonth = month;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('OpportunityAccountLinkBatch START - targetYear: ' + targetYear + ', targetMonth: ' + targetMonth);

        Id lmsVisitTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('LMS Visit').getRecordTypeId();

        String soql =
            'SELECT Id, branchId__c, doctorId__c, customerId__c, Company__c, Branch__c, ' +
            '       Doctor__c, Customer_Account_Type__c, Accounts_Mapped__c ' +
            'FROM Opportunity ' +
            'WHERE Accounts_Mapped__c != \'Yes\' ' +
            '  AND RecordTypeId = :lmsVisitTypeId ' +
            '  AND (Branch__c = null OR Company__c = null OR Doctor__c = null)';

        Date startDate;
        Date endDate;
        if (targetYear != null && targetMonth != null) {
            startDate = Date.newInstance(targetYear, targetMonth, 1);
            endDate   = startDate.addMonths(1);
            soql += ' AND VisitDate__c >= :startDate AND VisitDate__c < :endDate';
        }
        soql += ' ORDER BY branchId__c, doctorId__c, customerId__c, VisitDate__c ASC';

        System.debug('OpportunityAccountLinkBatch query: ' + soql);
        return Database.getQueryLocator(soql);
    }
    
    public void execute(Database.BatchableContext bc, List<Opportunity> scope) {
        Set<String> cleanIds = new Set<String>();
        List<Id> oppIds = new List<Id>(); // List is slightly faster than Set for SOQL binding if no dupes
        
        // 1. Harvest Clean IDs to query Accounts
        for (Opportunity opp : scope) {
            oppIds.add(opp.Id);
            if (String.isNotBlank(opp.branchId__c)) cleanIds.add(opp.branchId__c);
            if (String.isNotBlank(opp.doctorId__c)) cleanIds.add(opp.doctorId__c);
            if (String.isNotBlank(opp.customerId__c)) cleanIds.add(opp.customerId__c);
        }
        
        // 2. Fetch Accounts and Map by FULL External ID
        // Note: We query by 'Clean' ID but map by the 'Full' External ID (Clean + Suffix)
        // This allows direct lookup using the constructed keys later.
        Map<String, Account> accountsByExtId = new Map<String, Account>();
        
        if (!cleanIds.isEmpty()) {
            for (Account acc : [SELECT Id, External_Id__c, Region__c, Area__c, Sub_Company__c 
                                FROM Account 
                                WHERE External_Id_Clean__c IN :cleanIds]) {
                // We rely on External_Id__c being unique.
                // If there are duplicates, this will take the last one processed.
                if (acc.External_Id__c != null) {
                    accountsByExtId.put(acc.External_Id__c, acc);
                }
            }
        }
        
        // 3. Clean up previous error logs
        // It is efficient to delete old logs before processing to ensure the final state is accurate.
        delete [SELECT Id FROM Account_Link_Error_Log__c WHERE Opportunity__c IN :oppIds];
        
        List<Account_Link_Error_Log__c> errorLogList = new List<Account_Link_Error_Log__c>();
        List<Opportunity> oppsToUpdate = new List<Opportunity>();
        
        // 4. Processing Loop
        for (Opportunity opp : scope) {
            List<String> errors = new List<String>(); // Use list for cleaner message joining
            Boolean isSuccess = true;
            
            // --- Process Branch ---
            Account branchAcc = null;
            String branchDetails = null; // Stored for Company logic
            
            if (String.isNotBlank(opp.branchId__c)) {
                String branchKey = opp.branchId__c + BRANCH_TYPE;
                branchAcc = accountsByExtId.get(branchKey);
                
                if (branchAcc != null) {
                    opp.Branch__c = branchAcc.Id;
                    //opp.AccountId = branchAcc.Id;
                    
                    // Safely construct branch details, handling nulls to avoid "null" text in key
                    branchDetails = (branchAcc.Region__c != null ? branchAcc.Region__c : '') + '_' +
                        (branchAcc.Area__c != null ? branchAcc.Area__c : '') + '_' +
                        (branchAcc.Sub_Company__c != null ? branchAcc.Sub_Company__c : '');
                } else {
                    errors.add('Failed To find branch with external id: ' + branchKey);
                    isSuccess = false;
                }
            }
            
            // --- Process Doctor ---
            if (String.isNotBlank(opp.doctorId__c)) {
                String docKey = opp.doctorId__c + DR_TYPE;
                if (accountsByExtId.containsKey(docKey)) {
                    opp.Doctor__c = accountsByExtId.get(docKey).Id;
                } else {
                    errors.add('Failed to find doctor with external id: ' + docKey);
                    isSuccess = false;
                }
            }
            
            // --- Process Company/Customer ---
            if (String.isNotBlank(opp.customerId__c)) {
                if (branchDetails != null) {
                    String suffix = SUFFIX_MAP.containsKey(opp.Customer_Account_Type__c)
                        ? SUFFIX_MAP.get(opp.Customer_Account_Type__c)
                        : '';
                    
                    // Logic: Lab leads do not use branch details in the key, others do.
                    String lookupKey;
                    if (opp.Customer_Account_Type__c == 'Lab') {
                        lookupKey = opp.customerId__c + suffix;
                    } else {
                        lookupKey = opp.customerId__c + suffix + '_' + branchDetails;
                    }
                    
                    if (accountsByExtId.containsKey(lookupKey)) {
                        opp.Company__c = accountsByExtId.get(lookupKey).Id;
                    } else {
                        errors.add('Failed to find company with external id: ' + lookupKey);
                        isSuccess = false;
                    }
                } else {
                    errors.add('Failed to link company because related branch was not found or mapped.');
                    isSuccess = false;
                }
            }
            
            // --- Finalize Status ---
            if (!errors.isEmpty()) {
                opp.Accounts_Mapped__c = 'No';
                errorLogList.add(new Account_Link_Error_Log__c(
                    Opportunity__c = opp.Id,
                Error_Description__c = String.join(errors, '\n')
                    ));
            } else {
                opp.Accounts_Mapped__c = 'Yes';
            }
            
            // Always add to update list (to save status changes)
            oppsToUpdate.add(opp);
        }
        
        // 5. Commit Changes
        if (!errorLogList.isEmpty()) {
            Database.insert(errorLogList, false); // Allow partial success for logs
        }
        
        if (!oppsToUpdate.isEmpty()) {
            // Using Database.update with allOrNone=false prevents one bad record
            // from failing the whole batch chunk
            Database.update(oppsToUpdate, false);
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        System.debug('OpportunityAccountLinkBatch FINISH - chaining BatchUpdateProductTargetRevenue. targetYear=' +
            targetYear + ', targetMonth=' + targetMonth);
        try {
            Id chainedJobId;
            if (targetYear != null && targetMonth != null) {
                chainedJobId = Database.executeBatch(
                    new BatchUpdateProductTargetRevenue(targetYear, targetMonth), 50
                );
            } else {
                chainedJobId = Database.executeBatch(new BatchUpdateProductTargetRevenue(), 50);
            }
            System.debug('OpportunityAccountLinkBatch FINISH - enqueued BatchUpdateProductTargetRevenue jobId=' + chainedJobId);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR,
                'OpportunityAccountLinkBatch FINISH ERROR chaining BatchUpdateProductTargetRevenue: ' +
                e.getMessage() + ' | ' + e.getStackTraceString());
        }
    }
}