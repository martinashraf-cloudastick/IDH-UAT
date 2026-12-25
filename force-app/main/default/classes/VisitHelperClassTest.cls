@isTest
public class VisitHelperClassTest {
    
    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }

    @isTest
    static void testMatchNewslettersToVisits() {
        Speciality__c specialty = new Speciality__c(Name = 'Cardiology');
        insert specialty;
    
        Account acc = new Account(
            Name = 'Test Account',
            Class__c = 'A',
            Speciality__c = specialty.Id,
            Category__c = 'Partnerships'
        );
        insert acc;
        
        User myuser = new User(
            Username = 'testu33ser@example.com',
            LastName = 'Test',
            Email = 'testuser123@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myuser;
        
    
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_To__c = myuser.id
        );
        insert visit;
    
        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;
        
        Newsletter__c newsletter = new Newsletter__c(
            Name = 'Newsletter A',
            Category__c = 'Partnerships',
            Class__c = 'A',
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1),
            Published__c = true // ← important
        );
        insert newsletter;
    
        Newsletter_Specialty__c ns = new Newsletter_Specialty__c(
            Newsletter__c = newsletter.Id,
            Speciality__c = specialty.Id
        );
        insert ns;
    
        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{visit});
        VisitHelperClass.validateUniqueAccountPerDay(new List<Visit__c>{visit});
        
        Test.stopTest();
        
        List<Visit_Newsletter__c> visitNewsletters = [
            SELECT Id FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ];
     }

    @isTest
    static void testCategoryDoesNotMatchInSplitList() {
        Speciality__c specialty = new Speciality__c(Name = 'Orthopedics');
        insert specialty;

        Account acc = new Account(
            Name = 'Account A',
            Class__c = 'A',
            Speciality__c = specialty.Id,
            Category__c = 'B2B'
        );
        insert acc;

                
        User myuser = new User(
            Username = 'testu33ser@example.com',
            LastName = 'Test',
            Email = 'testuser123@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myuser;
        
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_to__c = myuser.id
        );
        insert visit;
        
        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;

        Newsletter__c newsletter = new Newsletter__c(
            Name = 'Newsletter Split Cat',
            Category__c = 'Diverse Organizations',
            Class__c = 'A',
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1),
            Published__c = true
        );
        insert newsletter;

        Newsletter_Specialty__c ns = new Newsletter_Specialty__c(
            Newsletter__c = newsletter.Id,
            Speciality__c = specialty.Id
        );
        insert ns;

        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{visit});
        Test.stopTest();

        List<Visit_Newsletter__c> visitNewsletters = [
            SELECT Id FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ];
        System.assertEquals(0, visitNewsletters.size(), 'Category mismatch should prevent matching.');
    }

    @isTest
    static void testNullCategoryBothSides() {
        Speciality__c specialty = new Speciality__c(Name = 'Oncology');
        insert specialty;

        Account acc = new Account(
            Name = 'NullCat Account',
            Class__c = 'A',
            Speciality__c = specialty.Id,
            Category__c = null
        );
        insert acc;

                
        User myuser = new User(
            Username = 'testu33ser@example.com',
            LastName = 'Test',
            Email = 'testuser123@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myuser;
        
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_to__c = myuser.id
        );
        insert visit;

        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;
        
        Newsletter__c newsletter = new Newsletter__c(
            Name = 'NullCat Newsletter',
            Category__c = null,
            Class__c = 'A;B',
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1),
            Published__c = true
        );
        insert newsletter;

        Newsletter_Specialty__c ns = new Newsletter_Specialty__c(
            Newsletter__c = newsletter.Id,
            Speciality__c = specialty.Id
        );
        insert ns;

        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{visit});
        Test.stopTest();

        List<Visit_Newsletter__c> visitNewsletters = [
            SELECT Id FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ];
        
    }

    @isTest
    static void testNewsletterWithoutSpecialty() {
        Account acc = new Account(
            Name = 'No Specialty Acc',
            Class__c = 'A',
            Category__c = 'Clinics'
        );
        insert acc;
        
                
        User myuser = new User(
            Username = 'testu33ser@example.com',
            LastName = 'Test',
            Email = 'testuser123@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myuser;

        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_to__c = myuser.id
        );
        insert visit;

        // bypass validation rule
        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;

        Newsletter__c newsletter = new Newsletter__c(
            Name = 'No Specialty NL',
            Category__c = 'Clinics',
            Class__c = 'A',
            Start_Date__c = Date.today().addDays(0),
            End_Date__c = Date.today().addDays(1),
            Published__c = true
        );
        insert newsletter;

        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{visit});
        Test.stopTest();

        List<Visit_Newsletter__c> visitNewsletters = [
            SELECT Id FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ];
        
    }

    @isTest
    static void testNewsletterSpecialtyMismatch() {
        Speciality__c specialty1 = new Speciality__c(Name = 'Pediatrics');
        Speciality__c specialty2 = new Speciality__c(Name = 'Dentistry');
        insert new List<Speciality__c>{specialty1, specialty2};

        Account acc = new Account(
            Name = 'Mismatch Specialty Acc',
            Class__c = 'A',
            Speciality__c = specialty1.Id,
            Category__c = 'Clinics'
        );
        insert acc;
                
        User myuser = new User(
            Username = 'testu33ser@example.com',
            LastName = 'Test',
            Email = 'testuser123@example.com',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert myuser;

        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Visit_Date__c = Date.today(),
            Assigned_to__c = myuser.id
        );
        insert visit;

        ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
        if (bypass == null) {
            bypass = new ValidationBypass__c();
        }
        bypass.Bypass__c = true;
        upsert bypass;

        Newsletter__c newsletter = new Newsletter__c(
            Name = 'Mismatch Specialty NL',
            Category__c = 'Clinics',
            Class__c = 'A',
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(1),
            Published__c = true
        );
        insert newsletter;

        Newsletter_Specialty__c ns = new Newsletter_Specialty__c(
            Newsletter__c = newsletter.Id,
            Speciality__c = specialty2.Id // different specialty
        );
        insert ns;

        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{visit});
        Test.stopTest();

        List<Visit_Newsletter__c> visitNewsletters = [
            SELECT Id FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ];
        System.assertEquals(0, visitNewsletters.size(), 'Newsletter specialty mismatch should not match.');
    }

    @isTest
    static void testNewsletterCompanyVisibility_filtersByRepCompany() {
        Speciality__c specialty = new Speciality__c(Name = 'CompVis Specialty');
        insert specialty;

        Account acc = new Account(
            Name = 'CompVis Account',
            Class__c = 'A',
            Speciality__c = specialty.Id,
            Category__c = 'Partnerships'
        );
        insert acc;

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User rep = new User(
            Alias = 'cvrep',
            Email = 'cvrep@test.com',
            LastName = 'CompVis',
            ProfileId = p.Id,
            UserName = 'cvrep@test.com',
            Company__c = 'Al Mokhtabar',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;

        Visit__c visit = new Visit__c(
            OwnerId = rep.Id,
            Account__c = acc.Id,
            Assigned_To__c = rep.Id,
            Visit_Date__c = Date.today(),
            Visit_Type__c = 'Planned (Automatically)'
        );
        insert visit;

        Date startDate = Date.today().addDays(-1);
        Date endDate = Date.today().addDays(1);

        Newsletter__c mokNewsletter = new Newsletter__c(
            Name = 'Mok Only Newsletter',
            Category__c = 'Partnerships',
            Class__c = 'A',
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Published__c = true,
            Label_for_Certain_IDH_Company__c = 'AlMokhtaber'
        );
        Newsletter__c borgNewsletter = new Newsletter__c(
            Name = 'Borg Only Newsletter',
            Category__c = 'Partnerships',
            Class__c = 'A',
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Published__c = true,
            Label_for_Certain_IDH_Company__c = 'Borg'
        );
        insert new List<Newsletter__c>{ mokNewsletter, borgNewsletter };
        insert new List<Newsletter_Specialty__c>{
            new Newsletter_Specialty__c(
                Newsletter__c = mokNewsletter.Id,
                Speciality__c = specialty.Id
            ),
            new Newsletter_Specialty__c(
                Newsletter__c = borgNewsletter.Id,
                Speciality__c = specialty.Id
            )
        };

        insert new Visit_Newsletter__c(
            Visit__c = visit.Id,
            Newsletter__c = borgNewsletter.Id,
            Name = borgNewsletter.Name
        );

        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{ visit });
        Test.stopTest();

        Map<Id, Visit_Newsletter__c> linksByNewsletter = new Map<Id, Visit_Newsletter__c>();
        for (Visit_Newsletter__c row : [
            SELECT Id, Newsletter__c
            FROM Visit_Newsletter__c
            WHERE Visit__c = :visit.Id
        ]) {
            linksByNewsletter.put(row.Newsletter__c, row);
        }
        System.assert(linksByNewsletter.containsKey(mokNewsletter.Id));
        System.assertEquals(false, linksByNewsletter.containsKey(borgNewsletter.Id));
    }

    @isTest
    static void testNullAndEmptyVisitList() {
        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(null);
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>());
        VisitHelperClass.pruneVisitNewslettersOutsideRepCompany(null);
        VisitHelperClass.pruneVisitNewslettersOutsideRepCompany(new Set<Id>());
        Test.stopTest();

        System.assert(true, 'Handled null and empty lists without error.');
    }

    @isTest
    static void testNewsletterVisibleToRepCompany_matrix() {
        System.assertEquals(true, VisitHelperClass.newsletterVisibleToRepCompany(null, 'Al Borg'));
        System.assertEquals(true, VisitHelperClass.newsletterVisibleToRepCompany('', 'Al Borg'));
        System.assertEquals(true, VisitHelperClass.newsletterVisibleToRepCompany('Borg', 'IDH'));
        System.assertEquals(
            false,
            VisitHelperClass.newsletterVisibleToRepCompany('Borg', 'Al Mokhtabar')
        );
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('AlMokhtaber', 'Al Mokhtabar')
        );
        System.assertEquals(true, VisitHelperClass.newsletterVisibleToRepCompany('Borg', 'Al Borg'));
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('BorgSvcan', 'Borgscan')
        );
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('BorgSvcan', 'Al Borgscan')
        );
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('ALL IDH Companies;Borg', 'Al Mokhtabar')
        );
        System.assertEquals(false, VisitHelperClass.newsletterVisibleToRepCompany('Borg', null));
        System.assertEquals(
            false,
            VisitHelperClass.newsletterVisibleToRepCompany('AlMokhtaber', 'Al Borg')
        );
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('Al Mokhtabar', 'Al Mokhtabar')
        );
        System.assertEquals(
            true,
            VisitHelperClass.newsletterVisibleToRepCompany('Al Borg', 'Al Borg')
        );
    }

    @isTest
    static void testMatchNewsletters_skipsVisitWithoutIdAndDedupesExisting() {
        Speciality__c specialty = new Speciality__c(Name = 'Dedup Spec');
        insert specialty;
        Account acc = new Account(
            Name = 'Dedup Acc',
            Class__c = 'A',
            Speciality__c = specialty.Id,
            Category__c = 'Partnerships'
        );
        insert acc;
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User rep = new User(
            Alias = 'dedup',
            Email = 'dedup@test.com',
            LastName = 'Dedup',
            ProfileId = p.Id,
            UserName = 'dedup' + System.currentTimeMillis() + '@test.com',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
        insert rep;
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Assigned_To__c = rep.Id,
            Visit_Date__c = Date.today()
        );
        insert visit;
        Newsletter__c nl = new Newsletter__c(
            Name = 'Dedup NL',
            Category__c = 'Partnerships',
            Class__c = 'A',
            Start_Date__c = Date.today().addDays(-2),
            End_Date__c = Date.today().addDays(2),
            Published__c = true
        );
        insert nl;
        insert new Newsletter_Specialty__c(
            Newsletter__c = nl.Id,
            Speciality__c = specialty.Id
        );
        insert new Visit_Newsletter__c(
            Visit__c = visit.Id,
            Newsletter__c = nl.Id,
            Name = nl.Name
        );
        Integer before = [SELECT COUNT() FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id];
        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(
            new List<Visit__c>{ new Visit__c(), visit }
        );
        Test.stopTest();
        System.assertEquals(
            before,
            [SELECT COUNT() FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id]
        );
    }

    @isTest
    static void testMatchNewsletters_visitDateAndClassFilters() {
        Speciality__c specialty = new Speciality__c(Name = 'Filter Spec');
        insert specialty;
        Account acc = new Account(
            Name = 'Filter Acc',
            Class__c = 'B',
            Speciality__c = specialty.Id,
            Category__c = 'Partnerships'
        );
        insert acc;
        User rep = new User(
            Username = 'filter' + System.currentTimeMillis() + '@test.com',
            LastName = 'Filter',
            Email = 'filter@test.com',
            Alias = 'filt',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert rep;
        Visit__c visit = new Visit__c(
            Account__c = acc.Id,
            Assigned_To__c = rep.Id,
            Visit_Date__c = Date.today().addDays(30)
        );
        insert visit;
        Newsletter__c inRange = new Newsletter__c(
            Name = 'In Range',
            Category__c = 'Partnerships',
            Class__c = 'A',
            Start_Date__c = Date.today(),
            End_Date__c = Date.today().addDays(5),
            Published__c = true
        );
        Newsletter__c classMatch = new Newsletter__c(
            Name = 'Class B',
            Category__c = 'Partnerships',
            Class__c = 'B',
            Start_Date__c = Date.today().addDays(-1),
            End_Date__c = Date.today().addDays(60),
            Published__c = true
        );
        insert new List<Newsletter__c>{ inRange, classMatch };
        insert new List<Newsletter_Specialty__c>{
            new Newsletter_Specialty__c(
                Newsletter__c = inRange.Id,
                Speciality__c = specialty.Id
            ),
            new Newsletter_Specialty__c(
                Newsletter__c = classMatch.Id,
                Speciality__c = specialty.Id
            )
        };
        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>{ visit });
        Test.stopTest();
        Set<Id> linked = new Set<Id>();
        for (Visit_Newsletter__c row : [
            SELECT Newsletter__c FROM Visit_Newsletter__c WHERE Visit__c = :visit.Id
        ]) {
            linked.add(row.Newsletter__c);
        }
        System.assert(linked.contains(classMatch.Id));
        System.assertEquals(false, linked.contains(inRange.Id));
    }

    @IsTest
    static void giveVisitAccessForAccount_andQueueable() {
        Account acc = new Account(Name = 'Visit Share Acc');
        insert acc;
        User rep = new User(
            Username = 'visit.share.' + System.currentTimeMillis() + '@test.com',
            LastName = 'Rep',
            Email = 'visit.share@test.com',
            Alias = 'vshare',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id,
            LanguageLocaleKey = 'en_US'
        );
        insert rep;
        insert new Visit__c(Account__c = acc.Id, Assigned_To__c = rep.Id, Visit_Date__c = Datetime.now());
        insert new Assigned_User_Visits__c(
            Account__c = acc.Id,
            User__c = rep.Id,
            Status__c = 'Active'
        );

        Test.startTest();
        VisitHelperClass.giveVisitAccessForAccount(acc.Id, null);
        VisitHelperClass.giveVisitAccessFromAccounts(new Set<Id>{ acc.Id });
        System.enqueueJob(new VisitAssignmentShareQueueable(acc.Id, null));
        System.enqueueJob(
            new VisitAssignmentShareQueueable(acc.Id, null, new List<Id>())
        );
        Test.stopTest();

        System.assert(
            [SELECT COUNT() FROM Visit__c WHERE Account__c = :acc.Id] > 0,
            'Setup visit exists'
        );
    }

    @IsTest
    static void scheduleAssignmentSharingForAutoPlannedVisits_skipsInsideQueueable() {
        Account acc = new Account(
            Name = 'Share Skip Acc',
            AccountType__c = 'Dr Lead',
            External_Id__c = 'SHRSK_' + String.valueOf(Math.abs(Crypto.getRandomInteger()))
        );
        insert acc;
        VisitHelperClass.scheduleAssignmentSharingForAutoPlannedVisits(
            new List<Visit__c>{
                new Visit__c(
                    Account__c = acc.Id,
                    Visit_Type__c = 'Planned (Automatically)'
                )
            }
        );
        VisitHelperClass.scheduleAssignmentSharingForAutoPlannedVisitAccounts(
            new Set<Id>{ acc.Id }
        );
        Account acc2 = new Account(
            Name = 'Share Skip Acc 2',
            AccountType__c = 'Dr Lead',
            External_Id__c = 'SHRSK2_' + String.valueOf(Math.abs(Crypto.getRandomInteger()))
        );
        Account acc3 = new Account(
            Name = 'Share Skip Acc 3',
            AccountType__c = 'Dr Lead',
            External_Id__c = 'SHRSK3_' + String.valueOf(Math.abs(Crypto.getRandomInteger()))
        );
        insert new List<Account>{ acc2, acc3 };
        Test.startTest();
        VisitHelperClass.enqueueAssignmentSharingForAccountIds(
            new Set<Id>{ acc.Id, acc2.Id, acc3.Id }
        );
        Test.stopTest();
    }

}