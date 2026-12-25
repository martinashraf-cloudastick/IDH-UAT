public with sharing class AuBulkManagerService {

  private static final Integer SYNC_TRANSFER_LIMIT = 1500;
  /** Deactivate + create/reactivate per transfer ≈ 2 DML rows each. */
  private static final Integer SYNC_TRANSFER_DML_LIMIT = 8000;
  private static final Integer SYNC_TRANSFER_MAX_RECORDS = 2500;
  /**
   * AUV after-insert runs visit + AUV manual sharing (several SOQL queries per account).
   * Above this threshold, assign/deactivate runs in AuBulkManager*Batch with {@link #AUV_BULK_JOB_SCOPE}.
   */
  private static final Integer SYNC_ASSIGN_AUV_MAX_ROWS = 25;
  private static final Integer SYNC_DEACTIVATE_AUV_MAX_ROWS = 25;
  private static final Integer AUV_BULK_JOB_SCOPE = 15;
  /**
   * AU rows fire the sharing trigger and the 13-row revenue flow (about 30 DML
   * rows per new AU, and trigger SOQL per 200 records).
   */
  private static final Integer SYNC_TRANSFER_AU_MAX_ROWS = 150;
  private static final Integer SYNC_ASSIGN_AU_MAX_ROWS = 200;
  private static final Integer SYNC_DEACTIVATE_AU_MAX_ROWS = 200;

  @TestVisible
  private static Integer syncTransferOverride = null;

  @TestVisible
  private static Integer syncAssignOverride = null;

  @TestVisible
  private static Integer syncDeactivateOverride = null;

  @TestVisible
  private static Integer syncTransferLimit(Boolean isAuv) {
    if (syncTransferOverride != null) {
      return syncTransferOverride;
    }
    return isAuv == true ? SYNC_TRANSFER_LIMIT : SYNC_TRANSFER_AU_MAX_ROWS;
  }

  @TestVisible
  private static Integer syncAssignLimit(Boolean isAuv) {
    if (syncAssignOverride != null) {
      return syncAssignOverride;
    }
    return isAuv == true ? SYNC_ASSIGN_AUV_MAX_ROWS : SYNC_ASSIGN_AU_MAX_ROWS;
  }

  @TestVisible
  private static Integer syncDeactivateLimit(Boolean isAuv) {
    if (syncDeactivateOverride != null) {
      return syncDeactivateOverride;
    }
    return isAuv == true ? SYNC_DEACTIVATE_AUV_MAX_ROWS : SYNC_DEACTIVATE_AU_MAX_ROWS;
  }

  @TestVisible
  private static Integer assignBatchScope(Boolean isAuv) {
    return isAuv == true ? AUV_BULK_JOB_SCOPE : 100;
  }

  /** userId + accountId pair for assign/deactivate batch jobs. */
  public class AssignBatchItem {
    public Id userId;
    public Id accountId;

    public AssignBatchItem() {
    }

    public AssignBatchItem(Id userId, Id accountId) {
      this.userId = userId;
      this.accountId = accountId;
    }
  }

  public class AuRow {
    @AuraEnabled public Id id;
    @AuraEnabled public Id accountId;
    @AuraEnabled public String accountName;
    @AuraEnabled public String accountExtId;
    @AuraEnabled public String cleanRegion;
    @AuraEnabled public String type;
    @AuraEnabled public String company;
    @AuraEnabled public String status;
    @AuraEnabled public String userName;
    @AuraEnabled public String userExtId;
    /** Avoid property name userId — LWC→Apex deserialization drops it. */
    @AuraEnabled public Id targetUserId;
  }

  public class TransferPreview {
    @AuraEnabled public List<AuRow> rows;
    @AuraEnabled public Integer count;
  }

  public class AssignPreview {
    @AuraEnabled public List<AuRow> rows;
    @AuraEnabled public List<AuRow> skippedRows;
    @AuraEnabled public List<String> errors;
    @AuraEnabled public Integer newCount;
    @AuraEnabled public Integer reactivateCount;
    @AuraEnabled public Integer skipCount;
    @AuraEnabled public Boolean redirectToTransfer;
    @AuraEnabled public Id transferFromUserId;
    @AuraEnabled public String transferFromUserLabel;
    @AuraEnabled public List<Id> transferAccountIds;
    @AuraEnabled public Integer transferCount;
  }

  public class DeactivatePreview {
    @AuraEnabled public List<AuRow> rows;
    @AuraEnabled public Integer count;
  }

  public class OperationResult {
    @AuraEnabled public Boolean success;
    @AuraEnabled public String message;
    @AuraEnabled public Integer affected;
  }

  public static TransferPreview previewTransfer(
    Id fromUserId,
    Id toUserId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    TransferPreview result = new TransferPreview();
    result.rows = new List<AuRow>();
    result.count = 0;

    List<SObject> sourceAUs = loadSourceAUs(fromUserId, accountIds, isAuv);
    for (SObject au : sourceAUs) {
      result.rows.add(toAuRow(au, isAuv));
    }
    result.count = result.rows.size();
    return result;
  }

  public static OperationResult executeTransfer(
    Id fromUserId,
    Id toUserId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    String noun = recordNoun(isAuv);
    List<SObject> sourceAUs = loadSourceAUs(fromUserId, accountIds, isAuv);
    if (sourceAUs.isEmpty()) {
      return buildResult(true, 'No active ' + noun + 's found for the source user.', 0);
    }

    if (
      sourceAUs.size() > syncTransferLimit(isAuv) ||
      sourceAUs.size() >= SYNC_TRANSFER_MAX_RECORDS ||
      sourceAUs.size() * 2 >= SYNC_TRANSFER_DML_LIMIT
    ) {
      List<Id> auIds = new List<Id>();
      for (SObject au : sourceAUs) {
        auIds.add(au.Id);
      }
      Database.executeBatch(
        new AuBulkManagerTransferBatch(fromUserId, toUserId, isAuv, auIds),
        100
      );
      return buildResult(
        true,
        'Transfer of ' + sourceAUs.size() + ' ' + noun +
          's started in the background. You will get an email when it finishes.',
        sourceAUs.size()
      );
    }

    Integer affected = transferAssignedUserRecords(
      fromUserId,
      toUserId,
      sourceAUs,
      isAuv
    );
    return buildResult(
      true,
      'Transfer complete for ' + sourceAUs.size() + ' ' + noun + 's.',
      affected
    );
  }

  public static Integer transferAssignedUserIds(
    Id fromUserId,
    Id toUserId,
    List<Id> assignmentIds,
    Boolean isAuv
  ) {
    List<SObject> sourceAUs = AuBulkManagerQuery.loadAssignmentsByIds(
      assignmentIds,
      isAuv
    );
    if (sourceAUs.isEmpty()) {
      return 0;
    }
    return transferAssignedUserRecords(fromUserId, toUserId, sourceAUs, isAuv);
  }

  private static Integer transferAssignedUserRecords(
    Id fromUserId,
    Id toUserId,
    List<SObject> sourceAUs,
    Boolean isAuv
  ) {
    User toUser = AuBulkManagerQuery.loadUser(toUserId);
    if (toUser == null) {
      throw newAuraException('Target user not found.');
    }
    String targetType = toUser.Profile.Name;

    Set<Id> sourceAccountIds = new Set<Id>();
    for (SObject au : sourceAUs) {
      sourceAccountIds.add((Id) au.get('Account__c'));
    }
    reconcileDuplicateActiveAssignments(toUserId, sourceAccountIds, isAuv);

    Map<Id, SObject> existingTargetAUs =
      AuBulkManagerQuery.loadExistingAUsForUser(toUserId, sourceAccountIds, isAuv);
    Map<Id, Id> sourceAuIds = isAuv == true
      ? AuBulkManagerQuery.loadSourceAssignedUserIds(toUserId, sourceAccountIds)
      : new Map<Id, Id>();

    List<SObject> toDeactivate = new List<SObject>();
    List<SObject> toCreate = new List<SObject>();
    List<SObject> toReactivate = new List<SObject>();

    for (SObject au : sourceAUs) {
      Id accountId = (Id) au.get('Account__c');
      au.put('Status__c', 'Inactive');
      toDeactivate.add(au);

      SObject existing = existingTargetAUs.get(accountId);
      if (existing != null && (String) existing.get('Status__c') == 'Active') {
        continue;
      }
      if (existing == null) {
        toCreate.add(
          newAssignment(
            toUserId,
            accountId,
            targetType,
            (String) au.get('Company__c'),
            toUser,
            isAuv,
            sourceAuIds.get(accountId)
          )
        );
      } else if ((String) existing.get('Status__c') != 'Active') {
        applyAssignFields(
          existing,
          toUserId,
          accountId,
          toUser,
          (String) au.get('Company__c'),
          isAuv,
          sourceAuIds.get(accountId)
        );
        toReactivate.add(existing);
      }
    }

    Integer affected = 0;
    affected += saveAll(toDeactivate, false);
    affected += saveAll(toReactivate, false);
    affected += saveAll(toCreate, true);
    return affected;
  }

  public static AssignPreview previewAssignManual(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    AssignPreview result = emptyAssignPreview();

    if (accountIds == null || accountIds.isEmpty()) {
      return result;
    }

    User targetUser = AuBulkManagerQuery.loadUser(userId);
    if (targetUser == null) {
      result.errors.add('User not found.');
      return result;
    }

    Set<Id> acctIdSet = accountIdSetExact(accountIds);
    Map<Id, Account> accountById = loadAccountsByIdsChunked(acctIdSet);
    Map<Id, String> statusByAccount =
      AuBulkManagerQuery.loadAssignmentStatusByUserAccount(
        new Set<Id>{ userId },
        acctIdSet,
        isAuv
      )
      .get(userId);
    if (statusByAccount == null) {
      statusByAccount = new Map<Id, String>();
    }
    for (Id accountId : acctIdSet) {
      Account acc = accountById.get(accountId);
      if (acc == null) {
        continue;
      }
      addAssignPreviewRowFromStatus(
        result,
        acc,
        targetUser,
        statusByAccount.get(accountId),
        isAuv
      );
    }
    return result;
  }

  private static Map<Id, Account> loadAccountsByIdsChunked(Set<Id> accountIds) {
    Map<Id, Account> byId = new Map<Id, Account>();
    if (accountIds == null || accountIds.isEmpty()) {
      return byId;
    }
    List<Id> idList = new List<Id>(accountIds);
    for (Integer offset = 0; offset < idList.size(); offset += 8000) {
      Set<Id> chunk = new Set<Id>();
      Integer endIdx = Math.min(offset + 8000, idList.size());
      for (Integer i = offset; i < endIdx; i++) {
        chunk.add(idList[i]);
      }
      for (Account acc : [
        SELECT Id, Name, External_Id_Clean_Region__c, External_Id__c
        FROM Account
        WHERE Id IN :chunk
      ]) {
        byId.put(acc.Id, acc);
      }
    }
    return byId;
  }

  private static Set<Id> accountIdSetExact(List<Id> accountIds) {
    if (accountIds == null || accountIds.isEmpty()) {
      return new Set<Id>();
    }
    return new Set<Id>(accountIds);
  }

  public static AssignPreview previewAssignCSV(
    List<Map<String, String>> csvRows,
    Boolean isAuv,
    Id defaultUserId
  ) {
    AssignPreview result = emptyAssignPreview();
    if (csvRows == null || csvRows.isEmpty()) {
      return result;
    }

    Set<String> userExtIds = new Set<String>();
    for (Map<String, String> csvRow : csvRows) {
      String userExtId = csvRow.get('userExtId');
      if (String.isNotBlank(userExtId)) {
        userExtIds.add(userExtId.trim());
      }
    }
    Boolean requireActiveUser = isAuv == true;
    Map<String, Id> userIdByExtId = mapUserExternalIdsChunked(
      userExtIds,
      requireActiveUser
    );
    User defaultUser = defaultUserId != null
      ? AuBulkManagerQuery.loadUser(defaultUserId)
      : null;

    Set<Id> allAccountIds = new Set<Id>();
    List<RowAssignment> rowAssignments = new List<RowAssignment>();
    List<RowAssignment> duplicateRowAssignments = new List<RowAssignment>();
    Set<String> seenUserAccounts = new Set<String>();
    if (isAuv == true) {
      processAssignExcelRowsByAccountExtId(
        csvRows,
        defaultUserId,
        userIdByExtId,
        requireActiveUser,
        seenUserAccounts,
        rowAssignments,
        duplicateRowAssignments,
        allAccountIds,
        result
      );
    } else {
      Set<String> bulkKeys = new Set<String>();
      for (Map<String, String> csvRow : csvRows) {
        String region = csvRow.get('cleanRegion');
        if (String.isNotBlank(region)) {
          bulkKeys.add(region.trim());
        }
      }
      Map<String, List<Account>> accountsByBulkKey =
        AuBulkManagerQuery.mapAccountsByBulkKeys(bulkKeys);

      for (Map<String, String> csvRow : csvRows) {
        String region = csvRow.get('cleanRegion');
        if (String.isBlank(region)) {
          result.errors.add('Row: account identifier is blank.');
          continue;
        }

        Id rowUserId = resolveRowUserId(
          csvRow.get('userExtId'),
          defaultUserId,
          userIdByExtId,
          result.errors,
          requireActiveUser
        );
        if (rowUserId == null) {
          continue;
        }

        addExcelRowAccountAssignments(
          region,
          rowUserId,
          accountsByBulkKey,
          seenUserAccounts,
          rowAssignments,
          duplicateRowAssignments,
          allAccountIds,
          result
        );
      }
    }

    Set<Id> allUserIds = new Set<Id>();
    for (RowAssignment assignment : rowAssignments) {
      allUserIds.add(assignment.userId);
    }
    for (RowAssignment assignment : duplicateRowAssignments) {
      allUserIds.add(assignment.userId);
    }

    Map<Id, User> usersById = loadUsersByIds(allUserIds, defaultUser);
    for (RowAssignment duplicate : duplicateRowAssignments) {
      User targetUser = usersById.get(duplicate.userId);
      if (targetUser == null) {
        continue;
      }
      addSkippedPreviewRow(
        result,
        duplicate.account,
        targetUser,
        'Duplicate row in file'
      );
    }

    if (rowAssignments.isEmpty()) {
      return result;
    }
    Map<Id, Map<Id, String>> statusByUser =
      AuBulkManagerQuery.loadAssignmentStatusByUserAccount(
        allUserIds,
        allAccountIds,
        isAuv
      );
    for (RowAssignment assignment : rowAssignments) {
      User targetUser = usersById.get(assignment.userId);
      if (targetUser == null) {
        result.errors.add('User not found for assignment.');
        continue;
      }
      Map<Id, String> statusByAccount = statusByUser.get(assignment.userId);
      String assignmentStatus = statusByAccount != null
        ? statusByAccount.get(assignment.account.Id)
        : null;
      addAssignPreviewRowFromStatus(
        result,
        assignment.account,
        targetUser,
        assignmentStatus,
        isAuv
      );
    }
    return result;
  }

  public static OperationResult executeAssign(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    if (accountIds == null || accountIds.isEmpty()) {
      return buildResult(true, 'No accounts to assign.', 0);
    }

    User targetUser = AuBulkManagerQuery.loadUser(userId);
    if (targetUser == null) {
      throw newAuraException('User not found.');
    }

    Set<Id> acctIdSet = accountIdSetExact(accountIds);
    if (acctIdSet.size() > syncAssignLimit(isAuv)) {
      List<AssignBatchItem> work = new List<AssignBatchItem>();
      for (Id accountId : acctIdSet) {
        work.add(new AssignBatchItem(userId, accountId));
      }
      startAssignBatch(isAuv, work);
      String noun = recordNoun(isAuv);
      return buildResult(
        true,
        'Assign of ' + work.size() + ' ' + noun +
          ' row(s) started in the background. You will get an email when it finishes.',
        work.size()
      );
    }

    Integer affected = assignAccountsForUser(userId, new List<Id>(acctIdSet), isAuv);
    String noun = recordNoun(isAuv);
    return buildResult(
      true,
      'Assigned ' + affected + ' ' + noun + ' record(s).',
      affected
    );
  }

  public static Integer assignAccountsForUser(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    if (userId == null || accountIds == null || accountIds.isEmpty()) {
      return 0;
    }
    return assignPairs(toPairs(userId, accountIds), isAuv);
  }

  /**
   * Assigns every user/account pair in one query set and one save per object,
   * so SOQL and trigger runs do not grow with the number of users.
   */
  public static Integer assignPairs(List<AssignBatchItem> items, Boolean isAuv) {
    Map<Id, Set<Id>> accountIdsByUser = groupPairsByUser(items);
    if (accountIdsByUser.isEmpty()) {
      return 0;
    }

    Set<Id> userIds = accountIdsByUser.keySet();
    Set<Id> allAccountIds = allAccountIdsOf(accountIdsByUser);
    Map<Id, User> usersById = loadUsersByIds(userIds, null);
    if (!usersById.keySet().containsAll(userIds)) {
      throw newAuraException('User not found.');
    }

    reconcileDuplicateActiveAssignments(accountIdsByUser, isAuv);
    Map<Id, Map<Id, SObject>> existingByUser =
      AuBulkManagerQuery.loadExistingAUsForUsers(userIds, allAccountIds, isAuv);
    Map<Id, Map<Id, Id>> sourceAuIdsByUser = isAuv == true
      ? AuBulkManagerQuery.loadSourceAssignedUserIdsForUsers(userIds, allAccountIds)
      : new Map<Id, Map<Id, Id>>();

    List<SObject> toInsert = new List<SObject>();
    List<SObject> toReactivate = new List<SObject>();
    for (Id userId : userIds) {
      User targetUser = usersById.get(userId);
      Map<Id, SObject> existingAUs = existingByUser.get(userId);
      Map<Id, Id> sourceAuIds = sourceAuIdsByUser.containsKey(userId)
        ? sourceAuIdsByUser.get(userId)
        : new Map<Id, Id>();
      for (Id accountId : accountIdsByUser.get(userId)) {
        SObject existing = existingAUs.get(accountId);
        if (existing != null && (String) existing.get('Status__c') == 'Active') {
          continue;
        }
        if (existing != null) {
          applyAssignFields(
            existing,
            userId,
            accountId,
            targetUser,
            targetUser.Company__c,
            isAuv,
            sourceAuIds.get(accountId)
          );
          toReactivate.add(existing);
        } else {
          toInsert.add(
            newAssignment(
              userId,
              accountId,
              targetUser.Profile.Name,
              targetUser.Company__c,
              targetUser,
              isAuv,
              sourceAuIds.get(accountId)
            )
          );
        }
      }
    }

    Integer reactivated = saveAll(toReactivate, false);
    Integer created = saveAll(toInsert, true);
    return created + reactivated;
  }

  private static List<AssignBatchItem> toPairs(Id userId, List<Id> accountIds) {
    List<AssignBatchItem> items = new List<AssignBatchItem>();
    for (Id accountId : accountIds) {
      items.add(new AssignBatchItem(userId, accountId));
    }
    return items;
  }

  private static Map<Id, Set<Id>> groupPairsByUser(List<AssignBatchItem> items) {
    Map<Id, Set<Id>> accountIdsByUser = new Map<Id, Set<Id>>();
    if (items == null) {
      return accountIdsByUser;
    }
    for (AssignBatchItem item : items) {
      if (item == null || item.userId == null || item.accountId == null) {
        continue;
      }
      if (!accountIdsByUser.containsKey(item.userId)) {
        accountIdsByUser.put(item.userId, new Set<Id>());
      }
      accountIdsByUser.get(item.userId).add(item.accountId);
    }
    return accountIdsByUser;
  }

  private static Set<Id> allAccountIdsOf(Map<Id, Set<Id>> accountIdsByUser) {
    Set<Id> allAccountIds = new Set<Id>();
    for (Set<Id> accountIds : accountIdsByUser.values()) {
      allAccountIds.addAll(accountIds);
    }
    return allAccountIds;
  }

  private static void startAssignBatch(
    Boolean isAuv,
    List<AssignBatchItem> work
  ) {
    Database.executeBatch(new AuBulkManagerAssignBatch(isAuv, work), assignBatchScope(isAuv));
  }

  private static List<AssignBatchItem> buildAssignWorkItems(
    List<AuRow> rows,
    Boolean isAuv
  ) {
    List<AssignBatchItem> work = new List<AssignBatchItem>();
    if (rows == null) {
      return work;
    }
    for (AuRow row : rows) {
      if (row == null || row.accountId == null) {
        continue;
      }
      Id userId = resolveTargetUserId(row, isAuv);
      if (userId == null) {
        continue;
      }
      work.add(new AssignBatchItem(userId, row.accountId));
    }
    return work;
  }

  public static OperationResult executeAssignFromRows(
    List<Map<String, String>> rowMaps,
    Boolean isAuv
  ) {
    return executeAssignFromRowsInternal(parseExecutionRowMaps(rowMaps), isAuv);
  }

  private static OperationResult executeAssignFromRowsInternal(
    List<AuRow> rows,
    Boolean isAuv
  ) {
    if (rows == null || rows.isEmpty()) {
      return buildResult(true, 'No accounts to assign.', 0);
    }
    List<AssignBatchItem> work = buildAssignWorkItems(rows, isAuv);
    if (work.isEmpty()) {
      throw newAuraException(
        'No valid user/account pairs to assign. Run Preview again.'
      );
    }

    if (work.size() > syncAssignLimit(isAuv)) {
      startAssignBatch(isAuv, work);
      String noun = recordNoun(isAuv);
      return buildResult(
        true,
        'Assign of ' + work.size() + ' ' + noun +
          ' row(s) started in the background. You will get an email when it finishes.',
        work.size()
      );
    }

    Integer totalAffected = assignPairs(work, isAuv);
    String noun = recordNoun(isAuv);
    return buildResult(
      true,
      'Assigned ' + totalAffected + ' ' + noun + ' record(s) across ' +
        groupPairsByUser(work).size() + ' user(s).',
      totalAffected
    );
  }

  public static DeactivatePreview previewDeactivateManual(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    DeactivatePreview result = new DeactivatePreview();
    result.rows = new List<AuRow>();
    result.count = 0;

    List<SObject> aus;
    if (accountIds == null || accountIds.isEmpty()) {
      aus = AuBulkManagerQuery.loadActiveAUsByUser(userId, isAuv);
    } else {
      aus = AuBulkManagerQuery.loadActiveAUsByUserAndAccounts(
        userId,
        new Set<Id>(accountIds),
        isAuv
      );
    }

    for (SObject au : aus) {
      result.rows.add(toAuRow(au, isAuv));
    }
    result.count = result.rows.size();
    return result;
  }

  public static DeactivatePreview previewDeactivateCSV(
    List<Map<String, String>> csvRows,
    Boolean isAuv,
    Id defaultUserId
  ) {
    DeactivatePreview result = new DeactivatePreview();
    result.rows = new List<AuRow>();
    result.count = 0;

    Set<String> userExtIds = new Set<String>();
    for (Map<String, String> row : csvRows) {
      String userExtId = row.get('userExtId');
      if (String.isNotBlank(userExtId)) {
        userExtIds.add(userExtId.trim());
      }
    }
    Boolean requireActiveUser = isAuv == true;
    Map<String, Id> userIdByExtId = mapUserExternalIdsChunked(
      userExtIds,
      requireActiveUser
    );

    Map<Id, Set<Id>> accountIdsByUser = new Map<Id, Set<Id>>();
    if (isAuv == true) {
      Set<String> accountKeys = new Set<String>();
      for (Map<String, String> csvRow : csvRows) {
        String accountExtId = csvRow.get('accountExtId');
        if (String.isNotBlank(accountExtId)) {
          accountKeys.add(accountExtId.trim());
        }
      }
      Map<String, Account> accountByKey =
        AuBulkManagerQuery.mapSingleAccountByBulkKeys(accountKeys);
      for (Map<String, String> csvRow : csvRows) {
        String accountExtId = csvRow.get('accountExtId');
        if (String.isBlank(accountExtId)) {
          continue;
        }
        Id rowUserId = resolveRowUserId(
          csvRow.get('userExtId'),
          defaultUserId,
          userIdByExtId,
          new List<String>(),
          requireActiveUser
        );
        if (rowUserId == null) {
          continue;
        }
        Account acc = accountByKey.get(accountExtId.trim());
        if (acc == null) {
          continue;
        }
        if (!accountIdsByUser.containsKey(rowUserId)) {
          accountIdsByUser.put(rowUserId, new Set<Id>());
        }
        accountIdsByUser.get(rowUserId).add(acc.Id);
      }
    } else {
      Set<String> bulkKeys = new Set<String>();
      for (Map<String, String> csvRow : csvRows) {
        String region = csvRow.get('cleanRegion');
        if (String.isNotBlank(region)) {
          bulkKeys.add(region.trim());
        }
      }
      Map<String, List<Account>> accountsByBulkKey =
        AuBulkManagerQuery.mapAccountsByBulkKeys(bulkKeys);

      for (Map<String, String> csvRow : csvRows) {
        String region = csvRow.get('cleanRegion');
        if (String.isBlank(region)) {
          continue;
        }
        Id rowUserId = resolveRowUserId(
          csvRow.get('userExtId'),
          defaultUserId,
          userIdByExtId,
          new List<String>(),
          requireActiveUser
        );
        if (rowUserId == null) {
          continue;
        }
        if (!accountIdsByUser.containsKey(rowUserId)) {
          accountIdsByUser.put(rowUserId, new Set<Id>());
        }
        List<Account> matched = accountsByBulkKey.get(region.trim());
        if (matched == null || matched.isEmpty()) {
          continue;
        }
        for (Account acc : matched) {
          accountIdsByUser.get(rowUserId).add(acc.Id);
        }
      }
    }

    Set<Id> allUserIds = accountIdsByUser.keySet();
    Set<Id> allAccountIds = new Set<Id>();
    for (Set<Id> acctIds : accountIdsByUser.values()) {
      allAccountIds.addAll(acctIds);
    }
    if (allUserIds.isEmpty() || allAccountIds.isEmpty()) {
      return result;
    }

    for (SObject au : AuBulkManagerQuery.loadActiveAUsByUsersAndAccounts(
      allUserIds,
      allAccountIds,
      isAuv
    )) {
      Id userId = (Id) au.get('User__c');
      Id accountId = (Id) au.get('Account__c');
      Set<Id> allowedAccounts = accountIdsByUser.get(userId);
      if (allowedAccounts == null || !allowedAccounts.contains(accountId)) {
        continue;
      }
      result.rows.add(toAuRow(au, isAuv));
    }
    result.count = result.rows.size();
    return result;
  }

  public static OperationResult executeDeactivate(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    if (accountIds == null || accountIds.isEmpty()) {
      return buildResult(true, 'No accounts to deactivate.', 0);
    }

    Set<Id> acctIdSet = accountIdSetExact(accountIds);
    String noun = recordNoun(isAuv);
    if (acctIdSet.size() > syncDeactivateLimit(isAuv)) {
      List<AssignBatchItem> work = new List<AssignBatchItem>();
      for (Id accountId : acctIdSet) {
        work.add(new AssignBatchItem(userId, accountId));
      }
      startDeactivateBatch(isAuv, work);
      return buildResult(
        true,
        'Deactivate of ' + work.size() + ' ' + noun +
          ' row(s) started in the background. You will get an email when it finishes.',
        work.size()
      );
    }

    Integer affected = deactivateAccountsForUser(userId, new List<Id>(acctIdSet), isAuv);
    if (affected == 0) {
      return buildResult(
        true,
        'No active ' + noun + 's found for the specified accounts.',
        0
      );
    }
    return buildResult(
      true,
      'Deactivated ' + affected + ' ' + noun + ' records.',
      affected
    );
  }

  public static Integer deactivateAccountsForUser(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    if (userId == null || accountIds == null || accountIds.isEmpty()) {
      return 0;
    }
    return deactivatePairs(toPairs(userId, accountIds), isAuv);
  }

  /** Deactivates every user/account pair in one query set and one save. */
  public static Integer deactivatePairs(List<AssignBatchItem> items, Boolean isAuv) {
    Map<Id, Set<Id>> accountIdsByUser = groupPairsByUser(items);
    if (accountIdsByUser.isEmpty()) {
      return 0;
    }

    List<SObject> toDeactivate = new List<SObject>();
    for (SObject au : AuBulkManagerQuery.loadActiveAUsByUsersAndAccounts(
      accountIdsByUser.keySet(),
      allAccountIdsOf(accountIdsByUser),
      isAuv
    )) {
      Id userId = (Id) au.get('User__c');
      if (accountIdsByUser.get(userId).contains((Id) au.get('Account__c'))) {
        au.put('Status__c', 'Inactive');
        toDeactivate.add(au);
      }
    }
    return saveAll(toDeactivate, false);
  }

  private static void startDeactivateBatch(
    Boolean isAuv,
    List<AssignBatchItem> work
  ) {
    Database.executeBatch(
      new AuBulkManagerDeactivateBatch(isAuv, work),
      assignBatchScope(isAuv)
    );
  }

  public static OperationResult executeDeactivateFromRows(
    List<Map<String, String>> rowMaps,
    Boolean isAuv
  ) {
    return executeDeactivateFromRowsInternal(parseExecutionRowMaps(rowMaps), isAuv);
  }

  private static OperationResult executeDeactivateFromRowsInternal(
    List<AuRow> rows,
    Boolean isAuv
  ) {
    if (rows == null || rows.isEmpty()) {
      return buildResult(true, 'No accounts to deactivate.', 0);
    }
    List<AssignBatchItem> work = buildAssignWorkItems(rows, isAuv);
    if (work.isEmpty()) {
      throw newAuraException(
        'No valid user/account pairs to deactivate. Run Preview again.'
      );
    }

    if (work.size() > syncDeactivateLimit(isAuv)) {
      startDeactivateBatch(isAuv, work);
      String noun = recordNoun(isAuv);
      return buildResult(
        true,
        'Deactivate of ' + work.size() + ' ' + noun +
          ' row(s) started in the background. You will get an email when it finishes.',
        work.size()
      );
    }

    Integer totalAffected = deactivatePairs(work, isAuv);
    return buildResult(
      true,
      'Deactivated ' + totalAffected + ' record(s) across ' +
        groupPairsByUser(work).size() + ' user(s).',
      totalAffected
    );
  }

  private static List<AuRow> parseExecutionRowMaps(List<Map<String, String>> rowMaps) {
    List<AuRow> rows = new List<AuRow>();
    if (rowMaps == null) {
      return rows;
    }
    for (Map<String, String> rowMap : rowMaps) {
      if (rowMap == null) {
        continue;
      }
      AuRow row = new AuRow();
      row.targetUserId = parseOptionalId(
        firstMapValue(rowMap, 'targetUserId', 'userId')
      );
      row.accountId = parseOptionalId(
        firstMapValue(rowMap, 'accountId', 'id')
      );
      row.userExtId = firstMapValue(rowMap, 'userExtId', 'userExternalId');
      rows.add(row);
    }
    return rows;
  }

  private static String firstMapValue(
    Map<String, String> rowMap,
    String primaryKey,
    String fallbackKey
  ) {
    String value = rowMap.get(primaryKey);
    if (String.isNotBlank(value)) {
      return value.trim();
    }
    value = rowMap.get(fallbackKey);
    return String.isNotBlank(value) ? value.trim() : null;
  }

  private static Id parseOptionalId(String raw) {
    if (String.isBlank(raw)) {
      return null;
    }
    String trimmed = raw.trim();
    if (trimmed.length() != 15 && trimmed.length() != 18) {
      return null;
    }
    try {
      return (Id) trimmed;
    } catch (Exception e) {
      return null;
    }
  }

  private static Id resolveTargetUserId(AuRow row, Boolean isAuv) {
    if (row == null) {
      return null;
    }
    if (row.targetUserId != null) {
      return row.targetUserId;
    }
    if (String.isBlank(row.userExtId)) {
      return null;
    }
    Map<String, Id> byExtId = AuBulkManagerQuery.mapUserExternalIdsToIds(
      new Set<String>{ row.userExtId },
      isAuv == true
    );
    return byExtId.get(
      AuBulkManagerQuery.normalizeUserExternalId(row.userExtId).toLowerCase()
    );
  }

  private static Map<String, Id> mapUserExternalIdsChunked(
    Set<String> externalIds,
    Boolean activeOnly
  ) {
    Map<String, Id> merged = new Map<String, Id>();
    if (externalIds == null || externalIds.isEmpty()) {
      return merged;
    }
    List<String> idList = new List<String>(externalIds);
    for (Integer offset = 0; offset < idList.size(); offset += 8000) {
      Set<String> chunk = new Set<String>();
      Integer endIdx = Math.min(offset + 8000, idList.size());
      for (Integer i = offset; i < endIdx; i++) {
        chunk.add(idList[i]);
      }
      merged.putAll(
        AuBulkManagerQuery.mapUserExternalIdsToIds(chunk, activeOnly)
      );
    }
    return merged;
  }

  private static AssignPreview emptyAssignPreview() {
    AssignPreview result = new AssignPreview();
    result.rows = new List<AuRow>();
    result.skippedRows = new List<AuRow>();
    result.errors = new List<String>();
    result.newCount = 0;
    result.reactivateCount = 0;
    result.skipCount = 0;
    result.redirectToTransfer = false;
    result.transferAccountIds = new List<Id>();
    result.transferCount = 0;
    return result;
  }

  private static List<SObject> loadSourceAUs(
    Id fromUserId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    if (accountIds == null || accountIds.isEmpty()) {
      return AuBulkManagerQuery.loadActiveAUsByUser(fromUserId, isAuv);
    }
    return AuBulkManagerQuery.loadActiveAUsByUserAndAccounts(
      fromUserId,
      new Set<Id>(accountIds),
      isAuv
    );
  }

  private static Set<Id> expandAccountIdList(List<Id> accountIds) {
    if (accountIds == null || accountIds.isEmpty()) {
      return new Set<Id>();
    }
    return AuBulkManagerQuery.expandAccountIdsByCleanId(new Set<Id>(accountIds));
  }

  private class RowAssignment {
    public Id userId;
    public Account account;

    public RowAssignment(Id userId, Account account) {
      this.userId = userId;
      this.account = account;
    }
  }

  /**
   * Excel region keys may match many Accounts (same External_Id_Clean_Region__c).
   * One spreadsheet row assigns/deactivates the user on every matching account.
   */
  private static void addExcelRowAccountAssignments(
    String region,
    Id rowUserId,
    Map<String, List<Account>> accountsByBulkKey,
    Set<String> seenUserAccounts,
    List<RowAssignment> rowAssignments,
    List<RowAssignment> duplicateRowAssignments,
    Set<Id> allAccountIds,
    AssignPreview result
  ) {
    String key = region.trim();
    List<Account> matches = accountsByBulkKey.get(key);
    if (matches == null || matches.isEmpty()) {
      result.errors.add(
        'Identifier "' + region + '": no matching account found.'
      );
      return;
    }
    for (Account acc : matches) {
      String dedupeKey = String.valueOf(rowUserId) + ':' + String.valueOf(acc.Id);
      if (seenUserAccounts.contains(dedupeKey)) {
        duplicateRowAssignments.add(new RowAssignment(rowUserId, acc));
        result.skipCount++;
        continue;
      }
      seenUserAccounts.add(dedupeKey);
      allAccountIds.add(acc.Id);
      rowAssignments.add(new RowAssignment(rowUserId, acc));
    }
  }

  private static Id resolveRowUserId(
    String userExtId,
    Id defaultUserId,
    Map<String, Id> userIdByExtId,
    List<String> errors,
    Boolean requireActiveUser
  ) {
    if (String.isNotBlank(userExtId)) {
      String lookupKey = AuBulkManagerQuery.normalizeUserExternalId(userExtId)
        .toLowerCase();
      Id resolved = userIdByExtId.get(lookupKey);
      if (resolved == null) {
        String suffix = requireActiveUser == true
          ? 'no active user found.'
          : 'no user found.';
        errors.add('User External ID "' + userExtId + '": ' + suffix);
      }
      return resolved;
    }
    if (defaultUserId != null) {
      return defaultUserId;
    }
    errors.add('Row is missing User External ID.');
    return null;
  }

  private static Map<Id, User> loadUsersForAssignments(
    List<RowAssignment> assignments,
    User defaultUser
  ) {
    Set<Id> userIds = new Set<Id>();
    for (RowAssignment assignment : assignments) {
      userIds.add(assignment.userId);
    }
    Map<Id, User> usersById = new Map<Id, User>();
    for (User u : [
      SELECT Id, Name, External_Id__c, Profile.Name, Company__c, IsActive
      FROM User
      WHERE Id IN :userIds
    ]) {
      usersById.put(u.Id, u);
    }
    if (defaultUser != null && usersById.containsKey(defaultUser.Id)) {
      usersById.put(defaultUser.Id, defaultUser);
    }
    return usersById;
  }

  private static void reconcileDuplicateActiveAssignments(
    Id userId,
    Set<Id> accountIds,
    Boolean isAuv
  ) {
    if (userId == null || accountIds == null || accountIds.isEmpty()) {
      return;
    }
    reconcileDuplicateActiveAssignments(
      new Map<Id, Set<Id>>{ userId => accountIds },
      isAuv
    );
  }

  private static void reconcileDuplicateActiveAssignments(
    Map<Id, Set<Id>> accountIdsByUser,
    Boolean isAuv
  ) {
    if (isAuv != true) {
      return;
    }
    Set<Id> userIds = accountIdsByUser.keySet();
    Set<Id> accountIds = allAccountIdsOf(accountIdsByUser);
    String q =
      'SELECT Id, User__c, Account__c, Status__c FROM ' +
      (isAuv == true ? 'Assigned_User_Visits__c' : 'Assigned_User__c') +
      ' WHERE User__c IN :userIds AND Account__c IN :accountIds AND Status__c = \'Active\'';
    Map<String, List<SObject>> activeByPair = new Map<String, List<SObject>>();
    for (SObject rec : Database.query(q)) {
      Id userId = (Id) rec.get('User__c');
      Id accountId = (Id) rec.get('Account__c');
      if (!accountIdsByUser.get(userId).contains(accountId)) {
        continue;
      }
      String pairKey = String.valueOf(userId) + ':' + String.valueOf(accountId);
      if (!activeByPair.containsKey(pairKey)) {
        activeByPair.put(pairKey, new List<SObject>());
      }
      activeByPair.get(pairKey).add(rec);
    }

    List<SObject> toDeactivate = new List<SObject>();
    for (List<SObject> actives : activeByPair.values()) {
      if (actives.size() <= 1) {
        continue;
      }
      for (Integer i = 1; i < actives.size(); i++) {
        SObject duplicate = actives[i];
        duplicate.put('Status__c', 'Inactive');
        toDeactivate.add(duplicate);
      }
    }
    saveAll(toDeactivate, false);
  }

  private static Map<Id, List<SObject>> groupActiveByAccount(List<SObject> aus) {
    Map<Id, List<SObject>> result = new Map<Id, List<SObject>>();
    for (SObject au : aus) {
      Id accountId = (Id) au.get('Account__c');
      if (!result.containsKey(accountId)) {
        result.put(accountId, new List<SObject>());
      }
      result.get(accountId).add(au);
    }
    return result;
  }

  private static List<SObject> otherActiveAUs(
    List<SObject> actives,
    Id targetUserId
  ) {
    List<SObject> others = new List<SObject>();
    if (actives == null) {
      return others;
    }
    for (SObject au : actives) {
      if ((Id) au.get('User__c') != targetUserId) {
        others.add(au);
      }
    }
    return others;
  }

  private static void applyTransferRedirect(
    AssignPreview result,
    List<SObject> transferAUs
  ) {
    if (transferAUs == null || transferAUs.isEmpty()) {
      return;
    }

    Map<Id, String> ownerLabels = new Map<Id, String>();
    Set<Id> accountIds = new Set<Id>();
    for (SObject au : transferAUs) {
      accountIds.add((Id) au.get('Account__c'));
      Id ownerId = (Id) au.get('User__c');
      if (!ownerLabels.containsKey(ownerId)) {
        User owner = (User) au.getSObject('User__r');
        String extId = owner != null ? owner.External_Id__c : '';
        String name = owner != null ? owner.Name : String.valueOf(ownerId);
        ownerLabels.put(ownerId, name + ' (' + extId + ')');
      }
    }

    if (ownerLabels.size() > 1) {
      result.redirectToTransfer = false;
      result.errors.add(
        'These accounts are assigned to multiple users: ' +
          String.join(ownerLabels.values(), ', ') +
          '. Transfer one source user at a time.'
      );
      return;
    }

    Id fromUserId = new List<Id>(ownerLabels.keySet())[0];
    result.redirectToTransfer = true;
    result.transferFromUserId = fromUserId;
    result.transferFromUserLabel = ownerLabels.get(fromUserId);
    result.transferAccountIds = new List<Id>(accountIds);
    result.transferCount = accountIds.size();
  }

  private static void addSkippedPreviewRow(
    AssignPreview result,
    Account acc,
    User targetUser,
    String reason
  ) {
    if (acc == null || targetUser == null) {
      return;
    }
    AuRow row = new AuRow();
    row.accountId = acc.Id;
    row.accountName = acc.Name;
    row.accountExtId = acc.External_Id__c;
    row.cleanRegion = acc.External_Id_Clean_Region__c;
    row.type = null;
    row.company = targetUser.Company__c;
    row.targetUserId = targetUser.Id;
    row.userName = targetUser.Name;
    row.userExtId = targetUser.External_Id__c;
    row.status = reason;
    result.skippedRows.add(row);
  }

  private static Map<Id, User> loadUsersByIds(Set<Id> userIds, User defaultUser) {
    Map<Id, User> usersById = new Map<Id, User>();
    if (userIds == null || userIds.isEmpty()) {
      return usersById;
    }
    for (User u : [
      SELECT Id, Name, External_Id__c, Profile.Name, Company__c, IsActive
      FROM User
      WHERE Id IN :userIds
    ]) {
      usersById.put(u.Id, u);
    }
    if (defaultUser != null && usersById.containsKey(defaultUser.Id)) {
      usersById.put(defaultUser.Id, defaultUser);
    }
    return usersById;
  }

  private static void addAssignPreviewRowFromStatus(
    AssignPreview result,
    Account acc,
    User targetUser,
    String assignmentStatus,
    Boolean isAuv
  ) {
    if (assignmentStatus == 'Active') {
      result.skipCount++;
      addSkippedPreviewRow(result, acc, targetUser, 'Already active for user');
      return;
    }
    Boolean reactivate = assignmentStatus == 'Inactive';
    AuRow row = new AuRow();
    row.accountId = acc.Id;
    row.accountName = acc.Name;
    row.accountExtId = acc.External_Id__c;
    row.cleanRegion = acc.External_Id_Clean_Region__c;
    row.type = isAuv == true ? null : targetUser.Profile.Name;
    row.company = targetUser.Company__c;
    row.targetUserId = targetUser.Id;
    row.userName = targetUser.Name;
    row.userExtId = targetUser.External_Id__c;
    row.status = reactivate ? 'Reactivate' : 'New';
    result.rows.add(row);
    if (reactivate) {
      result.reactivateCount++;
    } else {
      result.newCount++;
    }
  }

  private static void processAssignExcelRowsByAccountExtId(
    List<Map<String, String>> csvRows,
    Id defaultUserId,
    Map<String, Id> userIdByExtId,
    Boolean requireActiveUser,
    Set<String> seenUserAccounts,
    List<RowAssignment> rowAssignments,
    List<RowAssignment> duplicateRowAssignments,
    Set<Id> allAccountIds,
    AssignPreview result
  ) {
    Set<String> accountKeys = new Set<String>();
    for (Map<String, String> csvRow : csvRows) {
      String accountExtId = csvRow.get('accountExtId');
      if (String.isNotBlank(accountExtId)) {
        accountKeys.add(accountExtId.trim());
      }
    }
    Map<String, Account> accountByKey =
      AuBulkManagerQuery.mapSingleAccountByBulkKeys(accountKeys);

    for (Map<String, String> csvRow : csvRows) {
      String accountExtId = csvRow.get('accountExtId');
      if (String.isBlank(accountExtId)) {
        result.errors.add('Row: Account External ID is blank.');
        continue;
      }
      Id rowUserId = resolveRowUserId(
        csvRow.get('userExtId'),
        defaultUserId,
        userIdByExtId,
        result.errors,
        requireActiveUser
      );
      if (rowUserId == null) {
        continue;
      }
      addExcelRowSingleAccountAssignment(
        accountExtId,
        rowUserId,
        accountByKey,
        seenUserAccounts,
        rowAssignments,
        duplicateRowAssignments,
        allAccountIds,
        result
      );
    }
  }

  private static void addExcelRowSingleAccountAssignment(
    String accountExtId,
    Id rowUserId,
    Map<String, Account> accountByKey,
    Set<String> seenUserAccounts,
    List<RowAssignment> rowAssignments,
    List<RowAssignment> duplicateRowAssignments,
    Set<Id> allAccountIds,
    AssignPreview result
  ) {
    String lookup = accountExtId.trim();
    Account acc = accountByKey.get(lookup);
    if (acc == null) {
      for (String key : accountByKey.keySet()) {
        if (key != null && key.equalsIgnoreCase(lookup)) {
          acc = accountByKey.get(key);
          break;
        }
      }
    }
    if (acc == null) {
      result.errors.add(
        'Account External ID "' + accountExtId + '": no matching account found.'
      );
      return;
    }
    String dedupeKey = String.valueOf(rowUserId) + ':' + String.valueOf(acc.Id);
    if (seenUserAccounts.contains(dedupeKey)) {
      duplicateRowAssignments.add(new RowAssignment(rowUserId, acc));
      result.skipCount++;
      return;
    }
    seenUserAccounts.add(dedupeKey);
    allAccountIds.add(acc.Id);
    rowAssignments.add(new RowAssignment(rowUserId, acc));
  }

  private static void addAssignPreviewRow(
    AssignPreview result,
    Account acc,
    User targetUser,
    SObject existing,
    Boolean isAuv
  ) {
    if (existing != null && (String) existing.get('Status__c') == 'Active') {
      result.skipCount++;
      addSkippedPreviewRow(result, acc, targetUser, 'Already active for user');
      return;
    }
    Boolean reactivate = existing != null;
    AuRow row = new AuRow();
    row.accountId = acc.Id;
    row.accountName = acc.Name;
    row.accountExtId = acc.External_Id__c;
    row.cleanRegion = acc.External_Id_Clean_Region__c;
    row.type = isAuv == true ? null : targetUser.Profile.Name;
    row.company = targetUser.Company__c;
    row.targetUserId = targetUser.Id;
    row.userName = targetUser.Name;
    row.userExtId = targetUser.External_Id__c;
    row.status = reactivate ? 'Reactivate' : 'New';
    result.rows.add(row);
    if (reactivate) {
      result.reactivateCount++;
    } else {
      result.newCount++;
    }
  }

  private static SObject newAssignment(
    Id userId,
    Id accountId,
    String typeValue,
    String companyValue,
    User targetUser,
    Boolean isAuv,
    Id sourceAuId
  ) {
    SObject rec = isAuv == true
      ? (SObject) new Assigned_User_Visits__c()
      : (SObject) new Assigned_User__c();
    applyAssignFields(rec, userId, accountId, targetUser, companyValue, isAuv, sourceAuId);
    if (isAuv != true) {
      rec.put('Type__c', typeValue);
    }
    return rec;
  }

  private static void applyAssignFields(
    SObject rec,
    Id userId,
    Id accountId,
    User targetUser,
    String companyValue,
    Boolean isAuv,
    Id sourceAuId
  ) {
    rec.put('User__c', userId);
    rec.put('Account__c', accountId);
    rec.put('Status__c', 'Active');
    rec.put('Company__c', companyValue);
    if (isAuv == true) {
      rec.put('Source_Assigned_User__c', sourceAuId);
    } else {
      rec.put('Type__c', targetUser.Profile.Name);
    }
    if (targetUser != null && targetUser.IsActive) {
      rec.put('OwnerId', userId);
    }
  }

  private static AuRow toAuRow(SObject au, Boolean isAuv) {
    AuRow row = new AuRow();
    row.id = au.Id;
    row.targetUserId = (Id) au.get('User__c');
    row.accountId = (Id) au.get('Account__c');
    Account acc = (Account) au.getSObject('Account__r');
    row.accountName = acc != null ? acc.Name : null;
    row.accountExtId = acc != null ? acc.External_Id__c : null;
    row.cleanRegion = acc != null ? acc.External_Id_Clean_Region__c : null;
    row.type = isAuv == true ? null : (String) au.get('Type__c');
    row.company = (String) au.get('Company__c');
    row.status = (String) au.get('Status__c');
    User owner = (User) au.getSObject('User__r');
    row.userName = owner != null ? owner.Name : null;
    row.userExtId = owner != null ? owner.External_Id__c : null;
    return row;
  }

  private static Integer saveAll(List<SObject> records, Boolean isInsert) {
    if (records == null || records.isEmpty()) {
      return 0;
    }
    Boolean strictCommission =
      !records.isEmpty() && records[0] instanceof Assigned_User__c;
    Integer affected = 0;
    Database.SaveResult[] results = isInsert
      ? Database.insert(records, strictCommission ? true : false)
      : Database.update(records, strictCommission ? true : false);
    for (Database.SaveResult sr : results) {
      if (sr.isSuccess()) {
        affected++;
      } else if (strictCommission) {
        throw newAuraException(sr.getErrors()[0].getMessage());
      }
    }
    return affected;
  }

  /** Background jobs report here, since a failed chunk is otherwise invisible. */
  public static void notifyBatchFinished(
    Id jobId,
    String operation,
    Integer processed
  ) {
    AsyncApexJob job = [
      SELECT Status, NumberOfErrors, TotalJobItems, ExtendedStatus, CreatedById
      FROM AsyncApexJob
      WHERE Id = :jobId
    ];
    Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
    mail.setTargetObjectId(job.CreatedById);
    mail.setSaveAsActivity(false);
    mail.setSubject(
      operation + (job.NumberOfErrors > 0 ? ' finished with errors' : ' finished')
    );
    mail.setPlainTextBody(
      buildBatchSummary(
        operation,
        processed,
        job.NumberOfErrors,
        job.TotalJobItems,
        job.ExtendedStatus
      )
    );
    try {
      Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    } catch (Exception e) {
      System.debug(LoggingLevel.ERROR, 'AU Bulk Manager email failed: ' + e.getMessage());
    }
  }

  @TestVisible
  private static String buildBatchSummary(
    String operation,
    Integer processed,
    Integer failedChunks,
    Integer totalChunks,
    String firstError
  ) {
    String summary = operation + ' finished. Records saved: ' + processed + '.';
    if (failedChunks > 0) {
      summary +=
        '\n\n' + failedChunks + ' of ' + totalChunks +
        ' chunks failed and those rows were NOT saved. First error: ' + firstError +
        '\n\nRun Preview on the same file or selection again; rows that were saved are skipped.';
    }
    return summary;
  }

  private static String recordNoun(Boolean isAuv) {
    return isAuv == true ? 'AUV' : 'AU';
  }

  private static OperationResult buildResult(
    Boolean success,
    String message,
    Integer affected
  ) {
    OperationResult r = new OperationResult();
    r.success = success;
    r.message = message;
    r.affected = affected;
    return r;
  }

  private static AuraHandledException newAuraException(String msg) {
    return new AuraHandledException(msg);
  }
}