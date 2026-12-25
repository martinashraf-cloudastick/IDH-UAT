@IsTest
private class DirectorCategoryMappingControllerTest {

    private static final String ROLE_A = 'DCM_Test_Director_A';
    private static final String ROLE_B = 'DCM_Test_Director_B';
    private static final String ROLE_A_LABEL = 'DCM Test Director A';

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new List<UserRole>{
                new UserRole(Name = ROLE_A_LABEL, DeveloperName = ROLE_A),
                new UserRole(Name = 'DCM Test Director B', DeveloperName = ROLE_B)
            };
            Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
            User admin = new User(
                FirstName = 'Dcm',
                LastName = 'Admin',
                Alias = 'dcmadm',
                External_Id__c = 'DCM-TEST-ADMIN',
                Email = 'dcm.admin@example.com',
                Username = 'dcm.admin.' + System.currentTimeMillis() + '@example.com',
                ProfileId = p.Id,
                TimeZoneSidKey = 'Africa/Cairo',
                LocaleSidKey = 'en_US',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'en_US'
            );
            insert admin;
            PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Director_Category_Admin'];
            insert new PermissionSetAssignment(AssigneeId = admin.Id, PermissionSetId = ps.Id);
        }
        DirectorCategorySharingTriggerHandler.bypass = true;
        insert new Director_Category_Mapping__c(Director_Role__c = ROLE_A, Category__c = 'B2B', Active__c = true);
        DirectorCategorySharingTriggerHandler.bypass = false;
    }

    private static User admin() {
        return [SELECT Id FROM User WHERE Alias = 'dcmadm' AND Email = 'dcm.admin@example.com' LIMIT 1];
    }

    private static Map<String, String> row(String role, String category) {
        return new Map<String, String>{ 'role' => role, 'category' => category };
    }

    @IsTest
    static void getMappingDataReturnsMappingsRolesAndUnmapped() {
        DirectorCategoryMappingController.MappingData data;
        System.runAs(admin()) {
            data = DirectorCategoryMappingController.getMappingData();
        }
        Assert.areEqual(1, data.mappings.size(), 'One mapping');
        Assert.areEqual(ROLE_A_LABEL, data.mappings[0].roleLabel, 'Role label resolved');
        Assert.isTrue(data.mappings[0].roleFound, 'Role exists');
        Assert.isFalse(data.unmappedCategories.contains('B2B'), 'Mapped Category not listed as unmapped');
        Assert.isTrue(data.unmappedCategories.contains('Normal Patient'), 'Unmapped Category listed');
        Assert.isFalse(data.roles.isEmpty(), 'Roles returned');
    }

    @IsTest
    static void saveEditAndDeleteMapping() {
        DirectorCategorySharingTriggerHandler.bypass = true;
        System.runAs(admin()) {
            DirectorCategoryMappingController.MappingData data =
                DirectorCategoryMappingController.saveMapping(null, ROLE_B, 'Private Insurance', true);
            Assert.areEqual(2, data.mappings.size(), 'Mapping added');

            Director_Category_Mapping__c created = [
                SELECT Id FROM Director_Category_Mapping__c WHERE Category__c = 'Private Insurance'
            ];
            data = DirectorCategoryMappingController.saveMapping(created.Id, ROLE_A, 'Private Insurance', false);
            Director_Category_Mapping__c edited = [
                SELECT Director_Role__c, Active__c FROM Director_Category_Mapping__c WHERE Id = :created.Id
            ];
            Assert.areEqual(ROLE_A, edited.Director_Role__c, 'Role updated');
            Assert.isFalse(edited.Active__c, 'Deactivated');

            data = DirectorCategoryMappingController.deleteMapping(created.Id);
            Assert.areEqual(1, data.mappings.size(), 'Mapping deleted');
        }
    }

    @IsTest
    static void saveDuplicateCategoryGivesFriendlyError() {
        DirectorCategorySharingTriggerHandler.bypass = true;
        System.runAs(admin()) {
            try {
                DirectorCategoryMappingController.saveMapping(null, ROLE_B, 'B2B', true);
                Assert.fail('Duplicate Category should be rejected');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('one director only'), e.getMessage());
            }
        }
    }

    @IsTest
    static void previewImportClassifiesRows() {
        List<DirectorCategoryMappingController.ImportRow> result;
        System.runAs(admin()) {
            result = DirectorCategoryMappingController.previewImport(new List<Map<String, String>>{
                row(ROLE_A_LABEL, 'B2B'),               // unchanged (matched by label)
                row(ROLE_B, 'Private Insurance'),       // new (matched by API name)
                row('Missing Role', 'Companies'),       // error: role
                row(ROLE_A, 'Not A Category'),          // error: category
                row(ROLE_B, 'private insurance'),       // error: duplicate in file
                row('', 'Clinics')                      // error: blank
            });
        }
        Assert.areEqual('Unchanged', result[0].action, 'Same role and Category');
        Assert.areEqual('New', result[1].action, 'New Category');
        Assert.areEqual('Error', result[2].action, 'Unknown role');
        Assert.areEqual('Error', result[3].action, 'Unknown Category');
        Assert.areEqual('Error', result[4].action, 'Duplicate Category in file');
        Assert.areEqual('Error', result[5].action, 'Blank role');
        Assert.areEqual(2, result[0].rowNumber, 'Row numbers follow the sheet (header is row 1)');
    }

    @IsTest
    static void applyImportUpsertsByCategory() {
        DirectorCategorySharingTriggerHandler.bypass = true;
        System.runAs(admin()) {
            List<DirectorCategoryMappingController.ImportRow> preview =
                DirectorCategoryMappingController.previewImport(new List<Map<String, String>>{ row(ROLE_B, 'B2B') });
            Assert.areEqual('Update', preview[0].action, 'Moving a Category to another role is an update');

            DirectorCategoryMappingController.applyImport(new List<Map<String, String>>{
                row(ROLE_B, 'B2B'),
                row(ROLE_B, 'Private Insurance'),
                row('Missing Role', 'Companies')
            });
        }
        Map<String, String> roleByCategory = new Map<String, String>();
        for (Director_Category_Mapping__c m : [SELECT Category__c, Director_Role__c FROM Director_Category_Mapping__c]) {
            roleByCategory.put(m.Category__c, m.Director_Role__c);
        }
        Assert.areEqual(2, roleByCategory.size(), 'Error rows are skipped, no duplicates created');
        Assert.areEqual(ROLE_B, roleByCategory.get('B2B'), 'B2B moved to role B');
        Assert.areEqual(ROLE_B, roleByCategory.get('Private Insurance'), 'New mapping created');
    }

    @IsTest
    static void recalculateAllStartsBatch() {
        Id jobId;
        System.runAs(admin()) {
            Test.startTest();
            jobId = DirectorCategoryMappingController.recalculateAll();
            Test.stopTest();
        }
        Assert.isNotNull(jobId, 'Batch job started');
    }

    @IsTest
    static void userWithoutPermissionIsBlocked() {
        User noPerm;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
            noPerm = new User(
                FirstName = 'Dcm',
                LastName = 'NoPerm',
                Alias = 'dcmnop',
                External_Id__c = 'DCM-TEST-NOPERM',
                Email = 'dcm.noperm@example.com',
                Username = 'dcm.noperm.' + System.currentTimeMillis() + '@example.com',
                ProfileId = p.Id,
                TimeZoneSidKey = 'Africa/Cairo',
                LocaleSidKey = 'en_US',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'en_US'
            );
            insert noPerm;
        }
        System.runAs(noPerm) {
            try {
                DirectorCategoryMappingController.getMappingData();
                Assert.fail('Should require the custom permission');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Manage Director Categories'), e.getMessage());
            }
        }
    }
}