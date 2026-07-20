@isTest
public class VisitSettingControllerTest {
@isTest
static void testSaveVisitSettings() {
    Visit_Settings__c setting = new Visit_Settings__c(
        Account_Type__c = 'Dr',
        Class__c = 'VIP',
        Numbers__c = 5
    );
    insert setting;

    setting.Numbers__c = 3;
    List<Visit_Settings__c> recordsToUpdate = new List<Visit_Settings__c>{ setting };

    Test.startTest();
    VisitSettingsController.saveVisitSettings(recordsToUpdate);
    VisitSettingsController.getVisitSettings();
    Test.stopTest();

    Visit_Settings__c updatedSetting = [SELECT Numbers__c FROM Visit_Settings__c WHERE Id = :setting.Id];
    System.assertEquals(3, updatedSetting.Numbers__c, 'Update failed!');
}

}