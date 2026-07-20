public with sharing class VisitSettingsController { 
    @AuraEnabled(cacheable=true) 
    public static List<Visit_Settings__c> getVisitSettings() { 
        return [SELECT Id, Account_Type__c, Class__c, Number_of_Visits__c FROM Visit_Settings__c]; 
    }
    
    @AuraEnabled
    public static void saveVisitSettings(List<Visit_Settings__c> records) {
        try {
            List<Visit_Settings__c> recordsToUpdate = new List<Visit_Settings__c>();
            List<Id> recordsIds = new List<Id>();
            Map<Id, Visit_Settings__c> existingRecordsMap = new Map<Id, Visit_Settings__c>();
            
            //Loop to save existing records in a map
            for(Visit_Settings__c vs :records){
                existingRecordsMap.put(vs.Id, vs);
            } 
            
            //List<Visit_Settings__c> existingRecord = [SELECT Id, Account_Type__c, Class__c, Number_of_Visits__c FROM Visit_Settings__c WHERE Id IN: record.Id ];
            
            for (Visit_Settings__c record : records) {
                System.debug('Record received: ' + record); 
                
                Visit_Settings__c existingRecord = existingRecordsMap.get(record.Id);
                    
                if (existingRecord != null) {
                    existingRecord.Number_of_Visits__c = record.Number_of_Visits__c;
                    recordsToUpdate.add(existingRecord);
                } else {
                    throw new AuraHandledException('Record not found for Id: ' + record.Id);
                }
            }
            if (!recordsToUpdate.isEmpty()) {
                System.debug('Records to update: ' + recordsToUpdate); 
                update recordsToUpdate;
            }
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
            throw new AuraHandledException('Error saving records: ' + e.getMessage());
        }
    }
}