/**
 * @description This batch class allocates revenue from Opportunities to AssignedUserTargetRevenue records
 * based on account relationships. It processes unallocated 'Lms Visit' opportunities and distributes
 * their revenue to the appropriate AssignedUserTargetRevenue records for the corresponding month and year.
 *
 * The class uses a complex nested map structure to efficiently organize AssignedUserTargetRevenue records:
 * Map<Id, Map<Decimal, Map<Decimal, AssignedUserTargetRevenue__c>>> assignedUserTargetRevenueMap
 *
 * This structure is organized as follows:
 * - First level: Keyed by Assigned_User__c Id
 * - Second level: Keyed by Year__c (as Decimal)
 * - Third level: Keyed by Month__c (as Decimal)
 * - Final value: The AssignedUserTargetRevenue__c record for that specific user, year, and month
 *
 * This nested map structure allows for O(1) lookup time when finding the appropriate
 * AssignedUserTargetRevenue record for a given assigned user, year, and month combination,
 * significantly improving performance when processing large volumes of data.
 */
public with sharing class AllocateAssignedUserTargetRevenueBatch implements Database.Batchable<sObject> {
    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id , Doctor__c ,Company__c , Branch__c , Amount ,
             Revenue_Type__c , VisitDate__c , companyId__c , Assigned_User_Revenue_Allocation__c , finalValue__c, Opportunity_Line_Items_Count__c FROM Opportunity WHERE Assigned_User_Revenue_Allocation__c = 'Not Allocated' 
             AND RecordType.Name = 'Lms Visit' AND visitDate__c>=2025-12-01 
        ]);
    }
    
    public void execute(Database.BatchableContext bc, List<Opportunity> scope) {
        List<Opportunity> oppList = (List<Opportunity>)scope;
        Map<Opportunity,List<Id>> oppToUpdate = new Map<Opportunity,List<Id>>();
        if(oppList.isEmpty()){
            System.debug('>>> No records to process in execute method');
            return;
        }
        
        Set<Id> accountIds = new Set<Id>();
        Set<Decimal> years = new Set<Decimal>();
        Set<Decimal> months = new Set<Decimal>();
        for(Opportunity opp : oppList){
            Decimal visityear = opp.VisitDate__c.year();
            Decimal visitMonth = opp.VisitDate__c.month();
            
            years.add(visityear);
            months.add(visitMonth);
            List<Id> assignedUserIds = new List<Id>();
            if(opp.Doctor__c != null){
                accountIds.add(opp.Doctor__c);
                assignedUserIds.add(opp.Doctor__c);
            }
            if(opp.Company__c != null){
                accountIds.add(opp.Company__c);
                assignedUserIds.add(opp.Company__c);
            }
            if(opp.Branch__c != null){
                accountIds.add(opp.Branch__c);
                assignedUserIds.add(opp.Branch__c);
            }
            oppToUpdate.put(opp, assignedUserIds);
        }
        
        List<Assigned_User__c> assignedUserList = [
            SELECT Id, Account__c, Type__c, User__r.Company__c
            FROM Assigned_User__c
            WHERE Account__c IN :accountIds
              AND Status__c = 'Active'
        ];
        
        Set<Id> assignedUserIds = new Set<Id>();
        Map<Id, List<Assigned_User__c>> assignedUserToAccount = new Map<Id, List<Assigned_User__c>>();
        Map<Id, Integer> assignedUserSalesRepCount = new Map<Id, Integer>();
        Map<Id, Map<String, Integer>> assignedUserSalesRepCountByCompany = new Map<Id, Map<String, Integer>>();
        // Account Managers form their own divider pool, separate from the Territory Manager /
        // Sales Rep pool. An Account Manager's allocation is divided by the number of Account
        // Managers on the same account (per-company when revenue is company-specific), never by
        // the TM/SR count.
        Map<Id, Integer> assignedUserAccountManagerCount = new Map<Id, Integer>();
        Map<Id, Map<String, Integer>> assignedUserAccountManagerCountByCompany = new Map<Id, Map<String, Integer>>();

        for(Assigned_User__c au : assignedUserList){
            // 1. Populate ID Set
            assignedUserIds.add(au.Id);

            // 2. Populate Grouping Map
            if(!assignedUserToAccount.containsKey(au.Account__c)){
                assignedUserToAccount.put(au.Account__c, new List<Assigned_User__c>());

                // Initialize the counts to 0. This ensures the key exists for every Account,
                // even if they don't eventually have a Sales Rep or Account Manager.
                assignedUserSalesRepCount.put(au.Account__c, 0);
                assignedUserAccountManagerCount.put(au.Account__c, 0);
            }
            assignedUserToAccount.get(au.Account__c).add(au);

            // 3. Increment Count Map Logic
            if(au.Type__c == 'Sales Rep' || au.Type__c == 'Territory Manager'){
                assignedUserSalesRepCount.put(au.Account__c, assignedUserSalesRepCount.get(au.Account__c) + 1);
                incrementCompanyCounts(assignedUserSalesRepCountByCompany, au);
            }
            // Separate Account Manager pool count.
            if(au.Type__c == 'Account Manager'){
                assignedUserAccountManagerCount.put(au.Account__c, assignedUserAccountManagerCount.get(au.Account__c) + 1);
                incrementCompanyCounts(assignedUserAccountManagerCountByCompany, au);
            }
        }
        List<AssignedUserTargetRevenue__c> assignedUserTargetRevenueList =
            [SELECT Id , Assigned_User_Target_Revenue__c , Total_Revenue_Calculated__c,
         Assigned_User__c , Walkin_Revenue__c , Corporate_Revenue__c ,
         AlBorg_Revenue__c , AlMokhtabar_Revenue__c , AlBorgscan_Revenue__c , Year__c ,Month__c ,Type__c,NumberofVisits__c, NumberofTests__c, AlMokhtabarNumberofvisits__c,AlMokhtabarNumberofTests__c,AlBorgNumberofTests__c,AlBorgNumberofVisits__c,AlBorgscanNumberofTests__c,AlBorgscanNumberofVisits__c,
         TotalWalkInVisits__c, TotalWalkInTests__c, TotalCorporateVisits__c, TotalCorporateTests__c,
         AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInTests__c,
         AlMokhtabarCorporateRevenue__c, AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateTests__c,
         AlBorgWalkInRevenue__c, AlBorgWalkInVisits__c, AlBorgWalkInTests__c,
         AlBorgCorporateRevenue__c, AlBorgCorporateVisits__c, AlBorgCorporateTests__c,
         AlBorgScanWalkInRevenue__c, AlBorgScanWalkInVisits__c, AlBorgScanWalkInTests__c,
         AlBorgScanCorporateRevenue__c, AlBorgScanCorporateVisits__c, AlBorgScanCorporateTests__c
         FROM AssignedUserTargetRevenue__c WHERE Assigned_User__c IN :assignedUserIds And Month__c In :months And Year__c IN :years ];
        
        Map<Id, Map<Decimal, Map<Decimal, AssignedUserTargetRevenue__c>>> assignedUserTargetRevenueMap =
            new Map<Id,Map<Decimal, Map<Decimal, AssignedUserTargetRevenue__c>>>();
        
        for (AssignedUserTargetRevenue__c autr : assignedUserTargetRevenueList) {
            if (autr.Assigned_User__c == null || autr.Year__c == null || autr.Month__c == null) {
                continue;
            }
            
            if (!assignedUserTargetRevenueMap.containsKey(autr.Assigned_User__c) || assignedUserTargetRevenueMap.get(autr.Assigned_User__c) == null) {
                assignedUserTargetRevenueMap.put(autr.Assigned_User__c, new Map<Decimal, Map<Decimal, AssignedUserTargetRevenue__c>>());
            }
            
            Map<Decimal, Map<Decimal, AssignedUserTargetRevenue__c>> yearMap = assignedUserTargetRevenueMap.get(autr.Assigned_User__c);
            
            if (!yearMap.containsKey(autr.Year__c) || yearMap.get(autr.Year__c) == null) {
                yearMap.put(autr.Year__c, new Map<Decimal, AssignedUserTargetRevenue__c>());
            }
            
            Map<Decimal, AssignedUserTargetRevenue__c> monthMap = yearMap.get(autr.Year__c);
            
            monthMap.put(autr.Month__c, autr);
        }
        
        List<AssignedUserTargetRevenue__c> assignedUserTrToUpdate = new List<AssignedUserTargetRevenue__c>();
        Set<Id> updatedIds = new Set<Id>();
        for(Opportunity opp : oppList){
            
            if(opp.VisitDate__c == null){continue;}
            if(opp.finalValue__c == null || opp.finalValue__c == 0){
                opp.Assigned_User_Revenue_Allocation__c = 'Allocated';
                continue;
            }
            Decimal year = opp.VisitDate__c.year();
            Decimal month = opp.VisitDate__c.month();
            
            List<Id> accounts =oppToUpdate.get(opp) ;
            if(accounts == null)continue;
            String revenueCompany = companyFromKey(opp.companyId__c);
            for(Id accountId : accounts){
                
                List<Assigned_User__c> assignedUserIdsList = assignedUserToAccount.get(accountId);
                if(assignedUserIdsList == null)continue;
                
                for(Assigned_User__c assignedUser : assignedUserIdsList){
                    if (!isEligibleForCompany(assignedUser, revenueCompany)) continue;
                    
                    if (!assignedUserTargetRevenueMap.containsKey(assignedUser.Id)) continue;
                    if (!assignedUserTargetRevenueMap.get(assignedUser.Id).containsKey(year)) continue;
                    if (!assignedUserTargetRevenueMap.get(assignedUser.Id).get(year).containsKey(month)) continue;
                    
                    
                    AssignedUserTargetRevenue__c assignedUserTargetRevenue = assignedUserTargetRevenueMap.get(assignedUser.Id).get(year).get(month);
                    
                    Decimal count = 1 ;
                    if(assignedUserTargetRevenue == null)continue;
                    
                    if(assignedUser.Type__c == 'Territory Manager'){
                        count = String.isBlank(revenueCompany)
                            ? assignedUserSalesRepCount.get(accountId)
                            : getCompanyCount(assignedUserSalesRepCountByCompany, accountId, revenueCompany);
                        if(count == 0 || count == null){
                            count = 1 ;
                        }
                    }
                    // Account Managers share within their own separate pool: divide by the
                    // count of Account Managers on this account (per-company when applicable).
                    else if(assignedUser.Type__c == 'Account Manager'){
                        count = String.isBlank(revenueCompany)
                            ? assignedUserAccountManagerCount.get(accountId)
                            : getCompanyCount(assignedUserAccountManagerCountByCompany, accountId, revenueCompany);
                        if(count == 0 || count == null){
                            count = 1 ;
                        }
                    }
                    System.debug('count : ' + count);
                    System.debug('opp.finalValue__c ' + opp.finalValue__c);
                    calculateRevenue(assignedUserTargetRevenue, opp.finalValue__c / count, opp.companyId__c, opp.Revenue_Type__c,opp.Opportunity_Line_Items_Count__c / count, count);
                    opp.Assigned_User_Revenue_Allocation__c = 'Allocated';
                    if (!updatedIds.contains(assignedUserTargetRevenue.Id)) {
                        assignedUserTrToUpdate.add(assignedUserTargetRevenue);
                        updatedIds.add(assignedUserTargetRevenue.Id);
                    }
                }
            }
        }
        try {
            update assignedUserTrToUpdate;
        } catch (Exception e) {
            System.debug('Error updating assigned user target revenue: ' + e.getMessage());
        }
        try {
            update oppList;
        } catch (Exception e) {
            System.debug('Error updating opportunities: ' + e.getMessage());
        }
    }
    
    public static void calculateRevenue(AssignedUserTargetRevenue__c autr, Decimal finalAmount, String CompanyKey, String RevenueType,  Decimal testsCount, Decimal count) {
        Decimal numberOfVisits = 1 / count;
        if(testsCount == null) testsCount = 0;
        
        // Totals
        autr.NumberofVisits__c = (autr.NumberofVisits__c ?? 0) + numberOfVisits;
        autr.NumberofTests__c = (autr.NumberofTests__c ?? 0) + testsCount;
        autr.Total_Revenue_Calculated__c = (autr.Total_Revenue_Calculated__c ?? 0) + finalAmount;
        // Walk-in and Corporate
        if(RevenueType == 'Walk-in'){
            autr.Walkin_Revenue__c = (autr.Walkin_Revenue__c ?? 0) + finalAmount;
            autr.TotalWalkInVisits__c = (autr.TotalWalkInVisits__c ?? 0) + numberOfVisits;
            autr.TotalWalkInTests__c = (autr.TotalWalkInTests__c ?? 0) + testsCount;
            
        }
        if(RevenueType == 'Corp'){
            autr.Corporate_Revenue__c = (autr.Corporate_Revenue__c ?? 0) + finalAmount;
            autr.TotalCorporateVisits__c = (autr.TotalCorporateVisits__c ?? 0) + numberOfVisits;
            autr.TotalCorporateTests__c = (autr.TotalCorporateTests__c ?? 0) + testsCount;
        }
        
        // AlMokhtabar
        if(CompanyKey == '10') {
            autr.AlMokhtabar_Revenue__c = (autr.AlMokhtabar_Revenue__c ?? 0) + finalAmount;
            autr.AlMokhtabarNumberofvisits__c = (autr.AlMokhtabarNumberofvisits__c ?? 0) + numberOfVisits;
            autr.AlMokhtabarNumberofTests__c = (autr.AlMokhtabarNumberofTests__c ?? 0) + testsCount;
            if(RevenueType == 'Walk-in'){
                autr.AlMokhtabarWalkInRevenue__c = (autr.AlMokhtabarWalkInRevenue__c ?? 0) + finalAmount;
                autr.AlMokhtabarWalkInVisits__c = (autr.AlMokhtabarWalkInVisits__c ?? 0) + numberOfVisits;
                autr.AlMokhtabarWalkInTests__c = (autr.AlMokhtabarWalkInTests__c ?? 0) + testsCount;
            }
            if(RevenueType == 'Corp'){
                autr.AlMokhtabarCorporateRevenue__c = (autr.AlMokhtabarCorporateRevenue__c ?? 0) + finalAmount;
                autr.AlMokhtabarCorporateVisits__c = (autr.AlMokhtabarCorporateVisits__c ?? 0) + numberOfVisits;
                autr.AlMokhtabarCorporateTests__c = (autr.AlMokhtabarCorporateTests__c ?? 0) + testsCount;
            }
        }
        // AlBorg
        if(CompanyKey == '15') {
            autr.AlBorg_Revenue__c = (autr.AlBorg_Revenue__c ?? 0) + finalAmount;
            autr.AlBorgNumberofVisits__c = (autr.AlBorgNumberofVisits__c ?? 0) + numberOfVisits;
            autr.AlBorgNumberofTests__c = (autr.AlBorgNumberofTests__c ?? 0) + testsCount;
            if(RevenueType == 'Walk-in'){
                autr.AlBorgWalkInRevenue__c = (autr.AlBorgWalkInRevenue__c ?? 0) + finalAmount;
                autr.AlBorgWalkInVisits__c = (autr.AlBorgWalkInVisits__c ?? 0) + numberOfVisits;
                autr.AlBorgWalkInTests__c = (autr.AlBorgWalkInTests__c ?? 0) + testsCount;
            }
            if(RevenueType == 'Corp'){
                autr.AlBorgCorporateRevenue__c = (autr.AlBorgCorporateRevenue__c ?? 0) + finalAmount;
                autr.AlBorgCorporateVisits__c = (autr.AlBorgCorporateVisits__c ?? 0) + numberOfVisits;
                autr.AlBorgCorporateTests__c = (autr.AlBorgCorporateTests__c ?? 0) + testsCount;
            }
        }
        // AlBorgscan
        if(CompanyKey == '20') {
            autr.AlBorgscan_Revenue__c = (autr.AlBorgscan_Revenue__c ?? 0) + finalAmount;
            autr.AlBorgscanNumberofVisits__c = (autr.AlBorgscanNumberofVisits__c ?? 0) + numberOfVisits;
            autr.AlBorgscanNumberofTests__c = (autr.AlBorgscanNumberofTests__c ?? 0) + testsCount;
            if(RevenueType == 'Walk-in'){
                autr.AlBorgScanWalkInRevenue__c = (autr.AlBorgScanWalkInRevenue__c ?? 0) + finalAmount;
                autr.AlBorgScanWalkInVisits__c = (autr.AlBorgScanWalkInVisits__c ?? 0) + numberOfVisits;
                autr.AlBorgScanWalkInTests__c = (autr.AlBorgScanWalkInTests__c ?? 0) + testsCount;
            }
            if(RevenueType == 'Corp'){
                autr.AlBorgScanCorporateRevenue__c = (autr.AlBorgScanCorporateRevenue__c ?? 0) + finalAmount;
                autr.AlBorgScanCorporateVisits__c = (autr.AlBorgScanCorporateVisits__c ?? 0) + numberOfVisits;
                autr.AlBorgScanCorporateTests__c = (autr.AlBorgScanCorporateTests__c ?? 0) + testsCount;
            }
        }
        
    }

    private static String companyFromKey(String companyKey) {
        if (companyKey == '10') return 'Al Mokhtabar';
        if (companyKey == '15') return 'Al Borg';
        if (companyKey == '20') return 'Borgscan';
        return null;
    }

    private static Boolean isEligibleForCompany(Assigned_User__c assignedUser, String revenueCompany) {
        if (String.isBlank(revenueCompany)) return true;
        String userCompany = assignedUser.User__r != null ? assignedUser.User__r.Company__c : null;
        return userCompany == revenueCompany || userCompany == 'IDH';
    }

    private static void incrementCompanyCounts(Map<Id, Map<String, Integer>> countsByAccountAndCompany, Assigned_User__c assignedUser) {
        if (assignedUser.Account__c == null) return;
        if (!countsByAccountAndCompany.containsKey(assignedUser.Account__c)) {
            countsByAccountAndCompany.put(assignedUser.Account__c, new Map<String, Integer>());
        }
        Map<String, Integer> companyCounts = countsByAccountAndCompany.get(assignedUser.Account__c);
        for (String company : new List<String>{'Al Mokhtabar', 'Al Borg', 'Borgscan'}) {
            if (!isEligibleForCompany(assignedUser, company)) continue;
            Integer currentCount = companyCounts.containsKey(company) ? companyCounts.get(company) : 0;
            companyCounts.put(company, currentCount + 1);
        }
    }

    private static Integer getCompanyCount(Map<Id, Map<String, Integer>> countsByAccountAndCompany, Id accountId, String revenueCompany) {
        if (!countsByAccountAndCompany.containsKey(accountId)) return null;
        return countsByAccountAndCompany.get(accountId).get(revenueCompany);
    }
    
    public void finish(Database.BatchableContext bc) {
        System.debug('Finished allocating target revenue to users');
    }
}