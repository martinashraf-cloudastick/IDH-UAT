public with sharing class ConfirmAccountPlannedTargetsBatch implements Database.Batchable<SObject> {
    private TargetSetting__c targetSetting;
    private Integer year;
    private String recordTypeName;
    
    public ConfirmAccountPlannedTargetsBatch(Id targetSettingRecordId, String recordTypeName) {
        targetSetting = [SELECT Id, Name, startDate__c FROM TargetSetting__c WHERE Id = :targetSettingRecordId LIMIT 1];
        year = targetSetting.startDate__c.year();
        this.recordTypeName = recordTypeName;
    }
    
    public Database.QueryLocator start(Database.BatchableContext bc) {
        System.debug('Initialized ConfirmAccountPlannedTargetsBatch for TargetSetting__c Id: ' + targetSetting.Id + ' for year: ' + year + ' and Record Type Name: ' + recordTypeName);
        
        String query = 'SELECT Id, Name, Al_borg_Planned_Target__c, Al_borg_corporate_Planned_Target__c, Al_borg_walkin_Planned_Target__c, ' +
            'Al_Borgscan_Planned_Target__c, Al_Borgscan_corporate_Planned_Target__c, Al_Borgscan_walkin_Planned_Target__c, ' +
            'Al_Mokhtabar_Planned_Target__c, Al_Mokhtabar_corporate_Planned_Target__c, Al_Mokhtabar_walkin_Planned_Target__c, ' +
            'Al_borg_corporate_Visits_Planned_Target__c, Al_borg_walkin_Visits_Planned_Target__c, Al_borg_corporate_Tests_Planned_Target__c, Al_borg_walkin_Tests_Planned_Target__c, ' +
            'Al_Borgscan_corp_Visit_Planned_Target__c, Al_Borgscan_walkin_Visits_Planned_Target__c, Al_Borgscan_corp_Tests_Planned_Target__c, Al_Borgscan_walkin_Tests_Planned_Target__c, ' +
            'Mokhtabar_corp_Visits_Planned_Target__c, Mokhtabar_walkin_Visit_Planned_Target__c, Al_Mokhtabar_corp_Test_Planned_Target__c, Al_Mokhtabar_walkin_Tests_Planned_Target__c, ' +
            'AlBorg_Tests_Planned_Target__c, AlBorg_Visits_Planned_Target__c, AlBorgscan_Tests_Planned_Target__c, AlBorgscan_Visits_Planned_Target__c, AlMokhtabar_Tests_Planned_Target__c, AlMokhtabar_Visits_Planned_Target__c, ' +
            'Walkin_Planned_Target__c, Corporate_Planned_Target__c ' +
            'FROM AccountTargetRevenue__c ' +
            'WHERE Account__r.Record_Type_Name__c = :recordTypeName AND year__c = :year AND Type__c = \'Month\'';
        
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext bc, List<AccountTargetRevenue__c> scope) {
        List<AccountTargetRevenue__c> atrsToUpdate = new List<AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c atr : scope) {
            /* if (atr.Al_borg_Planned_Target__c != null)
            atr.AlborgTarget__c = atr.Al_borg_Planned_Target__c;*/
                if (atr.Al_borg_corporate_Planned_Target__c != null)
                atr.AlborgTarget__c = atr.Al_borg_corporate_Planned_Target__c;
            if (atr.Al_borg_walkin_Planned_Target__c != null)
                atr.AlborgTarget__c = atr.Al_borg_walkin_Planned_Target__c;
            /*if (atr.Al_Borgscan_Planned_Target__c != null)
            atr.AlBorgscanTarget__c = atr.Al_Borgscan_Planned_Target__c;*/
                if (atr.Al_Borgscan_corporate_Planned_Target__c != null)
                atr.AlBorgscanTarget__c = atr.Al_Borgscan_corporate_Planned_Target__c;
            if (atr.Al_Borgscan_walkin_Planned_Target__c != null)
                atr.AlBorgscanTarget__c = atr.Al_Borgscan_walkin_Planned_Target__c;
            /* if (atr.Al_Mokhtabar_Planned_Target__c != null)
            atr.AlMokhtabarTarget__c = atr.Al_Mokhtabar_Planned_Target__c;*/
                if (atr.Al_Mokhtabar_corporate_Planned_Target__c != null)
                atr.AlMokhtabarTarget__c = atr.Al_Mokhtabar_corporate_Planned_Target__c;
            if (atr.Al_Mokhtabar_walkin_Planned_Target__c != null)
                atr.AlMokhtabarTarget__c = atr.Al_Mokhtabar_walkin_Planned_Target__c;
            
            // visits mapping
            if (atr.Al_borg_corporate_Visits_Planned_Target__c != null)
                atr.AlBorg_Number_of_Visits_Target__c = atr.Al_borg_corporate_Visits_Planned_Target__c;
            if (atr.Al_borg_walkin_Visits_Planned_Target__c != null)
                atr.AlBorg_Number_of_Visits_Target__c = atr.Al_borg_walkin_Visits_Planned_Target__c;
            if (atr.Mokhtabar_corp_Visits_Planned_Target__c != null)
                atr.AlMokhtabarNumberofvisits__c = atr.Mokhtabar_corp_Visits_Planned_Target__c;
            if (atr.Mokhtabar_walkin_Visit_Planned_Target__c != null)
                atr.AlMokhtabarNumberofvisits__c = atr.Mokhtabar_walkin_Visit_Planned_Target__c;
            if (atr.Al_Borgscan_corp_Visit_Planned_Target__c != null)
                atr.AlBorgscan_Number_of_Visits_Target__c = atr.Al_Borgscan_corp_Visit_Planned_Target__c;
            if (atr.Al_Borgscan_walkin_Visits_Planned_Target__c != null)
                atr.AlBorgscan_Number_of_Visits_Target__c = atr.Al_Borgscan_walkin_Visits_Planned_Target__c;
            
            // tests mapping
            if (atr.Al_borg_corporate_Tests_Planned_Target__c != null)
                atr.AlBorg_Number_of_Tests_Target__c = atr.Al_borg_corporate_Tests_Planned_Target__c;
            if (atr.Al_borg_walkin_Tests_Planned_Target__c != null)
                atr.AlBorg_Number_of_Tests_Target__c = atr.Al_borg_walkin_Tests_Planned_Target__c;
            if (atr.Al_Mokhtabar_corp_Test_Planned_Target__c != null)
                atr.AlMokhtabarNumberofTests__c = atr.Al_Mokhtabar_corp_Test_Planned_Target__c;
            if (atr.Al_Mokhtabar_walkin_Tests_Planned_Target__c != null)
                atr.AlMokhtabarNumberofTests__c = atr.Al_Mokhtabar_walkin_Tests_Planned_Target__c;
            if (atr.Al_Borgscan_corp_Tests_Planned_Target__c != null)
                atr.AlBorgscan_Number_of_Tests_Target__c = atr.Al_Borgscan_corp_Tests_Planned_Target__c;
            if (atr.Al_Borgscan_walkin_Tests_Planned_Target__c != null)
                atr.AlBorgscan_Number_of_Tests_Target__c = atr.Al_Borgscan_walkin_Tests_Planned_Target__c;
            
            // total target mapping
            if (atr.Walkin_Planned_Target__c != null)
                atr.WalkinTarget__c = atr.Walkin_Planned_Target__c;
            if (atr.Corporate_Planned_Target__c != null)
                atr.CorporateTarget__c = atr.Corporate_Planned_Target__c;
            atrsToUpdate.add(atr);
        }
        
        // Update total target fields
        
        // Partial update
        if (!atrsToUpdate.isEmpty()) {
            System.debug('Updating ' + atrsToUpdate.size() + ' AccountTargetRevenue__c records.');
            Database.SaveResult[] results = Database.update(atrsToUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('Failed to update AccountTargetRevenue__c Id: ' + atrsToUpdate[i].Id + ', Error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        // Recalculate and update total target fields in TargetSetting__c
        List<String> revenueSumFields = new List<String>{'AlborgTarget__c', 'AlMokhtabarTarget__c', 'AlBorgscanTarget__c'};
        List<String> revenueTargetFields = new List<String>{'TotalBorgTarget__c', 'TotalMokhtabarTarget__c', 'TotalBorgscanTarget__c'};
        
        List<String> visitsSumFields = new List<String>{'AlBorg_Number_of_Visits_Target__c', 'AlMokhtabarNumberofvisits__c', 'AlBorgscan_Number_of_Visits_Target__c'};
        List<String> visitsTargetFields = new List<String>{'Total_Borg_Visits_Target__c', 'Total_Mokhtabar_Visits_Target__c', 'Total_Borgscan_Visits_Target__c'};
        
        List<String> testsSumFields = new List<String>{'AlBorg_Number_of_Tests_Target__c', 'AlMokhtabarNumberofTests__c', 'AlBorgscan_Number_of_Tests_Target__c'};
        List<String> testsTargetFields = new List<String>{'Total_Borg_Tests_Target__c', 'Total_Mokhtabar_Tests_Target__c', 'Total_Borgscan_Tests_Target__c'};
        
        TargetSetting__c ts = [SELECT Id, TotalBorgTarget__c, TotalMokhtabarTarget__c, TotalBorgscanTarget__c, TotalIDHTarget__c, 
                                      Total_Borg_Visits_Target__c, Total_Mokhtabar_Visits_Target__c, Total_Borgscan_Visits_Target__c,
                                      Total_Borg_Tests_Target__c, Total_Mokhtabar_Tests_Target__c, Total_Borgscan_Tests_Target__c 
                               FROM TargetSetting__c WHERE Id = :targetSetting.Id LIMIT 1];
        
        Decimal totalIDH = 0;
        
        // Update Revenue fields
        for (Integer i = 0; i < revenueSumFields.size(); i++) {
            AggregateResult ar = Database.query('SELECT SUM(' + revenueSumFields[i] + ') total FROM AccountTargetRevenue__c WHERE Year__c = :year AND Type__c = \'Year\'');
            Decimal sumVal = (Decimal)ar.get('total');
            ts.put(revenueTargetFields[i], sumVal);
            totalIDH += (sumVal != null ? sumVal : 0);
        }
        ts.TotalIDHTarget__c = totalIDH;
        
        // Update Visits fields
        for (Integer i = 0; i < visitsSumFields.size(); i++) {
            AggregateResult ar = Database.query('SELECT SUM(' + visitsSumFields[i] + ') total FROM AccountTargetRevenue__c WHERE Year__c = :year AND Type__c = \'Year\'');
            Decimal sumVal = (Decimal)ar.get('total');
            ts.put(visitsTargetFields[i], sumVal);
        }
        
        // Update Tests fields
        for (Integer i = 0; i < testsSumFields.size(); i++) {
            AggregateResult ar = Database.query('SELECT SUM(' + testsSumFields[i] + ') total FROM AccountTargetRevenue__c WHERE Year__c = :year AND Type__c = \'Year\'');
            Decimal sumVal = (Decimal)ar.get('total');
            ts.put(testsTargetFields[i], sumVal);
        }
        
        update ts;
    }
}