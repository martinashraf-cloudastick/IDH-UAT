public with sharing class AuBulkManagerController {
  private static final String MANAGE_AU_PERM = 'Manage_Assigned_Users';

  @TestVisible
  private static Boolean permissionCheckOverride = null;

  public class UserOption {
    @AuraEnabled public String value;
    @AuraEnabled public String label;
    @AuraEnabled public String externalId;
    @AuraEnabled public String companyName;
  }

  public class AccountOption {
    @AuraEnabled public String value;
    @AuraEnabled public String label;
    @AuraEnabled public String externalId;
    @AuraEnabled public String cleanRegion;
  }

  @AuraEnabled(cacheable=true)
  public static List<UserOption> searchUsers(String term) {
    checkPermission();
    List<UserOption> options = new List<UserOption>();
    List<User> users = AuBulkManagerQuery.searchUsers(term, 25);
    for (User u : users) {
      UserOption opt = new UserOption();
      opt.value = u.Id;
      opt.label = u.Name + ' (' + u.External_Id__c + ')';
      opt.externalId = u.External_Id__c;
      opt.companyName = u.Company__c;
      options.add(opt);
    }
    return options;
  }

  @AuraEnabled(cacheable=true)
  public static List<AccountOption> searchAccounts(String term) {
    checkPermission();
    List<AccountOption> options = new List<AccountOption>();
    List<Account> accounts = AuBulkManagerQuery.searchAccounts(term, 50);
    for (Account acc : accounts) {
      AccountOption opt = new AccountOption();
      opt.value = acc.Id;
      opt.label = acc.Name;
      opt.externalId = acc.External_Id__c;
      opt.cleanRegion = acc.External_Id_Clean_Region__c;
      options.add(opt);
    }
    return options;
  }

  @AuraEnabled
  public static AuBulkManagerService.TransferPreview previewTransfer(
    Id fromUserId,
    Id toUserId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (fromUserId == null) {
      throw new AuraHandledException('Source user is required.');
    }
    if (toUserId == null) {
      throw new AuraHandledException('Target user is required.');
    }
    if (fromUserId == toUserId) {
      throw new AuraHandledException('Source and target users must be different.');
    }
    return AuBulkManagerService.previewTransfer(fromUserId, toUserId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.OperationResult executeTransfer(
    Id fromUserId,
    Id toUserId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (fromUserId == null) {
      throw new AuraHandledException('Source user is required.');
    }
    if (toUserId == null) {
      throw new AuraHandledException('Target user is required.');
    }
    if (fromUserId == toUserId) {
      throw new AuraHandledException('Source and target users must be different.');
    }
    return AuBulkManagerService.executeTransfer(fromUserId, toUserId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.AssignPreview previewAssignManual(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (userId == null) {
      throw new AuraHandledException('User is required.');
    }
    return AuBulkManagerService.previewAssignManual(userId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.AssignPreview previewAssignCSV(
    Id userId,
    List<Map<String, String>> csvRows,
    Boolean isAuv
  ) {
    checkPermission();
    if (csvRows == null || csvRows.isEmpty()) {
      throw new AuraHandledException('CSV data is required.');
    }
    return AuBulkManagerService.previewAssignCSV(csvRows, isAuv, userId);
  }

  @AuraEnabled
  public static AuBulkManagerService.OperationResult executeAssign(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (userId == null) {
      throw new AuraHandledException('User is required.');
    }
    return AuBulkManagerService.executeAssign(userId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.OperationResult executeAssignFromRows(
    List<Map<String, String>> rows,
    Boolean isAuv
  ) {
    checkPermission();
    if (rows == null || rows.isEmpty()) {
      throw new AuraHandledException('Assignment rows are required.');
    }
    return AuBulkManagerService.executeAssignFromRows(rows, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.DeactivatePreview previewDeactivateManual(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (userId == null) {
      throw new AuraHandledException('User is required.');
    }
    return AuBulkManagerService.previewDeactivateManual(userId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.DeactivatePreview previewDeactivateCSV(
    Id userId,
    List<Map<String, String>> csvRows,
    Boolean isAuv
  ) {
    checkPermission();
    if (csvRows == null || csvRows.isEmpty()) {
      throw new AuraHandledException('CSV data is required.');
    }
    return AuBulkManagerService.previewDeactivateCSV(csvRows, isAuv, userId);
  }

  @AuraEnabled
  public static AuBulkManagerService.OperationResult executeDeactivate(
    Id userId,
    List<Id> accountIds,
    Boolean isAuv
  ) {
    checkPermission();
    if (userId == null) {
      throw new AuraHandledException('User is required.');
    }
    return AuBulkManagerService.executeDeactivate(userId, accountIds, isAuv);
  }

  @AuraEnabled
  public static AuBulkManagerService.OperationResult executeDeactivateFromRows(
    List<Map<String, String>> rows,
    Boolean isAuv
  ) {
    checkPermission();
    if (rows == null || rows.isEmpty()) {
      throw new AuraHandledException('Deactivate rows are required.');
    }
    return AuBulkManagerService.executeDeactivateFromRows(rows, isAuv);
  }

  private static void checkPermission() {
    if (permissionCheckOverride != null) {
      if (!permissionCheckOverride) {
        throw new AuraHandledException(
          'You do not have permission to perform this operation. Contact your admin.'
        );
      }
      return;
    }
    if (!FeatureManagement.checkPermission(MANAGE_AU_PERM)) {
      throw new AuraHandledException(
        'You do not have permission to perform this operation. Contact your admin.'
      );
    }
  }
}