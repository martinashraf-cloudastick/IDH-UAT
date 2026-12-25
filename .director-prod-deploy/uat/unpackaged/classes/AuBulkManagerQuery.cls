public without sharing class AuBulkManagerQuery {

  private static final Integer MAX_ASSIGNMENT_ROWS = 50000;
  private static final Integer ASSIGNMENT_STATUS_ACCOUNT_CHUNK = 1000;

  public static List<User> searchUsers(String term, Integer maxResults) {
    if (String.isBlank(term) || term.trim().length() < 2) {
      return new List<User>();
    }
    String pattern = toLikePattern(term);
    return [
      SELECT Id, Name, External_Id__c, Profile.Name, Company__c,
             IsActive, Full_Time__c
      FROM User
      WHERE IsActive = TRUE
        AND (Name LIKE :pattern OR External_Id__c LIKE :pattern)
      ORDER BY Name ASC
      LIMIT :maxResults
    ];
  }

  public static User loadUser(Id userId) {
    List<User> users = [
      SELECT Id, Name, External_Id__c, Profile.Name, Company__c,
             IsActive
      FROM User
      WHERE Id = :userId
      LIMIT 1
    ];
    return users.isEmpty() ? null : users[0];
  }

  public static List<SObject> loadActiveAUsByUser(Id userId, Boolean isAuv) {
    String q =
      assignmentSelect(isAuv) +
      ' WHERE User__c = :userId AND Status__c = \'Active\'' +
      ' ORDER BY Account__r.Name ASC LIMIT ' + MAX_ASSIGNMENT_ROWS;
    return Database.query(q);
  }

  public static List<SObject> loadActiveAUsByUserAndAccounts(
    Id userId,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    if (accountIds == null || accountIds.isEmpty()) {
      return new List<SObject>();
    }
    String q =
      assignmentSelect(isAuv) +
      ' WHERE User__c = :userId AND Account__c IN :accountIds' +
      ' AND Status__c = \'Active\' ORDER BY Account__r.Name ASC LIMIT ' +
      MAX_ASSIGNMENT_ROWS;
    return Database.query(q);
  }

  public static List<SObject> loadActiveAUsByUsersAndAccounts(
    Set<Id> userIds,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    if (userIds == null || userIds.isEmpty() || accountIds == null || accountIds.isEmpty()) {
      return new List<SObject>();
    }
    List<SObject> combined = new List<SObject>();
    List<Id> accountIdList = new List<Id>(accountIds);
    for (Integer offset = 0; offset < accountIdList.size(); offset += ASSIGNMENT_STATUS_ACCOUNT_CHUNK) {
      Set<Id> accountChunk = new Set<Id>();
      Integer endIdx = Math.min(
        offset + ASSIGNMENT_STATUS_ACCOUNT_CHUNK,
        accountIdList.size()
      );
      for (Integer i = offset; i < endIdx; i++) {
        accountChunk.add(accountIdList[i]);
      }
      String q =
        assignmentSelect(isAuv) +
        ' WHERE User__c IN :userIds AND Account__c IN :accountChunk' +
        ' AND Status__c = \'Active\' ORDER BY Account__r.Name ASC LIMIT ' +
        MAX_ASSIGNMENT_ROWS;
      combined.addAll(Database.query(q));
    }
    return combined;
  }

  public static List<SObject> loadAssignmentsByIds(
    List<Id> assignmentIds,
    Boolean isAuv
  ) {
    if (assignmentIds == null || assignmentIds.isEmpty()) {
      return new List<SObject>();
    }
    String q =
      assignmentSelect(isAuv) +
      ' WHERE Id IN :assignmentIds AND Status__c = \'Active\'';
    return Database.query(q);
  }

  public static List<SObject> loadActiveAUsByAccounts(
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    if (accountIds == null || accountIds.isEmpty()) {
      return new List<SObject>();
    }
    String q =
      'SELECT Id, Account__c, User__c, User__r.Name, User__r.External_Id__c, Status__c' +
      ' FROM ' + objectName(isAuv) +
      ' WHERE Account__c IN :accountIds AND Status__c = \'Active\'';
    return Database.query(q);
  }

  public static Map<Id, SObject> loadExistingAUsForUser(
    Id userId,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    if (userId == null) {
      return new Map<Id, SObject>();
    }
    Map<Id, SObject> result = loadExistingAUsForUsers(
      new Set<Id>{ userId },
      accountIds,
      isAuv
    ).get(userId);
    return result != null ? result : new Map<Id, SObject>();
  }

  public static Map<Id, User> loadUsersByExternalIds(Set<String> externalIds) {
    Map<Id, User> byId = new Map<Id, User>();
    if (externalIds == null || externalIds.isEmpty()) {
      return byId;
    }
    for (User u : [
      SELECT Id, Name, External_Id__c, Profile.Name, Company__c, IsActive
      FROM User
      WHERE External_Id__c IN :externalIds AND IsActive = TRUE
    ]) {
      byId.put(u.Id, u);
    }
    return byId;
  }

  public static String normalizeUserExternalId(String raw) {
    if (String.isBlank(raw)) {
      return raw;
    }
    String trimmed = raw.trim();
    try {
      Decimal asDecimal = Decimal.valueOf(trimmed);
      Decimal normalized = asDecimal.stripTrailingZeros();
      if (normalized.scale() <= 0) {
        return String.valueOf(normalized.longValue());
      }
    } catch (Exception e) {
      // Not a numeric external id; use as-is.
    }
    return trimmed;
  }

  public static Map<String, Id> mapUserExternalIdsToIds(Set<String> externalIds) {
    return mapUserExternalIdsToIds(externalIds, true);
  }

  /** When activeOnly is false (AU-Commission Excel), inactive users resolve by External Id. */
  public static Map<String, Id> mapUserExternalIdsToIds(
    Set<String> externalIds,
    Boolean activeOnly
  ) {
    Map<String, Id> result = new Map<String, Id>();
    if (externalIds == null || externalIds.isEmpty()) {
      return result;
    }
    Set<String> queryIds = new Set<String>();
    for (String raw : externalIds) {
      if (String.isBlank(raw)) {
        continue;
      }
      queryIds.add(normalizeUserExternalId(raw));
    }
    if (queryIds.isEmpty()) {
      return result;
    }
    List<User> users;
    if (activeOnly == false) {
      users = [
        SELECT Id, External_Id__c
        FROM User
        WHERE External_Id__c IN :queryIds
      ];
    } else {
      users = [
        SELECT Id, External_Id__c
        FROM User
        WHERE External_Id__c IN :queryIds AND IsActive = TRUE
      ];
    }
    for (User u : users) {
      if (String.isNotBlank(u.External_Id__c)) {
        String key = normalizeUserExternalId(u.External_Id__c).toLowerCase();
        result.put(key, u.Id);
      }
    }
    return result;
  }

  public static Set<Id> expandAccountIdsByCleanId(Set<Id> seedAccountIds) {
    Set<Id> expanded = new Set<Id>();
    if (seedAccountIds == null || seedAccountIds.isEmpty()) {
      return expanded;
    }
    expanded.addAll(seedAccountIds);
    Set<String> regions = new Set<String>();
    for (Account acc : [
      SELECT Id, External_Id_Clean_Region__c
      FROM Account
      WHERE Id IN :seedAccountIds AND External_Id_Clean_Region__c != NULL
    ]) {
      regions.add(acc.External_Id_Clean_Region__c.trim());
    }
    if (regions.isEmpty()) {
      return expanded;
    }
    for (Account acc : [
      SELECT Id
      FROM Account
      WHERE External_Id_Clean_Region__c IN :regions
      LIMIT 50000
    ]) {
      expanded.add(acc.Id);
    }
    return expanded;
  }

  public static List<Account> resolveAccountsForBulkKeys(Set<String> keys) {
    if (keys == null || keys.isEmpty()) {
      return new List<Account>();
    }
    Set<String> normalized = new Set<String>();
    for (String key : keys) {
      if (String.isNotBlank(key)) {
        normalized.add(key.trim());
      }
    }
    if (normalized.isEmpty()) {
      return new List<Account>();
    }

    return [
      SELECT Id, Name, External_Id_Clean_Region__c, External_Id_Clean__c, External_Id__c
      FROM Account
      WHERE External_Id_Clean_Region__c IN :normalized
      LIMIT 50000
    ];
  }

  public static Map<String, List<Account>> mapAccountsByBulkKeys(Set<String> keys) {
    Map<String, List<Account>> byRegion = new Map<String, List<Account>>();
    if (keys == null || keys.isEmpty()) {
      return byRegion;
    }
    Set<String> normalized = normalizeBulkKeys(keys);
    if (normalized.isEmpty()) {
      return byRegion;
    }
    for (String region : normalized) {
      byRegion.put(region, new List<Account>());
    }
    for (Account acc : resolveAccountsForBulkKeys(normalized)) {
      if (String.isBlank(acc.External_Id_Clean_Region__c)) {
        continue;
      }
      String regionKey = acc.External_Id_Clean_Region__c.trim();
      if (!byRegion.containsKey(regionKey)) {
        byRegion.put(regionKey, new List<Account>());
      }
      byRegion.get(regionKey).add(acc);
    }
    return byRegion;
  }

  /** One account per Excel identifier; avoids fan-out and 50k query-row limits. */
  public static Map<String, Account> mapSingleAccountByBulkKeys(Set<String> keys) {
    Map<String, Account> resolved = new Map<String, Account>();
    Set<String> ambiguous = new Set<String>();
    Set<String> normalized = normalizeBulkKeys(keys);
    if (normalized.isEmpty()) {
      return resolved;
    }
    List<String> keyList = new List<String>(normalized);
    for (Integer offset = 0; offset < keyList.size(); offset += 8000) {
      Set<String> chunk = new Set<String>();
      Integer endIdx = Math.min(offset + 8000, keyList.size());
      for (Integer i = offset; i < endIdx; i++) {
        chunk.add(keyList[i]);
      }
      mapSingleAccountByBulkKeysChunk(chunk, resolved, ambiguous);
    }
    return resolved;
  }

  private static void mapSingleAccountByBulkKeysChunk(
    Set<String> normalized,
    Map<String, Account> resolved,
    Set<String> ambiguous
  ) {
    if (normalized == null || normalized.isEmpty()) {
      return;
    }

    for (Account acc : [
      SELECT Id, Name, External_Id_Clean_Region__c, External_Id_Clean__c, External_Id__c
      FROM Account
      WHERE External_Id_Clean__c IN :normalized OR External_Id__c IN :normalized
    ]) {
      if (
        String.isNotBlank(acc.External_Id_Clean__c) &&
        normalized.contains(acc.External_Id_Clean__c.trim())
      ) {
        registerBulkKeyMatch(resolved, ambiguous, acc.External_Id_Clean__c.trim(), acc);
      }
      if (
        String.isNotBlank(acc.External_Id__c) &&
        normalized.contains(acc.External_Id__c.trim())
      ) {
        registerBulkKeyMatch(resolved, ambiguous, acc.External_Id__c.trim(), acc);
      }
    }

    Set<String> unresolved = new Set<String>();
    for (String key : normalized) {
      if (!resolved.containsKey(key) && !ambiguous.contains(key)) {
        unresolved.add(key);
      }
    }
    if (unresolved.isEmpty()) {
      return;
    }
    List<String> unresolvedList = new List<String>(unresolved);
    for (Integer offset = 0; offset < unresolvedList.size(); offset += 8000) {
      Set<String> regionChunk = new Set<String>();
      Integer endIdx = Math.min(offset + 8000, unresolvedList.size());
      for (Integer i = offset; i < endIdx; i++) {
        regionChunk.add(unresolvedList[i]);
      }
      for (Account acc : [
        SELECT Id, Name, External_Id_Clean_Region__c, External_Id_Clean__c, External_Id__c
        FROM Account
        WHERE External_Id_Clean_Region__c IN :regionChunk
        LIMIT 10000
      ]) {
        if (String.isBlank(acc.External_Id_Clean_Region__c)) {
          continue;
        }
        registerBulkKeyMatch(
          resolved,
          ambiguous,
          acc.External_Id_Clean_Region__c.trim(),
          acc
        );
      }
    }
  }

  /**
   * Lightweight preview lookup: Active rows + inactive pair keys per chunk,
   * avoids scanning full assignment history and aggregate 2k row limit.
   */
  public static Map<Id, Map<Id, String>> loadAssignmentStatusByUserAccount(
    Set<Id> userIds,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    Map<Id, Map<Id, String>> result = new Map<Id, Map<Id, String>>();
    if (userIds == null || userIds.isEmpty() || accountIds == null || accountIds.isEmpty()) {
      return result;
    }
    for (Id userId : userIds) {
      result.put(userId, new Map<Id, String>());
    }
    String obj = objectName(isAuv);
    List<Id> accountIdList = new List<Id>(accountIds);
    for (Integer offset = 0; offset < accountIdList.size(); offset += ASSIGNMENT_STATUS_ACCOUNT_CHUNK) {
      Set<Id> accountChunk = new Set<Id>();
      Integer endIdx = Math.min(
        offset + ASSIGNMENT_STATUS_ACCOUNT_CHUNK,
        accountIdList.size()
      );
      for (Integer i = offset; i < endIdx; i++) {
        accountChunk.add(accountIdList[i]);
      }
      for (SObject rec : Database.query(
        'SELECT User__c, Account__c FROM ' + obj +
          ' WHERE User__c IN :userIds AND Account__c IN :accountChunk AND Status__c = \'Active\''
      )) {
        Id userId = (Id) rec.get('User__c');
        Id acctId = (Id) rec.get('Account__c');
        Map<Id, String> byAccount = result.get(userId);
        if (byAccount != null) {
          byAccount.put(acctId, 'Active');
        }
      }
      for (SObject rec : Database.query(
        'SELECT User__c, Account__c FROM ' + obj +
          ' WHERE User__c IN :userIds AND Account__c IN :accountChunk AND Status__c = \'Inactive\'' +
          ' ORDER BY User__c, Account__c, LastModifiedDate DESC'
      )) {
        Id userId = (Id) rec.get('User__c');
        Id acctId = (Id) rec.get('Account__c');
        Map<Id, String> byAccount = result.get(userId);
        if (byAccount == null || byAccount.containsKey(acctId)) {
          continue;
        }
        byAccount.put(acctId, 'Inactive');
      }
    }
    return result;
  }

  private static Set<String> normalizeBulkKeys(Set<String> keys) {
    Set<String> normalized = new Set<String>();
    if (keys == null) {
      return normalized;
    }
    for (String key : keys) {
      if (String.isNotBlank(key)) {
        normalized.add(key.trim());
      }
    }
    return normalized;
  }

  private static void registerBulkKeyMatch(
    Map<String, Account> resolved,
    Set<String> ambiguous,
    String key,
    Account acc
  ) {
    if (ambiguous.contains(key)) {
      return;
    }
    if (resolved.containsKey(key)) {
      resolved.remove(key);
      ambiguous.add(key);
    } else {
      resolved.put(key, acc);
    }
  }

  public static Map<Id, Map<Id, SObject>> loadExistingAUsForUsers(
    Set<Id> userIds,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    Map<Id, Map<Id, SObject>> result = new Map<Id, Map<Id, SObject>>();
    if (userIds == null || userIds.isEmpty() || accountIds == null || accountIds.isEmpty()) {
      return result;
    }
    for (Id userId : userIds) {
      result.put(userId, new Map<Id, SObject>());
    }
    String extra = isAuv == true ? 'Source_Assigned_User__c' : 'Type__c';
    String obj = objectName(isAuv);
    List<Id> accountIdList = new List<Id>(accountIds);
    for (Integer offset = 0; offset < accountIdList.size(); offset += ASSIGNMENT_STATUS_ACCOUNT_CHUNK) {
      Set<Id> accountChunk = new Set<Id>();
      Integer endIdx = Math.min(
        offset + ASSIGNMENT_STATUS_ACCOUNT_CHUNK,
        accountIdList.size()
      );
      for (Integer i = offset; i < endIdx; i++) {
        accountChunk.add(accountIdList[i]);
      }
      for (SObject rec : Database.query(
        'SELECT Id, User__c, Account__c, Status__c, Company__c, ' + extra +
          ' FROM ' + obj +
          ' WHERE User__c IN :userIds AND Account__c IN :accountChunk AND Status__c = \'Active\''
      )) {
        result.get((Id) rec.get('User__c')).put((Id) rec.get('Account__c'), rec);
      }
      for (SObject rec : Database.query(
        'SELECT Id, User__c, Account__c, Status__c, Company__c, ' + extra +
          ' FROM ' + obj +
          ' WHERE User__c IN :userIds AND Account__c IN :accountChunk AND Status__c = \'Inactive\'' +
          ' ORDER BY User__c, Account__c, LastModifiedDate DESC'
      )) {
        Map<Id, SObject> byAccount = result.get((Id) rec.get('User__c'));
        Id acctId = (Id) rec.get('Account__c');
        if (!byAccount.containsKey(acctId)) {
          byAccount.put(acctId, rec);
        }
      }
    }
    return result;
  }

  public static Map<Id, Id> loadSourceAssignedUserIds(
    Id userId,
    Set<Id> accountIds
  ) {
    Map<Id, Id> result = loadSourceAssignedUserIdsForUsers(
      new Set<Id>{ userId },
      accountIds
    ).get(userId);
    return result != null ? result : new Map<Id, Id>();
  }

  public static Map<Id, Map<Id, Id>> loadSourceAssignedUserIdsForUsers(
    Set<Id> userIds,
    Set<Id> accountIds
  ) {
    Map<Id, Map<Id, Id>> result = new Map<Id, Map<Id, Id>>();
    if (userIds == null || userIds.isEmpty() || accountIds == null || accountIds.isEmpty()) {
      return result;
    }
    for (Id userId : userIds) {
      result.put(userId, new Map<Id, Id>());
    }
    List<Id> accountIdList = new List<Id>(accountIds);
    for (Integer offset = 0; offset < accountIdList.size(); offset += ASSIGNMENT_STATUS_ACCOUNT_CHUNK) {
      Set<Id> accountChunk = new Set<Id>();
      Integer endIdx = Math.min(
        offset + ASSIGNMENT_STATUS_ACCOUNT_CHUNK,
        accountIdList.size()
      );
      for (Integer i = offset; i < endIdx; i++) {
        accountChunk.add(accountIdList[i]);
      }
      for (Assigned_User__c au : [
        SELECT Id, User__c, Account__c, Status__c
        FROM Assigned_User__c
        WHERE User__c IN :userIds AND Account__c IN :accountChunk
      ]) {
        Map<Id, Id> byAccount = result.get(au.User__c);
        if (!byAccount.containsKey(au.Account__c) || au.Status__c == 'Active') {
          byAccount.put(au.Account__c, au.Id);
        }
      }
    }
    return result;
  }

  public static List<Account> loadAccountsByRegions(Set<String> regions) {
    return resolveAccountsForBulkKeys(regions);
  }

  public static List<Account> searchAccounts(String term, Integer maxResults) {
    if (String.isBlank(term) || term.trim().length() < 2) {
      return new List<Account>();
    }
    String pattern = toLikePattern(term);
    return [
      SELECT Id, Name, External_Id_Clean_Region__c, External_Id__c
      FROM Account
      WHERE Name LIKE :pattern
         OR External_Id_Clean_Region__c LIKE :pattern
         OR External_Id__c LIKE :pattern
      ORDER BY Name ASC
      LIMIT :maxResults
    ];
  }

  private static String objectName(Boolean isAuv) {
    return isAuv == true ? 'Assigned_User_Visits__c' : 'Assigned_User__c';
  }

  private static String assignmentSelect(Boolean isAuv) {
    List<String> fields = new List<String>{
      'Id',
      'Name',
      'Account__c',
      'Account__r.Name',
      'Account__r.External_Id_Clean_Region__c',
      'Account__r.External_Id__c',
      'User__c',
      'User__r.Name',
      'User__r.External_Id__c',
      'Status__c',
      'Company__c'
    };
    if (isAuv == true) {
      fields.add('Source_Assigned_User__c');
    } else {
      fields.add('Type__c');
    }
    return 'SELECT ' + String.join(fields, ', ') + ' FROM ' + objectName(isAuv);
  }

  private static String toLikePattern(String searchTerm) {
    String escaped = searchTerm.trim();
    escaped = escaped.replace('\\', '\\\\');
    escaped = escaped.replace('%', '\\%');
    escaped = escaped.replace('_', '\\_');
    return '%' + escaped + '%';
  }
}