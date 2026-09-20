/**
 * Creates or updates the organization default for Visit Planning Settings.
 * Run: sf apex run --target-org <alias> --file scripts/apex/upsertVisitPlanningSettingsOrgDefault.apex
 */
Visit_Planning_Settings__c settings = Visit_Planning_Settings__c.getOrgDefaults();
if (settings == null || settings.Id == null) {
  settings = new Visit_Planning_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
}
settings.Window_Start_Day__c = 23;
settings.Window_End_Day__c = 7;
settings.Bypass_Planning_Window__c = true;
upsert settings;
System.debug('Visit Planning Settings org default id=' + settings.Id);
