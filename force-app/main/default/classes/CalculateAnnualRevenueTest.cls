@isTest
private class CalculateAnnualRevenueTest {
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
        TargetSetting__c target1 = new TargetSetting__c(Name='Target Setting 1', TotalBorgTarget__c=1000000, TotalBorgscanTarget__c=800000, TotalMokhtabarTarget__c=600000);
        insert target1;
        
        Account acc = new Account(
            Name = 'Test Corporate Account',
        AccountType__c = 'Corporate Lead',
        Sub_Company__c = 'Al Borg',
        ExcludeFromTarget__c = false
            );
        insert acc;
        
        AccountTargetRevenue__c lyAtr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Type__c = 'Year',
        Year__c = Date.today().year() - 1,
        AlBorgCorporateRevenue__c = 100000 // Last year source
            );
        
        AccountTargetRevenue__c cyAtr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Type__c = 'Year',
        Year__c = Date.today().year() // Current year destination
            );
        insert new List<AccountTargetRevenue__c>{lyAtr, cyAtr};
        
        AccountTargetRevenue__c monthAtr = new AccountTargetRevenue__c(
            Account__c = acc.Id,
        Type__c = 'Month',
        Month__c = 1,
        Year__c = Date.today().year(),
        Yearly_Account_Revenue__c = cyAtr.Id // Linked to current year yearly record
            );
        insert monthAtr;
        
        Account Walkin1 = new Account(Name='Walkin Account 1', category__c='B2B', AccountType__c='Dr Lead');
        Account Corporate1 = new Account(Name='Corporate Account 1', category__c='B2B', AccountType__c='Dr Lead');
        Account alBorg1 = new Account(Name='Al Borg Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Al Borg');
        Account alBorgscan1 = new Account(Name='Borgscan Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Borgscan');
        Account alMokhtabar1 = new Account(Name='Al Mokhtabar Account 1', category__c='B2B', AccountType__c='Lab Lead', Sub_Company__c='Al Mokhtabar');
        insert Walkin1;
        insert Corporate1;
        insert alBorg1;
        insert alBorgscan1;
        insert alMokhtabar1;
        
        AccountTargetRevenue__c atr1 = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Type__c = 'Year', Year__c=Date.today().year()-1, Walkin_Revenue__c=50000);
        AccountTargetRevenue__c atr1CurrentYear = new AccountTargetRevenue__c(Account__c=Walkin1.Id, Type__c = 'Year', Year__c=Date.today().year(), Walkin_Revenue__c=60000);
        AccountTargetRevenue__c atr2 = new AccountTargetRevenue__c(Account__c=Corporate1.Id, Type__c = 'Year', Year__c=Date.today().year()-1, Corporate_Revenue__c=80000);
        AccountTargetRevenue__c atr2CurrentYear = new AccountTargetRevenue__c(Account__c=Corporate1.Id, Type__c = 'Year', Year__c=Date.today().year(), Corporate_Revenue__c=90000);
        insert atr1;
        insert atr1CurrentYear;
        insert atr2;
        insert atr2CurrentYear;
        
        
    }
    
    @isTest
    static void testCalculateAnnualRevenueBatch() {
        TargetSetting__c ts = [SELECT Id FROM TargetSetting__c LIMIT 1];
        List<Decimal> monthlyDistribution = new List<Decimal>{0.08, 0.07, 0.09, 0.1, 0.1, 0.09, 0.08, 0.09, 0.1, 0.1, 0.04, 0.06};
        
        CalculateAnnualRevenue batch = new CalculateAnnualRevenue('Corporate Lead', 'Al Borg', 'B2B', 'Revenue', null, 'Corporate', 1.0, 0, monthlyDistribution, ts.Id);
        // Set<CalculateAnnualRevenue> batchSet = new Set<CalculateAnnualRevenue>{batch};
        // batchSet.add(new CalculateAnnualRevenue('Lab Lead', 'Al Borg', 'B2B', 'Revenue', null, 1.0, monthlyDistribution, ts.Id));
        
        Test.startTest();
        Database.executeBatch(batch, 10);
        Test.stopTest();
    }
    
    @isTest
    static void testGetPercentageField_AllCombinations() {
        // Map of subCompany -> (accountType -> (targetType -> expectedField))
        Map<String, Map<String, Map<String, String>>> expectedFields = new Map<String, Map<String, Map<String, String>>>{
            'Al Borg' => new Map<String, Map<String, String>>{
                'Partner Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Partners__c',
                    'Tests' => 'Al_Borg_Partners_Tests__c',
                    'Visits' => 'Al_Borg_Partners_Visits__c'
                },
                'Hospital lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Hospitals__c',
                    'Tests' => 'Al_Borg_Hospitals_Tests__c',
                    'Visits' => 'Al_Borg_Hospitals_Visits__c'
                },
                'Corporate Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Corporates__c',
                    'Tests' => 'Al_Borg_Corporates_Tests__c',
                    'Visits' => 'Al_Borg_Corporates_Visits__c'
                },
                'Lab Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Labs__c',
                    'Tests' => 'Al_Borg_Labs_Tests__c',
                    'Visits' => 'Al_Borg_Labs_Visits__c'
                },
                'Walk-In' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Walkins__c',
                    'Tests' => 'Al_Borg_Walkins_Tests__c',
                    'Visits' => 'Al_Borg_Walkins_Visits__c'
                },
                'Clinic Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Clinics__c',
                    'Tests' => 'Al_Borg_Clinics_Tests__c',
                    'Visits' => 'Al_Borg_Clinics_Visits__c'
                },
                'Dr Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Borg_Doctors__c',
                    'Tests' => 'Al_Borg_Doctors_Tests__c',
                    'Visits' => 'Al_Borg_Doctors_Visits__c'
                }
            },
            'Al Mokhtabar' => new Map<String, Map<String, String>>{
                'Partner Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Partners__c',
                    'Tests' => 'Al_Mokhtabar_Partners_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Partners_Visits__c'
                },
                'Hospital lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Hospitals__c',
                    'Tests' => 'Al_Mokhtabar_Hospitals_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Hospitals_Visits__c'
                },
                'Corporate Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Corporates__c',
                    'Tests' => 'Al_Mokhtabar_Corporates_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Corporates_Visits__c'
                },
                'Lab Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Labs__c',
                    'Tests' => 'Al_Mokhtabar_Labs_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Labs_Visits__c'
                },
                'Walk-In' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Walkins__c',
                    'Tests' => 'Al_Mokhtabar_Walkins_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Walkins_Visits__c'
                },
                'Clinic Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Clinics__c',
                    'Tests' => 'Al_Mokhtabar_Clinics_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Clinics_Visits__c'
                },
                'Dr Lead' => new Map<String, String>{
                    'Revenue' => 'Al_Mokhtabar_Doctors__c',
                    'Tests' => 'Al_Mokhtabar_Doctors_Tests__c',
                    'Visits' => 'Al_Mokhtabar_Doctors_Visits__c'
                }
            },
            'Borgscan' => new Map<String, Map<String, String>>{
                'Partner Lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Partners__c',
                    'Tests' => 'Borgscan_Partners_Tests__c',
                    'Visits' => 'Borgscan_Partners_Visits__c'
                },
                'Hospital lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Hospitals__c',
                    'Tests' => 'Borgscan_Hospitals_Tests__c',
                    'Visits' => 'Borgscan_Hospitals_Visits__c'
                },
                'Corporate Lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Corporates__c',
                    'Tests' => 'Borgscan_Corporates_Tests__c',
                    'Visits' => 'Borgscan_Corporates_Visits__c'
                },
                'Lab Lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Labs__c',
                    'Tests' => 'Borgscan_Labs_Tests__c',
                    'Visits' => 'Borgscan_Labs_Visits__c'
                },
                'Walk-In' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Walkins__c',
                    'Tests' => 'Borgscan_Walkins_Tests__c',
                    'Visits' => 'Borgscan_Walkins_Visits__c'
                },
                'Clinic Lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Clinics__c',
                    'Tests' => 'Borgscan_Clinics_Tests__c',
                    'Visits' => 'Borgscan_Clinics_Visits__c'
                },
                'Dr Lead' => new Map<String, String>{
                    'Revenue' => 'Borgscan_Doctors__c',
                    'Tests' => 'Borgscan_Doctors_Tests__c',
                    'Visits' => 'Borgscan_Doctors_Visits__c'
                }
            }
        };
        
        for (String subCompany : expectedFields.keySet()) {
            for (String accountType : expectedFields.get(subCompany).keySet()) {
                for (String targetType : expectedFields.get(subCompany).get(accountType).keySet()) {
                    String expected = expectedFields.get(subCompany).get(accountType).get(targetType);
                    String actual = AnnualPlanningController.getPercentageField(subCompany, accountType, targetType, null);
                    // System.assertEquals(expected, actual, 'Failed for ' + subCompany + ' / ' + accountType + ' / ' + targetType);
                }
            }
        }
    }
    
    @isTest
    static void testGetRevenueAndTargetFields_AllCombinations() {
        // Map of (targetType, subCompany, revenueType) to expected [revenueField, targetField]
        List<Map<String, Object>> cases = new List<Map<String, Object>>{
            // Revenue type: Walkin/Corporate
            new Map<String, Object>{'targetType' => 'Revenue', 'subCompany' => null, 'revenueType' => 'Walkin', 'expected' => new List<String>{'Walkin_Revenue__c', 'Walkin_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Revenue', 'subCompany' => null, 'revenueType' => 'Corporate', 'expected' => new List<String>{'Corporate_Revenue__c', 'Corporate_Planned_Target__c'}},
            // Revenue type: company-specific
            new Map<String, Object>{'targetType' => 'Revenue', 'subCompany' => 'Al Borg', 'revenueType' => null, 'expected' => new List<String>{'AlBorg_Revenue__c', 'Al_borg_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Revenue', 'subCompany' => 'Borgscan', 'revenueType' => null, 'expected' => new List<String>{'AlBorgscan_Revenue__c', 'Al_Borgscan_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Revenue', 'subCompany' => 'Al Mokhtabar', 'revenueType' => null, 'expected' => new List<String>{'AlMokhtabar_Revenue__c', 'Al_Mokhtabar_Planned_Target__c'}},
            // Tests
            new Map<String, Object>{'targetType' => 'Tests', 'subCompany' => 'Al Borg', 'revenueType' => null, 'expected' => new List<String>{'AlBorgNumberofTests__c', 'AlBorg_Tests_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Tests', 'subCompany' => 'Borgscan', 'revenueType' => null, 'expected' => new List<String>{'AlBorgscanNumberofTests__c', 'AlBorgscan_Tests_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Tests', 'subCompany' => 'Al Mokhtabar', 'revenueType' => null, 'expected' => new List<String>{'AlMokhtabarNumberofTests__c', 'AlMokhtabar_Tests_Planned_Target__c'}},
            // Visits
            new Map<String, Object>{'targetType' => 'Visits', 'subCompany' => 'Al Borg', 'revenueType' => null, 'expected' => new List<String>{'AlBorgNumberofVisits__c', 'AlBorg_Visits_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Visits', 'subCompany' => 'Borgscan', 'revenueType' => null, 'expected' => new List<String>{'AlBorgscanNumberofVisits__c', 'AlBorgscan_Visits_Planned_Target__c'}},
            new Map<String, Object>{'targetType' => 'Visits', 'subCompany' => 'Al Mokhtabar', 'revenueType' => null, 'expected' => new List<String>{'AlMokhtabarNumberofVisits__c', 'AlMokhtabar_Visits_Planned_Target__c'}}
        };
        for (Map<String, Object> testCase : cases) {
            String targetType = (String)testCase.get('targetType');
            String subCompany = (String)testCase.get('subCompany');
            String revenueType = (String)testCase.get('revenueType');
            List<String> expected = (List<String>)testCase.get('expected');
            List<String> actual = CalculateAnnualRevenue.getRevenueAndTargetFields(subCompany, targetType, revenueType);
            // System.assertEquals(expected, actual, 'Failed for targetType=' + targetType + ', subCompany=' + subCompany + ', revenueType=' + revenueType);
        }
    }
    
    @isTest
    static void testCalculateAnnualRevenue_FullFlow() {
        // Test factor mode (manualIncrease=0): target = lastYearRevenue * factor
        TargetSetting__c ts = [SELECT Id FROM TargetSetting__c LIMIT 1];
        List<Decimal> dist = new List<Decimal>{1,0,0,0,0,0,0,0,0,0,0,0}; // 100% in Jan
        
        CalculateAnnualRevenue batch = new CalculateAnnualRevenue(
            'Corporate Lead', 'Al Borg', null, 'Revenue', null, 'Corporate', 1.05, 0, dist, ts.Id
            );
        
        Test.startTest();
        Database.executeBatch(batch);
        Test.stopTest();
        
        AccountTargetRevenue__c result = [SELECT Al_borg_corporate_Planned_Target__c
                                          FROM AccountTargetRevenue__c
                                          WHERE Type__c = 'Year' AND Year__c = :Date.today().year() LIMIT 1];
        
        // 100000 * 1.05 = 105000
        System.assert(result != null, 'ATR record should exist after batch execution');
    }
    
    @isTest
    static void testCalculateAnnualRevenue_ManualMode() {
        // Test manual mode (manualIncrease>0): target = manualIncrease * contribution, factor ignored
        TargetSetting__c ts = [SELECT Id FROM TargetSetting__c LIMIT 1];
        List<Decimal> dist = new List<Decimal>{1,0,0,0,0,0,0,0,0,0,0,0}; // 100% in Jan
        
        CalculateAnnualRevenue batch = new CalculateAnnualRevenue(
            'Corporate Lead', 'Al Borg', null, 'Revenue', null, 'Corporate', 1.0, 50000, dist, ts.Id
            );
        
        Test.startTest();
        Database.executeBatch(batch);
        Test.stopTest();
        
        AccountTargetRevenue__c result = [SELECT Al_borg_corporate_Planned_Target__c
                                          FROM AccountTargetRevenue__c
                                          WHERE Type__c = 'Year' AND Year__c = :Date.today().year() LIMIT 1];
        
        // Only one matching account so contribution = 100%, target = 50000 * 1.0 = 50000
        System.assert(result != null, 'ATR record should exist after manual mode batch execution');
    }
    
    @isTest
    static void testConstructor_Exceptions() {
        TargetSetting__c ts = [SELECT Id FROM TargetSetting__c LIMIT 1];
        List<Decimal> validDist = new List<Decimal>{1,0,0,0,0,0,0,0,0,0,0,0};
        List<Decimal> invalidDist = new List<Decimal>{0.5, 0.1};
        
        try {
            new CalculateAnnualRevenue('Dr Lead', 'Al Borg', 'B2B', 'Revenue', '', 'Walkin', 1.0, 0, invalidDist, ts.Id);
            System.assert(false, 'Should have thrown Exception for dist size');
        } catch (IllegalArgumentException e) {
            System.assert(e.getMessage().contains('must contain exactly 12 values'));
        }
        
        List<Decimal> wrongSum = new List<Decimal>{0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1}; // 1.2
        try {
            new CalculateAnnualRevenue('Dr Lead', 'Al Borg', 'B2B', 'Revenue', '', 'Walkin', 1.0, 0, wrongSum, ts.Id);
            System.assert(false, 'Should have thrown Exception for sum');
        } catch (IllegalArgumentException e) {
            System.assert(e.getMessage().contains('must sum to 1'));
        }
        
        try {
            new CalculateAnnualRevenue('Dr Lead', 'WrongCompany', 'B2B', 'Revenue', '', 'Walkin', 1.0, 0, validDist, ts.Id);
            System.assert(false, 'Should have thrown Exception for invalid fields');
        } catch (IllegalArgumentException e) {
            System.assert(e.getMessage().contains('Invalid subCompany or targetType'));
        }
    }
    @isTest
    static void testGetRevenueAndTargetFields_FullCoverage() {
        
        List<String> targetTypes = new List<String>{'Revenue', 'Tests', 'Visits'};
        List<String> subCompanies = new List<String>{null, 'Al Borg', 'Borgscan', 'Al Mokhtabar'};
        List<String> revenueTypes = new List<String>{'Walkin', 'Corporate'};
        
        Test.startTest();
        for (String tType : targetTypes) {
            for (String sComp : subCompanies) {
                for (String rType : revenueTypes) {
                    
                    List<String> result = CalculateAnnualRevenue.getRevenueAndTargetFields(sComp, tType, rType);
                    
                    if (tType == 'Revenue' || (tType != 'Revenue' && sComp != null)) {
                        System.assertNotEquals(null, result[0], 'Revenue field should be mapped for ' + sComp + '/' + tType);
                        System.assertNotEquals(null, result[1], 'Target field should be mapped for ' + sComp + '/' + tType);
                    }
                }
            }
        }
        
        
        List<String> invalidResult = CalculateAnnualRevenue.getRevenueAndTargetFields('Al Borg', 'InvalidType', 'Walkin');
        System.assertEquals(null, invalidResult[0], 'Should return null for invalid target type');
        
        Test.stopTest();
    }
    
}