global without sharing class AllocateAccountRevenueBatch implements Database.Batchable<SObject>{
    
    public class BatchFilterException extends Exception {}
    
    private Integer targetYear;
    private Integer targetMonth;
    
    /**
     * Default constructor - processes all unallocated LMS Visit Opportunities
     * whose Branch/Company/Doctor have been fully linked (Accounts_Mapped__c = 'Yes').
     * Partially-mapped opportunities are skipped to prevent irreversible partial allocation.
     */
    public AllocateAccountRevenueBatch() {}
    
    /**
     * Optional override filter - restricts scope to fully-mapped Opportunities whose
     * VisitDate__c falls within the supplied year/month.
     * @param year  4-digit year (required)
     * @param month Month 1-12 (required)
     */
    public AllocateAccountRevenueBatch(Integer year, Integer month) {
        System.debug('AllocateAccountRevenueBatch override filter - year: ' + year + ', month: ' + month);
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
        System.debug('AllocateAccountRevenueBatch START - targetYear: ' + targetYear + ', targetMonth: ' + targetMonth);
        
        // OLIs are intentionally NOT subqueried here: with ~600k unallocated parents,
        // a child-relationship subquery makes the QueryLocator unstreamable and the
        // framework burns the entire async-CPU budget assembling the first chunk before
        // execute() ever runs. Children are re-queried per chunk inside execute().
        String soql =
            'SELECT Id, Doctor__c, Company__c, Branch__c, Amount, ' +
            '       Revenue_Type__c, VisitDate__c, companyId__c, ' +
            '       Revenue_Allocated__c, finalValue__c, Opportunity_Line_Items_Count__c ' +
            'FROM Opportunity ' +
            'WHERE Revenue_Allocated__c = \'Not Allocated\' ' +
            '  AND Accounts_Mapped__c = \'Yes\' ' +
            '  AND RecordType.Name = \'Lms Visit\'';
        
        Date startDate;
        Date endDate;
        if (targetYear != null && targetMonth != null) {
            startDate = Date.newInstance(targetYear, targetMonth, 1);
            endDate   = startDate.addMonths(1);
            soql += ' AND VisitDate__c >= :startDate AND VisitDate__c < :endDate';
        }
        soql += ' ORDER BY Company__c, Branch__c, Doctor__c, VisitDate__c ASC';
        
        System.debug('AllocateAccountRevenueBatch query: ' + soql);
        return Database.getQueryLocator(soql);
    }
    
    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        List<Opportunity> oppList = (List<Opportunity>)scope;
        System.debug('Executing batch for ' + oppList.size() + ' Opportunity records.');
        if(oppList.isEmpty()){
            System.debug('>>> No records to process in execute method');
            return;
        }

        Map<Id, List<OpportunityLineItem>> olisByOpp = loadOpportunityLineItems(oppList);
        Map<String, AccountTargetRevenue__c> accountTargetRevenueMap = findMissingAccountTargetRevenue(oppList);
        updateAccountRevenue(oppList, olisByOpp, accountTargetRevenueMap);
    }

    private static Map<Id, List<OpportunityLineItem>> loadOpportunityLineItems(List<Opportunity> oppList){
        Map<Id, List<OpportunityLineItem>> olisByOpp = new Map<Id, List<OpportunityLineItem>>();
        if (oppList == null || oppList.isEmpty()) return olisByOpp;
        Set<Id> oppIds = (new Map<Id, Opportunity>(oppList)).keySet();
        for (OpportunityLineItem oli : [
            SELECT Id, OpportunityId, final_Value__c, Quantity, Product2Id, Product2.Product_Type__c
            FROM OpportunityLineItem
            WHERE OpportunityId IN :oppIds
        ]) {
            List<OpportunityLineItem> bucket = olisByOpp.get(oli.OpportunityId);
            if (bucket == null) {
                bucket = new List<OpportunityLineItem>();
                olisByOpp.put(oli.OpportunityId, bucket);
            }
            bucket.add(oli);
        }
        System.debug('loadOpportunityLineItems - opps=' + oppIds.size() + ' opps_with_OLIs=' + olisByOpp.size());
        return olisByOpp;
    }
    private static Map<String, AccountTargetRevenue__c> findMissingAccountTargetRevenue(List<Opportunity> oppList){
        System.debug('Finding missing Account Target Revenue records for ' + oppList.size() + ' Opportunity records.');
        if(oppList.isEmpty()){return new Map<String, AccountTargetRevenue__c>();}
        
        Set<Id> accountIds = new Set<Id>();
        Set<String> accountTrKeys = new Set<String>();
        Set<Decimal> yearIds = new Set<Decimal>();
        Set<Decimal> monthIds = new Set<Decimal>();
        for(Opportunity opp : oppList){
            if(opp.finalValue__c == null){continue;}
            Decimal year = opp.VisitDate__c.year();
            Decimal month = opp.VisitDate__c.month();
            if(opp.Doctor__c != null){
                accountIds.add(opp.Doctor__c);
                accountTrKeys.add(String.valueOf(opp.Doctor__c) + '_' + String.valueOf(year) + '_' + String.valueOf(month));
                yearIds.add(year);
                monthIds.add(month);
            }
            if(opp.Company__c != null){
                accountIds.add(opp.Company__c);
                accountTrKeys.add(String.valueOf(opp.Company__c) + '_' + String.valueOf(year) + '_' + String.valueOf(month));
                yearIds.add(year);
                monthIds.add(month);
            }
            if(opp.Branch__c != null){
                accountIds.add(opp.Branch__c);
                accountTrKeys.add(String.valueOf(opp.Branch__c) + '_' + String.valueOf(year) + '_' + String.valueOf(month));
                yearIds.add(year);
                monthIds.add(month);
            }
        }
        
        List<AccountTargetRevenue__c> accountTargetRevenue = [ SELECT Id , Total_Revenue__c,
        Account__c , Year__c , Month__c , Type__c , 
        Corporate_Revenue__c ,Walkin_Revenue__c ,AlBorg_Revenue__c,
        AlMokhtabar_Revenue__c,AlBorgscan_Revenue__c, Number_of_Visits__c, Number_of_Tests__c, AlMokhtabarNumberofvisits__c,AlMokhtabarNumberofTests__c,AlBorgNumberofTests__c,AlBorgNumberofVisits__c,AlBorgscanNumberofTests__c,AlBorgscanNumberofVisits__c,
        TotalWalkInVisits__c, TotalWalkInTests__c, TotalCorporateVisits__c, TotalCorporateTests__c,
        AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c,
        AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c,
        AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c,
        AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c,
        AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c,
        AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c
        FROM AccountTargetRevenue__c WHERE Account__c IN :accountIds AND Type__c = 'Month' AND Year__c IN :yearIds And Month__c IN :monthIds];
        Map<String, AccountTargetRevenue__c> accountTargetRevenueMap = new Map<String, AccountTargetRevenue__c>();
        for(AccountTargetRevenue__c ptr : accountTargetRevenue){
            String key = String.valueOf(ptr.Account__c) + '_' + String.valueOf(ptr.Year__c) + '_' + String.valueOf(ptr.Month__c);
            accountTargetRevenueMap.put(key, ptr);
        }
        Set<String> missingAccountTargetRevenue = new Set<String>();
        Set<String> idYearRecords = new Set<String>();
        for(String key : accountTrKeys){
            List<String> keyParts = key.split('_');
            Id accountId = keyParts[0];
            Integer year = Integer.valueOf(keyParts[1]);
            String idYear = accountId+'_'+year;
            if(!accountTargetRevenueMap.containsKey(key) && !idYearRecords.contains(idYear)){
                missingAccountTargetRevenue.add(key);
                idYearRecords.add(idYear);
            }
        }
        if(missingAccountTargetRevenue.isEmpty()){
            return accountTargetRevenueMap;
        }
        List<AccountTargetRevenue__c> toInsert = createMissingAccountTargetRevenue(missingAccountTargetRevenue);
        for(AccountTargetRevenue__c ptr : toInsert){
            String key = String.valueOf(ptr.Account__c) + '_' + String.valueOf(ptr.Year__c) + '_' + String.valueOf(ptr.Month__c);
            accountTargetRevenueMap.put(key, ptr);
        }
        return accountTargetRevenueMap;
        
    }
    
    private static List<AccountTargetRevenue__c> createMissingAccountTargetRevenue(Set<String> missingAccountTargetRevenue){
        System.debug('Creating missing Account Target Revenue records for ' + missingAccountTargetRevenue.size() + ' records.');
        if(missingAccountTargetRevenue.isEmpty()){
            return new List<AccountTargetRevenue__c>();
        }
        
        String[] monthNames = new String[]{'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'};
        
        List<AccountTargetRevenue__c> yearlyRecords = new List<AccountTargetRevenue__c>();
        Map<Id, AccountTargetRevenue__c> accountToYearRecord = new Map<Id, AccountTargetRevenue__c>();
        
        for(String compositeKey : missingAccountTargetRevenue){
            List<String> keyParts = compositeKey.split('_');
            Id accountId = keyParts[0];
            Integer year = Integer.valueOf(keyParts[1]);
            Integer month = Integer.valueOf(keyParts[2]);
            
            AccountTargetRevenue__c yearRecord = new AccountTargetRevenue__c(
                Name = String.valueOf(year),
            Account__c = accountId,
            Year__c = year,
            Type__c = 'Year',
            Total_Revenue__c = 0,
            Walkin_Revenue__c = 0,
            Corporate_Revenue__c = 0,
            AlBorg_Revenue__c = 0,
            AlMokhtabar_Revenue__c = 0,
            AlBorgscan_Revenue__c = 0,
            TotalWalkInVisits__c = 0,
            TotalWalkInTests__c = 0,
            TotalCorporateVisits__c = 0,
            TotalCorporateTests__c = 0,
            AlMokhtabarWalkInRevenue__c = 0,
            AlMokhtabarWalkInVisits__c = 0,
            AlMokhtabarWalkInTests__c = 0,
            AlMokhtabarCorporateRevenue__c = 0,
            AlMokhtabarCorporateVisits__c = 0,
            AlMokhtabarCorporateTests__c = 0,
            AlBorgWalkInRevenue__c = 0,
            AlBorgWalkInVisits__c = 0,
            AlBorgWalkInTests__c = 0,
            AlBorgCorporateRevenue__c = 0,
            AlBorgCorporateVisits__c = 0,
            AlBorgCorporateTests__c = 0,
            AlBorgScanWalkInRevenue__c = 0,
            AlBorgScanWalkInVisits__c = 0,
            AlBorgScanWalkInTests__c = 0,
            AlBorgScanCorporateRevenue__c = 0,
            AlBorgScanCorporateVisits__c = 0,
            AlBorgScanCorporateTests__c = 0
                );
            yearlyRecords.add(yearRecord);
            accountToYearRecord.put(accountId, yearRecord);
        }
        
        try {
            insert yearlyRecords;
        } catch (Exception e) {
            System.debug('Error creating yearly Account Target Revenue records: ' + e.getMessage());
        }
        
        List<AccountTargetRevenue__c> monthlyRecords = new List<AccountTargetRevenue__c>();
        
        for(String compositeKey : missingAccountTargetRevenue){
            List<String> keyParts = compositeKey.split('_');
            Id accountId = keyParts[0];
            Integer year = Integer.valueOf(keyParts[1]);
            Integer month = Integer.valueOf(keyParts[2]);
            System.debug('Missingkey -->>' + keyParts);
            
            AccountTargetRevenue__c yearRecord = accountToYearRecord.get(accountId);
            
            for(Integer i = 1; i <= 12; i++){
                AccountTargetRevenue__c monthRecord = new AccountTargetRevenue__c(
                    Name = String.valueOf(year) + ' ' + monthNames[i - 1],
                Account__c = accountId,
                Year__c = year,
                Month__c = i,
                Type__c = 'Month',
                Total_Revenue__c = 0,
                Yearly_Account_Revenue__c = yearRecord.Id,
                Walkin_Revenue__c = 0,
                Corporate_Revenue__c = 0,
                AlBorg_Revenue__c = 0,
                AlMokhtabar_Revenue__c = 0,
                AlBorgscan_Revenue__c = 0,
                TotalWalkInVisits__c = 0,
                TotalWalkInTests__c = 0,
                TotalCorporateVisits__c = 0,
                TotalCorporateTests__c = 0,
                AlMokhtabarWalkInRevenue__c = 0,
                AlMokhtabarWalkInVisits__c = 0,
                AlMokhtabarWalkInTests__c = 0,
                AlMokhtabarCorporateRevenue__c = 0,
                AlMokhtabarCorporateVisits__c = 0,
                AlMokhtabarCorporateTests__c = 0,
                AlBorgWalkInRevenue__c = 0,
                AlBorgWalkInVisits__c = 0,
                AlBorgWalkInTests__c = 0,
                AlBorgCorporateRevenue__c = 0,
                AlBorgCorporateVisits__c = 0,
                AlBorgCorporateTests__c = 0,
                AlBorgScanWalkInRevenue__c = 0,
                AlBorgScanWalkInVisits__c = 0,
                AlBorgScanWalkInTests__c = 0,
                AlBorgScanCorporateRevenue__c = 0,
                AlBorgScanCorporateVisits__c = 0,
                AlBorgScanCorporateTests__c = 0
                    );
                monthlyRecords.add(monthRecord);
            }
        }
        
        try {
            insert monthlyRecords;
        } catch (Exception e) {
            System.debug('Error creating monthly Account Target Revenue records: ' + e.getMessage());
        }
        
        List<AccountTargetRevenue__c> allRecords = new List<AccountTargetRevenue__c>();
        allRecords.addAll(yearlyRecords);
        allRecords.addAll(monthlyRecords);
        return allRecords;
    }
    
    private static void updateAccountRevenue(List<Opportunity> oppList, Map<Id, List<OpportunityLineItem>> olisByOpp, Map<String, AccountTargetRevenue__c> accountTargetRevenueMap){
        System.debug('updateAccountRevenue START - opp count: ' + oppList.size());
        if(oppList.isEmpty()){return;}

        Set<String> excludedCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.ACCOUNT);
        System.debug('updateAccountRevenue - excludedCodes: ' + excludedCodes);

        for(Opportunity opp : oppList){
            if(opp == null){continue;}
            if(opp.finalValue__c == null){
                opp.Revenue_Allocated__c = 'Allocated';
                System.debug('Skipping Opportunity Id: ' + opp.Id + ' - finalValue__c is null');
                continue;
            }

            Decimal excludedSum = 0;
            Decimal allowedTests = 0;
            List<OpportunityLineItem> olis = (olisByOpp == null) ? null : olisByOpp.get(opp.Id);
            if (olis != null) {
                for (OpportunityLineItem oli : olis) {
                    String code = (oli.Product2 == null) ? null : oli.Product2.Product_Type__c;
                    if (code != null && excludedCodes.contains(code)) {
                        excludedSum += (oli.final_Value__c == null) ? 0 : oli.final_Value__c;
                    } else {
                        allowedTests += (oli.Quantity == null) ? 0 : oli.Quantity;
                    }
                }
            }
            Decimal allowedRevenue = opp.finalValue__c - excludedSum;
            if (allowedRevenue < 0) allowedRevenue = 0;  // never roll negative revenue
            if (allowedTests   < 0) allowedTests   = 0;  // never roll negative test counts
            System.debug('Opp ' + opp.Id + ' - allowedRevenue=' + allowedRevenue + ' (finalValue=' + opp.finalValue__c + ' - excluded=' + excludedSum + ')  allowedTests=' + allowedTests);

            if(opp.Doctor__c != null){
                String key = String.valueOf(opp.Doctor__c) + '_' + String.valueOf(opp.VisitDate__c.year()) + '_' + String.valueOf(opp.VisitDate__c.month());
                AccountTargetRevenue__c atr = accountTargetRevenueMap.get(key);
                if(atr != null){
                    calculateRevenue(allowedRevenue, opp.Revenue_Type__c, opp.companyId__c, atr, allowedTests);
                }
            }
            if(opp.Company__c != null){
                String key = String.valueOf(opp.Company__c) + '_' + String.valueOf(opp.VisitDate__c.year()) + '_' + String.valueOf(opp.VisitDate__c.month());
                AccountTargetRevenue__c atr = accountTargetRevenueMap.get(key);
                if(atr != null){
                    calculateRevenue(allowedRevenue, opp.Revenue_Type__c, opp.companyId__c, atr, allowedTests);
                }
            }
            if(opp.Branch__c != null){
                String key = String.valueOf(opp.Branch__c) + '_' + String.valueOf(opp.VisitDate__c.year()) + '_' + String.valueOf(opp.VisitDate__c.month());
                AccountTargetRevenue__c atr = accountTargetRevenueMap.get(key);
                if(atr != null){
                    calculateRevenue(allowedRevenue, opp.Revenue_Type__c, opp.companyId__c, atr, allowedTests);
                }
            }
            opp.Revenue_Allocated__c = 'Allocated';
        }

        List<AccountTargetRevenue__c> toUpdate = accountTargetRevenueMap.values();
        try {
            update toUpdate;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error updating AccountTargetRevenue records: ' + e.getMessage());
        }
        try {
            update oppList;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error updating Opportunity records: ' + e.getMessage());
        }
    }
    private static void calculateRevenue(Decimal finalValue, String revenueType, String companyId, AccountTargetRevenue__c atr, Decimal testsCount){
        System.debug('Calculating revenue for AccountTargetRevenue Id: ' + atr.Id + ' | Final Value: ' + finalValue + ' | Revenue Type: ' + revenueType + ' | Company Id: ' + companyId + ' | Tests Count: ' + testsCount);
        if(testsCount == null) testsCount = 0;
        
        // Totals
        atr.Number_of_Visits__c = (atr.Number_of_Visits__c ?? 0) + 1;
        atr.Number_of_Tests__c = (atr.Number_of_Tests__c ?? 0) + testsCount;
        atr.Total_Revenue__c = (atr.Total_Revenue__c ?? 0) + finalValue;
        // Walk-in and Corporate
        if(revenueType == 'Walk-in'){
            atr.Walkin_Revenue__c = (atr.Walkin_Revenue__c ?? 0) + finalValue;
            atr.TotalWalkInVisits__c = (atr.TotalWalkInVisits__c ?? 0) + 1;
            atr.TotalWalkInTests__c = (atr.TotalWalkInTests__c ?? 0) + testsCount;
            
        }
        if(revenueType == 'Corp'){
            atr.Corporate_Revenue__c = (atr.Corporate_Revenue__c ?? 0) + finalValue;
            atr.TotalCorporateVisits__c = (atr.TotalCorporateVisits__c ?? 0) + 1;
            atr.TotalCorporateTests__c = (atr.TotalCorporateTests__c ?? 0) + testsCount;
        }
        
        // AlMokhtabar
        if(companyId == '10') {
            atr.AlMokhtabar_Revenue__c = (atr.AlMokhtabar_Revenue__c ?? 0) + finalValue;
            atr.AlMokhtabarNumberofvisits__c = (atr.AlMokhtabarNumberofvisits__c ?? 0) + 1;
            atr.AlMokhtabarNumberofTests__c = (atr.AlMokhtabarNumberofTests__c ?? 0) + testsCount;
            if(revenueType == 'Walk-in'){
                atr.AlMokhtabarWalkInRevenue__c = (atr.AlMokhtabarWalkInRevenue__c ?? 0) + finalValue;
                atr.AlMokhtabarWalkInVisits__c = (atr.AlMokhtabarWalkInVisits__c ?? 0) + 1;
                atr.AlMokhtabarWalkInTests__c = (atr.AlMokhtabarWalkInTests__c ?? 0) + testsCount;
            }
            if(revenueType == 'Corp'){
                atr.AlMokhtabarCorporateRevenue__c = (atr.AlMokhtabarCorporateRevenue__c ?? 0) + finalValue;
                atr.AlMokhtabarCorporateVisits__c = (atr.AlMokhtabarCorporateVisits__c ?? 0) + 1;
                atr.AlMokhtabarCorporateTests__c = (atr.AlMokhtabarCorporateTests__c ?? 0) + testsCount;
            }
        }
        // AlBorg
        if(companyId == '15') {
            atr.AlBorg_Revenue__c = (atr.AlBorg_Revenue__c ?? 0) + finalValue;
            atr.AlBorgNumberofVisits__c = (atr.AlBorgNumberofVisits__c ?? 0) + 1;
            atr.AlBorgNumberofTests__c = (atr.AlBorgNumberofTests__c ?? 0) + testsCount;
            if(revenueType == 'Walk-in'){
                atr.AlBorgWalkInRevenue__c = (atr.AlBorgWalkInRevenue__c ?? 0) + finalValue;
                atr.AlBorgWalkInVisits__c = (atr.AlBorgWalkInVisits__c ?? 0) + 1;
                atr.AlBorgWalkInTests__c = (atr.AlBorgWalkInTests__c ?? 0) + testsCount;
            }
            if(revenueType == 'Corp'){
                atr.AlBorgCorporateRevenue__c = (atr.AlBorgCorporateRevenue__c ?? 0) + finalValue;
                atr.AlBorgCorporateVisits__c = (atr.AlBorgCorporateVisits__c ?? 0) + 1;
                atr.AlBorgCorporateTests__c = (atr.AlBorgCorporateTests__c ?? 0) + testsCount;
            }
        }
        // AlBorgscan
        if(companyId == '20') {
            atr.AlBorgscan_Revenue__c = (atr.AlBorgscan_Revenue__c ?? 0) + finalValue;
            atr.AlBorgscanNumberofVisits__c = (atr.AlBorgscanNumberofVisits__c ?? 0) + 1;
            atr.AlBorgscanNumberofTests__c = (atr.AlBorgscanNumberofTests__c ?? 0) + testsCount;
            if(revenueType == 'Walk-in'){
                atr.AlBorgScanWalkInRevenue__c = (atr.AlBorgScanWalkInRevenue__c ?? 0) + finalValue;
                atr.AlBorgScanWalkInVisits__c = (atr.AlBorgScanWalkInVisits__c ?? 0) + 1;
                atr.AlBorgScanWalkInTests__c = (atr.AlBorgScanWalkInTests__c ?? 0) + testsCount;
            }
            if(revenueType == 'Corp'){
                atr.AlBorgScanCorporateRevenue__c = (atr.AlBorgScanCorporateRevenue__c ?? 0) + finalValue;
                atr.AlBorgScanCorporateVisits__c = (atr.AlBorgScanCorporateVisits__c ?? 0) + 1;
                atr.AlBorgScanCorporateTests__c = (atr.AlBorgScanCorporateTests__c ?? 0) + testsCount;
            }
        }
        
        System.debug('Updated AccountTargetRevenue Id: ' + atr.Id + ' | Total Revenue: ' + atr.Total_Revenue__c);
    }
    
    
    public void finish(Database.BatchableContext bc) {
        System.debug('Batch job completed: ' + bc.getJobId());
        AllocateAssignedUserTargetRevenueBatch b = new AllocateAssignedUserTargetRevenueBatch();
        //  Id batchId = Database.executeBatch(b, 200);
    }
    
    
}