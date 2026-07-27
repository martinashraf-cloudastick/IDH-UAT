@IsTest
private class EmployeePaceHierarchyServiceTest {

  private static User createTestUser(String lastName, Id managerId) {
    Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
    String uniqueToken = String.valueOf(DateTime.now().getTime()) +
      String.valueOf(Math.abs(Crypto.getRandomInteger()));
    User u = new User(
      Alias = lastName.substring(0, Math.min(8, lastName.length())),
      Email = lastName.toLowerCase().replaceAll('[^a-z0-9]', '') + '@test.example.com',
      LastName = lastName,
      ProfileId = p.Id,
      UserName = lastName.toLowerCase().replaceAll('[^a-z0-9]', '') +
        '_hiertest@test.example.com.' +
        uniqueToken,
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_US',
      TimeZoneSidKey = 'America/Los_Angeles',
      ManagerId = managerId,
      External_Id__c = 'HIER_' + uniqueToken
    );
    insert u;
    return u;
  }

  // ---------------------------------------------------------------------------
  // getDescendantUserIds
  // ---------------------------------------------------------------------------

  @IsTest
  static void getDescendantUserIds_nullInput_returnsEmpty() {
    Set<Id> result = EmployeePaceHierarchyService.getDescendantUserIds(null);
    System.assertEquals(0, result.size(), 'null root should return empty set');
  }

  @IsTest
  static void getDescendantUserIds_leafUser_returnsEmpty() {
    User leaf = createTestUser('HierLeaf', null);
    Set<Id> result = EmployeePaceHierarchyService.getDescendantUserIds(leaf.Id);
    System.assertEquals(0, result.size(), 'leaf with no reports should return empty set');
    System.assert(!result.contains(leaf.Id), 'root must not include itself');
  }

  @IsTest
  static void getDescendantUserIds_oneLevel_returnsDirectReports() {
    User manager = createTestUser('HierMgr', null);
    User rep1 = createTestUser('HierRep1', manager.Id);
    User rep2 = createTestUser('HierRep2', manager.Id);

    Set<Id> result = EmployeePaceHierarchyService.getDescendantUserIds(manager.Id);

    System.assertEquals(2, result.size(), 'should include both direct reports');
    System.assert(result.contains(rep1.Id), 'rep1 should be in descendants');
    System.assert(result.contains(rep2.Id), 'rep2 should be in descendants');
    System.assert(!result.contains(manager.Id), 'manager must not include itself');
  }

  @IsTest
  static void getDescendantUserIds_twoLevels_returnsAllDescendants() {
    User manager = createTestUser('HierMgr2', null);
    User midManager = createTestUser('HierMidMgr', manager.Id);
    User rep = createTestUser('HierRep3', midManager.Id);

    Set<Id> result = EmployeePaceHierarchyService.getDescendantUserIds(manager.Id);

    System.assertEquals(2, result.size(), 'should include mid-manager and their report');
    System.assert(result.contains(midManager.Id), 'mid-manager should be in descendants');
    System.assert(result.contains(rep.Id), 'leaf rep should be in descendants');
    System.assert(!result.contains(manager.Id), 'root manager must not include itself');
  }

  @IsTest
  static void getDescendantUserIds_midManager_doesNotSeeUpward() {
    User topManager = createTestUser('HierTop', null);
    User midManager = createTestUser('HierMid', topManager.Id);
    User rep = createTestUser('HierRep4', midManager.Id);

    Set<Id> result = EmployeePaceHierarchyService.getDescendantUserIds(midManager.Id);

    System.assertEquals(1, result.size(), 'mid-manager should only see their own report');
    System.assert(result.contains(rep.Id), 'direct report should be in descendants');
    System.assert(!result.contains(topManager.Id), 'top manager must not appear in mid-manager subtree');
    System.assert(!result.contains(midManager.Id), 'root must not include itself');
  }

  // ---------------------------------------------------------------------------
  // hasDirectReports
  // ---------------------------------------------------------------------------

  @IsTest
  static void hasDirectReports_nullId_returnsFalse() {
    System.assertEquals(
      false,
      EmployeePaceHierarchyService.hasDirectReports(null),
      'null userId should return false'
    );
  }

  @IsTest
  static void hasDirectReports_leafUser_returnsFalse() {
    User leaf = createTestUser('HierLeaf2', null);
    System.assertEquals(
      false,
      EmployeePaceHierarchyService.hasDirectReports(leaf.Id),
      'user with no reports should return false'
    );
  }

  @IsTest
  static void hasDirectReports_manager_returnsTrue() {
    User manager = createTestUser('HierMgr3', null);
    createTestUser('HierRep5', manager.Id);
    System.assertEquals(
      true,
      EmployeePaceHierarchyService.hasDirectReports(manager.Id),
      'user with at least one report should return true'
    );
  }
}