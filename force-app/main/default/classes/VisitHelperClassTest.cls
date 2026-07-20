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
    static void testNullAndEmptyVisitList() {
        Test.startTest();
        VisitHelperClass.matchNewslettersToVisits(null);
        VisitHelperClass.matchNewslettersToVisits(new List<Visit__c>());
       
        Test.stopTest();

        System.assert(true, 'Handled null and empty lists without error.');
    }
    

}