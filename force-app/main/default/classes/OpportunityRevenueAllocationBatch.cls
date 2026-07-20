public with sharing class OpportunityRevenueAllocationBatch implements Database.Batchable<SObject>, Database.Stateful {
    
    public set<Id> accountIds {get; set;}
    // Constructor
    public OpportunityRevenueAllocationBatch() {}
    
    // Start: Query Opportunities to be processed
    public Database.QueryLocator start(Database.BatchableContext bc) {
        String query = 'SELECT Id, Revenue_Allocated__c, FinalInsuranceValue__c,Revenue_Type__c, FinalValue__c, Amount, Doctor__c, Branch__c, Company__c ' +
            'FROM Opportunity ' +
            'WHERE Revenue_Allocated__c = \'Not Allocated\' AND RecordType.DeveloperName = \'LMS_Visit\'';
        return Database.getQueryLocator(query);
    }
    
    // Execute: Process each batch of Opportunities
    public void execute(Database.BatchableContext bc, List<Opportunity> oppList) {
        List<Revenue__c> revenueRecordsToInsert = new List<Revenue__c>();
        List<Opportunity> oppsToUpdate = new List<Opportunity>();
        
        // Query all related Account names
        this.accountIds = new Set<Id>();
        for (Opportunity opp : oppList) {
            if (opp.Company__c != null) accountIds.add(opp.Company__c);
            if (opp.Branch__c != null) accountIds.add(opp.Branch__c);
            if (opp.Doctor__c != null) accountIds.add(opp.Doctor__c);
        }
        Map<Id, Account> accountMap = new Map<Id, Account>(
            [SELECT Id, Name FROM Account WHERE Id IN :accountIds]
            );
        
        for (Opportunity opp : oppList) {
            
            // Revenue record for Doctor
            if (opp.Doctor__c != null) {
                revenueRecordsToInsert.add(new Revenue__c(
                    Opportunity__c = opp.Id,
                Revenue__c = opp.Amount,
                Account__c = opp.Doctor__c,
                Name = accountMap.get(opp.Doctor__c).Name,
                Type__c= opp.Revenue_Type__c
                    ));
            }
            
            // Revenue record for Company
            if (opp.Company__c != null) {
                revenueRecordsToInsert.add(new Revenue__c(
                    Opportunity__c = opp.Id,
                Revenue__c = opp.Amount,
                Account__c = opp.Company__c,
                Name = accountMap.get(opp.Company__c).Name,
                Type__c= opp.Revenue_Type__c
                    
                
                ));
            }
            
            // Revenue record for Branch
            if (opp.Branch__c != null) {
                revenueRecordsToInsert.add(new Revenue__c(
                    Opportunity__c = opp.Id,
                Revenue__c = opp.Amount,
                Account__c = opp.Branch__c,
                Name = accountMap.get(opp.Branch__c).Name,
                Type__c= opp.Revenue_Type__c
                    
                ));
            }
            
            // Mark as allocated
            opp.Revenue_Allocated__c = 'Allocated';
            oppsToUpdate.add(opp);
        }
        
        if (!revenueRecordsToInsert.isEmpty()) {
            insert revenueRecordsToInsert;
        }
        
        if (!oppsToUpdate.isEmpty()) {
            update oppsToUpdate;
        }
    }
    
    // Finish
    public void finish(Database.BatchableContext bc) {
        
        // AllocateAccountRevenueBatch b = new AllocateAccountRevenueBatch(accountIds);
        
        // Id batchId = Database.executeBatch(b, 200);
        
        
    }
    
}