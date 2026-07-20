@isTest
public class RegionTargetDistributionBatchTest {
    
    static void disableTriggersBeforeInsert() {
        List<Trigger_Enabler__c> enablers = new List<Trigger_Enabler__c>();
        for (String objName : new List<String>{'Account', 'AccountTargetRevenue__c', 'TargetSetting__c'}) {
            Trigger_Enabler__c enabler = Trigger_Enabler__c.getInstance(objName);
            if (enabler == null) {
                enabler = new Trigger_Enabler__c(Name = objName);
            }
            enabler.Is_Before_Insert__c = false;
            enabler.Is_After_Insert__c = false;
            enablers.add(enabler);
        }
        upsert enablers;
    }
    
    @TestSetup
    static void makeData(){
        disableTriggersBeforeInsert();
    }
    
    @isTest
    static void testBatchExecution() {
        // Get branch record type
        Id branchRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Branch').getRecordTypeId();
        
        // Create test accounts (branches)
        List<Account> testAccounts = new List<Account>();
        Account acc1 = new Account(Name = 'Branch 1', RecordTypeId = branchRecordTypeId, Sub_Company__c = 'Al Borg', Region__c = 'Cairo', Area__c = 'Maadi');
        Account acc2 = new Account(Name = 'Branch 2', RecordTypeId = branchRecordTypeId, Sub_Company__c = 'Al Borg', Region__c = 'Cairo', Area__c = 'Maadi');
        testAccounts.add(acc1);
        testAccounts.add(acc2);
        // Bypass duplicate detection rules
        Database.DMLOptions dmlOptions = new Database.DMLOptions();
        dmlOptions.DuplicateRuleHeader.allowSave = true;
        dmlOptions.DuplicateRuleHeader.runAsCurrentUser = false;
        Database.insert(testAccounts, dmlOptions);
        
        // Create last year revenue records
        List<AccountTargetRevenue__c> lastYearRecords = new List<AccountTargetRevenue__c>();
        AccountTargetRevenue__c lastYear1 = new AccountTargetRevenue__c(
            Account__c = acc1.Id,
        Type__c = 'Year',
        Year__c = Date.today().year() - 1,
        AlBorg_Revenue__c = 60000,
        Walkin_Revenue__c = 30000,
        Corporate_Revenue__c = 30000
            );
        AccountTargetRevenue__c lastYear2 = new AccountTargetRevenue__c(
            Account__c = acc2.Id,
        Type__c = 'Year',
        Year__c = Date.today().year() - 1,
        AlBorg_Revenue__c = 40000,
        Walkin_Revenue__c = 20000,
        Corporate_Revenue__c = 20000
            );
        lastYearRecords.add(lastYear1);
        lastYearRecords.add(lastYear2);
        insert lastYearRecords;
        
        // Create current year target records (initially with null targets)
        List<AccountTargetRevenue__c> currentYearRecords = new List<AccountTargetRevenue__c>();
        AccountTargetRevenue__c currentYear1 = new AccountTargetRevenue__c(
            Account__c = acc1.Id,
        Type__c = 'Year',
        Year__c = Date.today().year()
            
        );
        AccountTargetRevenue__c currentYear2 = new AccountTargetRevenue__c(
            Account__c = acc2.Id,
        Type__c = 'Year',
        Year__c = Date.today().year()
            
        );
        currentYearRecords.add(currentYear1);
        currentYearRecords.add(currentYear2);
        insert currentYearRecords;
        
        // Create monthly records for distribution (simplified)
        List<AccountTargetRevenue__c> monthlyRecords = new List<AccountTargetRevenue__c>();
        for (Integer month = 1; month <= 12; month++) {
            AccountTargetRevenue__c monthRec1 = new AccountTargetRevenue__c(
                Account__c = acc1.Id,
            Type__c = 'Month',
            Year__c = Date.today().year() - 1,
            Month__c = month,
            Yearly_Account_Revenue__c = lastYear1.Id,
            AlBorg_Revenue__c = 5000 // 60000 / 12
                );
            AccountTargetRevenue__c monthRec2 = new AccountTargetRevenue__c(
                Account__c = acc2.Id,
            Type__c = 'Month',
            Year__c = Date.today().year() - 1,
            Month__c = month,
            Yearly_Account_Revenue__c = lastYear2.Id,
            AlBorg_Revenue__c = 3333.33 // approx 40000 / 12
                );
            monthlyRecords.add(monthRec1);
            monthlyRecords.add(monthRec2);
            
            // Current year monthly records
            AccountTargetRevenue__c currMonthRec1 = new AccountTargetRevenue__c(
                Account__c = acc1.Id,
            Type__c = 'Month',
            Year__c = Date.today().year(),
            Month__c = month,
            Yearly_Account_Revenue__c = currentYear1.Id
                );
            AccountTargetRevenue__c currMonthRec2 = new AccountTargetRevenue__c(
                Account__c = acc2.Id,
            Type__c = 'Month',
            Year__c = Date.today().year(),
            Month__c = month,
            Yearly_Account_Revenue__c = currentYear2.Id
                );
            monthlyRecords.add(currMonthRec1);
            monthlyRecords.add(currMonthRec2);
        }
        insert monthlyRecords;
        
        // Prepare batch input: area to new target
        Map<String, Decimal> areaToNewTarget = new Map<String, Decimal>();
        areaToNewTarget.put('Maadi', 120000); // New target for Maadi area
        
        Test.startTest();
        
        // Instantiate and execute batch
        RegionTargetDistributionBatch batch = new RegionTargetDistributionBatch(areaToNewTarget, 'Al Borg', 'Revenue');
        Database.executeBatch(batch, 200);
        
        Test.stopTest();
        
        
        
        
    }
}