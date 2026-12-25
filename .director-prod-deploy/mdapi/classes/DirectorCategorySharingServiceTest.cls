@IsTest
private class DirectorCategorySharingServiceTest {

    private static final String ROLE_A = 'DCS_Test_Director_A';
    private static final String ROLE_B = 'DCS_Test_Director_B';
    private static final String CAT_A = 'B2B';
    private static final String CAT_B = 'Private Insurance';
    private static final String CAT_UNMAPPED = 'Normal Patient';

    @TestSetup
    static void setup() {
        TestDataFactory.createCustomSettings(true);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new List<UserRole>{
                new UserRole(Name = 'DCS Test Director A', DeveloperName = ROLE_A),
                new UserRole(Name = 'DCS Test Director B', DeveloperName = ROLE_B)
            };
        }
        DirectorCategorySharingTriggerHandler.bypass = true;
        insert new List<Director_Category_Mapping__c>{
            new Director_Category_Mapping__c(Director_Role__c = ROLE_A, Category__c = CAT_A, Active__c = true),
            new Director_Category_Mapping__c(Director_Role__c = ROLE_B, Category__c = CAT_B, Active__c = true)
        };
        DirectorCategorySharingTriggerHandler.bypass = false;
    }

    private static Id roleGroupId(String roleName) {
        return DirectorCategorySharingService.getRoleGroupIds(new Set<String>{ roleName }).get(roleName);
    }

    private static Account newAccount(String name, String category) {
        return new Account(Name = name, AccountType__c = 'Corporate Lead', Category__c = category);
    }

    private static Account_Activity__c newActivity(Id accountId) {
        return new Account_Activity__c(
            Account__c = accountId,
            Activity_Date__c = Date.today(),
            Activity_Type__c = Account_Activity__c.Activity_Type__c.getDescribe().getPicklistValues()[0].getValue(),
            Gift_Type__c = Account_Activity__c.Gift_Type__c.getDescribe().getPicklistValues()[0].getValue()
        );
    }

    private static List<Account_Activity__Share> directorShares(Id activityId) {
        return [
            SELECT UserOrGroupId, AccessLevel
            FROM Account_Activity__Share
            WHERE ParentId = :activityId AND RowCause = :DirectorCategorySharingService.APEX_ROW_CAUSE
        ];
    }

    @IsTest
    static void insertSharesReadWithMappedRoleGroup() {
        Account acc = newAccount('DCS Mapped', CAT_A);
        insert acc;

        Test.startTest();
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;
        Test.stopTest();

        List<Account_Activity__Share> shares = directorShares(activity.Id);
        Assert.areEqual(1, shares.size(), 'One director share expected');
        Assert.areEqual(roleGroupId(ROLE_A), shares[0].UserOrGroupId, 'Shared with the mapped role group');
        Assert.areEqual('Read', shares[0].AccessLevel, 'Directors get read-only access');
    }

    @IsTest
    static void unmappedCategoryIsNotShared() {
        Account acc = newAccount('DCS Unmapped', CAT_UNMAPPED);
        insert acc;

        Test.startTest();
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;
        Test.stopTest();

        Assert.areEqual(0, directorShares(activity.Id).size(), 'Unmapped categories stay hidden from directors');
    }

    @IsTest
    static void categoryChangeMovesAccessToNewDirector() {
        Account acc = newAccount('DCS Move', CAT_A);
        insert acc;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;

        Test.startTest();
        acc.Category__c = CAT_B;
        update acc; // queueable runs at stopTest
        Test.stopTest();

        List<Account_Activity__Share> shares = directorShares(activity.Id);
        Assert.areEqual(1, shares.size(), 'Exactly one director share after the move');
        Assert.areEqual(roleGroupId(ROLE_B), shares[0].UserOrGroupId, 'Access moved to the new Category director');
    }

    @IsTest
    static void categoryChangeToUnmappedRemovesAccess() {
        Account acc = newAccount('DCS Remove', CAT_A);
        insert acc;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;
        Assert.areEqual(1, directorShares(activity.Id).size(), 'Shared before the change');

        Test.startTest();
        acc.Category__c = CAT_UNMAPPED;
        update acc;
        Test.stopTest();

        Assert.areEqual(0, directorShares(activity.Id).size(), 'Access removed when Category is unmapped');
    }

    @IsTest
    static void deactivatedMappingIsRemovedByBatch() {
        Account acc = newAccount('DCS Deactivate', CAT_A);
        insert acc;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;

        DirectorCategorySharingTriggerHandler.bypass = true;
        Director_Category_Mapping__c mapping = [
            SELECT Id FROM Director_Category_Mapping__c WHERE Category__c = :CAT_A
        ];
        mapping.Active__c = false;
        update mapping;
        DirectorCategorySharingTriggerHandler.bypass = false;
        DirectorCategorySharingService.resetCache();

        Test.startTest();
        Database.executeBatch(
            new DirectorCategorySharingBatch(new Set<String>{ CAT_A }, new Set<String>{ ROLE_A }),
            DirectorCategorySharingBatch.SCOPE_SIZE
        );
        Test.stopTest();

        Assert.areEqual(0, directorShares(activity.Id).size(), 'Inactive mapping grants no access');
    }

    @IsTest
    static void mappingChangeTriggerStartsBatchThatShares() {
        Account acc = newAccount('DCS New Mapping', CAT_UNMAPPED);
        insert acc;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;
        Assert.areEqual(0, directorShares(activity.Id).size(), 'Not shared before mapping exists');

        Test.startTest();
        insert new Director_Category_Mapping__c(Director_Role__c = ROLE_A, Category__c = CAT_UNMAPPED);
        Test.stopTest();

        List<Account_Activity__Share> shares = directorShares(activity.Id);
        Assert.areEqual(1, shares.size(), 'New mapping shares existing records');
        Assert.areEqual(roleGroupId(ROLE_A), shares[0].UserOrGroupId, 'Shared with the new mapping role');
    }

    @IsTest
    static void fullRebuildRepairsMissingShares() {
        Account acc = newAccount('DCS Full', CAT_B);
        insert acc;
        DirectorCategorySharingTriggerHandler.bypass = true;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;
        DirectorCategorySharingTriggerHandler.bypass = false;
        Assert.areEqual(0, directorShares(activity.Id).size(), 'Bypassed insert has no share yet');

        Test.startTest();
        DirectorCategorySharingBatch.runAll();
        Test.stopTest();

        Assert.areEqual(1, directorShares(activity.Id).size(), 'Full rebuild creates the missing share');
    }

    @IsTest
    static void syncIsIdempotent() {
        Account acc = newAccount('DCS Idempotent', CAT_A);
        insert acc;
        Account_Activity__c activity = newActivity(acc.Id);
        insert activity;

        Test.startTest();
        DirectorCategorySharingService.syncForAccounts(new Set<Id>{ acc.Id });
        DirectorCategorySharingService.syncForAccounts(new Set<Id>{ acc.Id });
        Test.stopTest();

        Assert.areEqual(1, directorShares(activity.Id).size(), 'Re-running sync does not duplicate shares');
    }

    @IsTest
    static void visitAndAssignedUserGetDirectorShares() {
        Account acc = newAccount('DCS Visit', CAT_B);
        insert acc;
        String token = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User auUser = new User(
            Alias = ('dcs' + token).left(8),
            Email = 'dcs' + token + '@example.com',
            LastName = 'DcsAu',
            ProfileId = p.Id,
            Username = 'dcs.au.' + token + '@example.com',
            External_Id__c = 'DCS_AU_' + token,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Africa/Cairo'
        );
        insert auUser;

        Test.startTest();
        Visit__c visit = new Visit__c(Account__c = acc.Id, Assigned_To__c = auUser.Id);
        insert visit;
        Assigned_User__c au = new Assigned_User__c(
            Account__c = acc.Id,
            User__c = auUser.Id,
            Type__c = 'Account Manager',
            Status__c = 'Active'
        );
        insert au;
        Test.stopTest();

        Id groupB = roleGroupId(ROLE_B);
        Assert.areEqual(1, [
            SELECT COUNT() FROM Visit__Share
            WHERE ParentId = :visit.Id AND UserOrGroupId = :groupB
              AND RowCause = :DirectorCategorySharingService.APEX_ROW_CAUSE
        ], 'Visit shared with the director role');
        Assert.areEqual(1, [
            SELECT COUNT() FROM Assigned_User__Share
            WHERE ParentId = :au.Id AND UserOrGroupId = :groupB
              AND RowCause = :DirectorCategorySharingService.APEX_ROW_CAUSE
        ], 'Assigned User shared with the director role');
    }

    @IsTest
    static void opportunityGetsManualReadShare() {
        Account acc = newAccount('DCS Opp', CAT_A);
        insert acc;

        Test.startTest();
        Opportunity opp = new Opportunity(
            Name = 'DCS Opp',
            CloseDate = Date.today(),
            StageName = 'Pricing',
            AccountId = acc.Id,
            Contract_Copy_Uploaded__c = true,
            Tax_Card_Uploaded__c = true,
            Discount_Letter_or_Card_ID_Uploaded__c = true,
            Client_Referral_Letter_Uploaded__c = true
        );
        insert opp;
        Test.stopTest();

        List<OpportunityShare> shares = [
            SELECT OpportunityAccessLevel, RowCause
            FROM OpportunityShare
            WHERE OpportunityId = :opp.Id AND UserOrGroupId = :roleGroupId(ROLE_A)
        ];
        Assert.areEqual(1, shares.size(), 'Opportunity shared with the director role group');
        Assert.areEqual('Read', shares[0].OpportunityAccessLevel, 'Read-only on Opportunity');
        Assert.areEqual('Manual', shares[0].RowCause, 'Standard objects use Manual shares');
    }

    @IsTest
    static void opportunityFromExcludedCreatorProfileIsNotShared() {
        Account acc = newAccount('DCS Opp Excluded', CAT_A);
        insert acc;
        Opportunity opp = new Opportunity(
            Name = 'DCS Opp Excluded',
            CloseDate = Date.today(),
            StageName = 'Pricing',
            AccountId = acc.Id,
            Contract_Copy_Uploaded__c = true,
            Tax_Card_Uploaded__c = true,
            Discount_Letter_or_Card_ID_Uploaded__c = true,
            Client_Referral_Letter_Uploaded__c = true
        );
        insert opp;
        Id groupA = roleGroupId(ROLE_A);
        Assert.areEqual(1, [SELECT COUNT() FROM OpportunityShare WHERE OpportunityId = :opp.Id AND UserOrGroupId = :groupA],
            'Shared while the creator profile is not excluded');

        // Treat the running user's profile as the integration profile (the TRX importer).
        String profileName = [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId()].Profile.Name;
        DirectorCategorySharingService.targetFor('Opportunity').excludedValues =
            new Set<String>{ DirectorCategorySharingService.normalize(profileName) };

        Test.startTest();
        DirectorCategorySharingService.syncRecords('Opportunity', new Set<Id>{ opp.Id });
        Test.stopTest();

        Assert.areEqual(0, [SELECT COUNT() FROM OpportunityShare WHERE OpportunityId = :opp.Id AND UserOrGroupId = :groupA],
            'Opportunities created by an excluded profile get no director access, and stale shares are removed');
    }

    @IsTest
    static void excludedCreatorProfilesComeFromLabel() {
        Opportunity imported = (Opportunity) JSON.deserialize(
            '{"attributes":{"type":"Opportunity"},"CreatedBy":{"attributes":{"type":"User"},'
            + '"Profile":{"attributes":{"type":"Profile"},"Name":"Minimum Access - API Only Integrations"}}}',
            Opportunity.class
        );
        DirectorCategorySharingService.Target t = DirectorCategorySharingService.targetFor('Opportunity');
        Assert.isTrue(DirectorCategorySharingService.getExcludedCreatorProfiles().contains('minimum access - api only integrations'),
            'Integration profile is excluded by default');
        Assert.isTrue(t.isExcluded(imported), 'Integration-created Opportunity is excluded');
        Assert.isFalse(t.isExcluded(new Opportunity()), 'Record with no creator profile is not excluded');
    }

    @IsTest
    static void validationRejectsUnknownCategoryAndRole() {
        Test.startTest();
        Database.SaveResult badCategory = Database.insert(
            new Director_Category_Mapping__c(Director_Role__c = ROLE_A, Category__c = 'Not A Real Category'), false
        );
        Database.SaveResult badRole = Database.insert(
            new Director_Category_Mapping__c(Director_Role__c = 'No_Such_Role_XYZ', Category__c = CAT_UNMAPPED), false
        );
        Test.stopTest();

        Assert.isFalse(badCategory.isSuccess(), 'Unknown Category is rejected');
        Assert.isFalse(badRole.isSuccess(), 'Unknown role is rejected');
    }

    @IsTest
    static void duplicateCategoryIsRejected() {
        Test.startTest();
        Database.SaveResult result = Database.insert(
            new Director_Category_Mapping__c(Director_Role__c = ROLE_B, Category__c = CAT_A), false
        );
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'A Category can belong to one director only');
    }

    // ------------------------------------------------------------------
    // Account, Lead, ATR and AU-Visit
    // ------------------------------------------------------------------

    private static List<AccountShare> directorAccountShares(Id accountId) {
        return [
            SELECT UserOrGroupId, AccountAccessLevel, RowCause
            FROM AccountShare
            WHERE AccountId = :accountId AND RowCause = 'Manual'
              AND UserOrGroupId IN :DirectorCategorySharingService.getDirectorGroupIds()
        ];
    }

    /** A non-director manual share, standing in for an Assigned User share. */
    private static Id insertOtherManualShare(Id accountId) {
        Group other = new Group(Name = 'DCS Other Grantee', Type = 'Regular');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert other;
        }
        insert new AccountShare(
            AccountId = accountId, UserOrGroupId = other.Id,
            AccountAccessLevel = 'Read', OpportunityAccessLevel = 'None', CaseAccessLevel = 'None'
        );
        return other.Id;
    }

    @IsTest
    static void accountIsSharedWithoutAnyAssignedUser() {
        Test.startTest();
        Account acc = newAccount('DCS Account', CAT_A);
        insert acc;
        Test.stopTest();

        List<AccountShare> shares = directorAccountShares(acc.Id);
        Assert.areEqual(1, shares.size(), 'Account shared by Category alone, no AU needed');
        Assert.areEqual(roleGroupId(ROLE_A), shares[0].UserOrGroupId, 'Shared with the mapped role group');
        Assert.areEqual('Read', shares[0].AccountAccessLevel, 'Read-only Account access');
    }

    @IsTest
    static void accountCategoryChangeMovesAccountShare() {
        Account acc = newAccount('DCS Account Move', CAT_A);
        insert acc;

        Test.startTest();
        acc.Category__c = CAT_B;
        update acc;
        Test.stopTest();

        List<AccountShare> shares = directorAccountShares(acc.Id);
        Assert.areEqual(1, shares.size(), 'One director share after the move');
        Assert.areEqual(roleGroupId(ROLE_B), shares[0].UserOrGroupId, 'Moved to the new Category director');
    }

    @IsTest
    static void assignedUserShareCleanupKeepsDirectorShare() {
        Account acc = newAccount('DCS AU Cleanup', CAT_A);
        insert acc;
        Id otherGroup = insertOtherManualShare(acc.Id);

        Test.startTest();
        AssignedUserHelperclass.deleteManualAccountShares(
            new List<Assigned_User__c>{ new Assigned_User__c(Account__c = acc.Id) }
        );
        Test.stopTest();

        Assert.areEqual(1, directorAccountShares(acc.Id).size(), 'Director share survives AU cleanup');
        Assert.areEqual(0, [SELECT COUNT() FROM AccountShare WHERE AccountId = :acc.Id AND UserOrGroupId = :otherGroup],
            'Other manual shares are still cleaned up as before');
    }

    @IsTest
    static void orphanShareCleanupKeepsDirectorShare() {
        Account acc = newAccount('DCS Orphan Cleanup', CAT_A);
        insert acc;
        Id otherGroup = insertOtherManualShare(acc.Id);

        Test.startTest();
        Database.executeBatch(new OrphanedAccountShareCleanupBatch(new Set<Id>(), new Set<Id>{ acc.Id }), 200);
        Test.stopTest();

        Assert.areEqual(1, directorAccountShares(acc.Id).size(), 'Director share survives orphan cleanup');
        Assert.areEqual(0, [SELECT COUNT() FROM AccountShare WHERE AccountId = :acc.Id AND UserOrGroupId = :otherGroup],
            'Orphaned non-director shares are still removed');
    }

    @IsTest
    static void leadIsSharedByItsOwnCategory() {
        Test.startTest();
        Lead ld = new Lead(LastName = 'DCS Lead', Company = 'DCS Co', Category__c = CAT_A);
        insert ld;
        Test.stopTest();

        List<LeadShare> shares = [
            SELECT LeadAccessLevel FROM LeadShare
            WHERE LeadId = :ld.Id AND UserOrGroupId = :roleGroupId(ROLE_A)
        ];
        Assert.areEqual(1, shares.size(), 'Lead shared with the director of its Category');
        Assert.areEqual('Read', shares[0].LeadAccessLevel, 'Read-only Lead access');
    }

    @IsTest
    static void leadBatchPassSharesExistingLeads() {
        DirectorCategorySharingTriggerHandler.bypass = true;
        Lead ld = new Lead(LastName = 'DCS Lead Batch', Company = 'DCS Co', Category__c = CAT_B);
        insert ld;
        DirectorCategorySharingTriggerHandler.bypass = false;

        Test.startTest();
        Database.executeBatch(new DirectorCategorySharingBatch().leadPass(), DirectorCategorySharingBatch.SCOPE_SIZE);
        Test.stopTest();

        Assert.areEqual(1, [SELECT COUNT() FROM LeadShare WHERE LeadId = :ld.Id AND UserOrGroupId = :roleGroupId(ROLE_B)],
            'Lead pass shares existing Leads');
    }

    @IsTest
    static void targetRevenueAndAuVisitAreShared() {
        Account acc = newAccount('DCS ATR', CAT_A);
        insert acc;

        Test.startTest();
        AccountTargetRevenue__c atr = new AccountTargetRevenue__c(Account__c = acc.Id);
        insert atr;
        Assigned_User_Visits__c auv = new Assigned_User_Visits__c(Account__c = acc.Id);
        insert auv;
        Test.stopTest();

        Id groupA = roleGroupId(ROLE_A);
        Assert.areEqual(1, [
            SELECT COUNT() FROM AccountTargetRevenue__Share
            WHERE ParentId = :atr.Id AND UserOrGroupId = :groupA
              AND RowCause = :DirectorCategorySharingService.APEX_ROW_CAUSE
        ], 'Account Target Revenue shared with the director');
        Assert.areEqual(1, [
            SELECT COUNT() FROM Assigned_User_Visits__Share
            WHERE ParentId = :auv.Id AND UserOrGroupId = :groupA
              AND RowCause = :DirectorCategorySharingService.APEX_ROW_CAUSE
        ], 'AU-Visit shared with the director');
    }
}