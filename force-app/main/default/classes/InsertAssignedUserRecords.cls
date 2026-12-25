/**
 * CSV upload runs without sharing so preview can resolve users and accounts in the org.
 */
public without sharing class InsertAssignedUserRecords {
  public class ProcessCSVResponse {
    @AuraEnabled
    public Boolean isSuccess;
    @AuraEnabled
    public String message;
    
    public ProcessCSVResponse(Boolean isSuccess, String message) {
      this.isSuccess = isSuccess;
      this.message = message;
    }
  }
  
  public class PreviewCSVResponse {
    @AuraEnabled
    public Integer totalRows;
    @AuraEnabled
    public Integer errorRowsCount;
    @AuraEnabled
    public List<String> validationErrors;
    
    public PreviewCSVResponse(Integer totalRows, Integer errorRowsCount, List<String> validationErrors) {
      this.totalRows = totalRows;
      this.errorRowsCount = errorRowsCount;
      this.validationErrors = validationErrors;
    }
  }
  
  // Helper method to normalize JavaScript row data to Apex format
  private static List<Map<String, String>> normalizeJSRowsData(List<Object> rowsData) {
    List<Map<String, String>> normalizedData = new List<Map<String, String>>();
    
    for (Object rowObj : rowsData) {
      Map<String, Object> jsRow;
      
      // Try direct cast first (most common case)
      if (rowObj instanceof Map<String, Object>) {
        jsRow = (Map<String, Object>) rowObj;
      } else {
        // Fallback to JSON conversion only if needed
        try {
          jsRow = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(rowObj));
        } catch (Exception e) {
          System.debug('Error processing row: ' + e.getMessage());
          continue;
        }
      }
      
      // Extract fields
      Map<String, String> apexRow = new Map<String, String>();
      
      Object userExtIdObj = jsRow.get('External Id');
      Object accountExtIdObj = jsRow.get('Account External Id');
      Object typeValueObj = jsRow.get('Title');
      
      if (userExtIdObj != null && String.isNotBlank(String.valueOf(userExtIdObj))) {
        apexRow.put('userExternalId', String.valueOf(userExtIdObj).trim());
      }
      if (accountExtIdObj != null && String.isNotBlank(String.valueOf(accountExtIdObj))) {
        apexRow.put('accountExternalId', String.valueOf(accountExtIdObj).trim());
      }
      if (typeValueObj != null && String.isNotBlank(String.valueOf(typeValueObj))) {
        apexRow.put('typeValue', String.valueOf(typeValueObj).trim());
      }
      
      normalizedData.add(apexRow);
    }
    
    return normalizedData;
  }
  
  @AuraEnabled
  public static PreviewCSVResponse previewAssignedUserCSV(List<Object> rowsData) {
    if (rowsData == null || rowsData.isEmpty()) {
      throw new AuraHandledException('Missing CSV data');
    }
    
    try {
      // Convert JS objects to Map<String, String>
      List<Map<String, String>> normalizedRowsData = normalizeJSRowsData(rowsData);
      
      // Detect duplicates before validation loop
      Set<String> userExternalIds = new Set<String>();
      Set<String> accountExternalIds = new Set<String>();
      Set<String> seenCombos = new Set<String>();
      // Map to track the first occurrence of each user-account combo
      Map<String, Integer> firstRowMap = new Map<String, Integer>();
      Map<Integer, String> duplicateRowErrors = new Map<Integer, String>();
      for (Map<String, String> rowData : normalizedRowsData) {
        if (rowData.containsKey('userExternalId')) {
          userExternalIds.add(rowData.get('userExternalId'));
        }
        if (rowData.containsKey('accountExternalId')) {
          accountExternalIds.add(rowData.get('accountExternalId'));
        }
      }
      /*List<Assigned_User__c> dbRecordsData = new List<Assigned_User__c>(
      [SELECT Id, User__r.External_Id__c, Account__r.External_Id__c FROM Assigned_User__c WHERE User__r.External_Id__c IN :userExternalIds AND Account__r.External_Id__c IN :accountExternalIds]
        );
      
      // Build a set of userExtId|accountExtId keys from db records
      Set<String> dbComboKeys = new Set<String>();
      for (Assigned_User__c dbRec : dbRecordsData) {
        if (dbRec.User__r != null && dbRec.Account__r != null) {
          dbComboKeys.add(dbRec.User__r.External_Id__c + '|' + dbRec.Account__r.External_Id__c);
        }
      }*/
      for (Integer i = 0; i < normalizedRowsData.size(); i++) {
        Map<String, String> row = normalizedRowsData[i];
        String userExtId = row.get('userExternalId');
        String accountExtId = row.get('accountExternalId');
        if (String.isNotBlank(userExtId) && String.isNotBlank(accountExtId)) {
          String key = userExtId + '|' + accountExtId;
          if (seenCombos.contains(key)) {
            Integer firstRow = firstRowMap.get(key);
            duplicateRowErrors.put(i+2, 'Duplicate: User External ID "' + userExtId + '" and Account External ID "' + accountExtId + '" already used in row ' + firstRow);
          } /*else if (dbComboKeys.contains(key)) {
            duplicateRowErrors.put(i+2, 'Duplicate in database: User External ID "' + userExtId + '" and Account External ID "' + accountExtId + '" already exist in the Organization');
          } */else {
            seenCombos.add(key);
            firstRowMap.put(key, i+2); // +2 for 1-based row and header
          }
        }
      }
      
      // Query existing Users and Accounts
      Map<String, User> userExternalIdMap = new Map<String, User>();
      if (!userExternalIds.isEmpty()) {
        for (User u : [SELECT Id, Name, External_Id__c FROM User WHERE External_Id__c IN :userExternalIds]) {
          userExternalIdMap.put(u.External_Id__c, u);
        }
      }
      
      Map<String, Account> accountExternalIdMap = new Map<String, Account>();
      Set<String> alternateAccountKeyValues = new Set<String>();
      if (!accountExternalIds.isEmpty()) {
        for (Account a : [
          SELECT Id, Name, External_Id__c, External_Id_Clean_Region__c, External_Id_Clean__c
          FROM Account
          WHERE External_Id__c IN :accountExternalIds
          OR External_Id_Clean_Region__c IN :accountExternalIds
          OR External_Id_Clean__c IN :accountExternalIds
        ]) {
          if (String.isNotBlank(a.External_Id__c) && accountExternalIds.contains(a.External_Id__c)) {
            accountExternalIdMap.put(a.External_Id__c, a);
          }
          collectAlternateAccountKeyValues(a, accountExternalIds, alternateAccountKeyValues, accountExternalIdMap);
        }
      }

      // Get active picklist values for Type__c
      Set<String> validTypeValues = new Set<String>();
      List<Schema.PicklistEntry> typePicklistEntries = Assigned_User__c.Type__c.getDescribe().getPicklistValues();
      for (Schema.PicklistEntry entry : typePicklistEntries) {
        if (entry.isActive()) {
          validTypeValues.add(entry.getValue());
        }
      }
      
      // Build preview data with validation - only count errors
      List<String> validationErrors = new List<String>();
      Integer rowNumber = 1;
      Integer errorCount = 0;
      
      for (Map<String, String> rowData : normalizedRowsData) {
        rowNumber++;
        Boolean hasError = false;
        List<String> rowErrors = new List<String>();
        
        // Check for duplicate error for this row
        if (duplicateRowErrors.containsKey(rowNumber)) {
          hasError = true;
          rowErrors.add(duplicateRowErrors.get(rowNumber));
        }
        
        // User External ID
        String userExtId = rowData.get('userExternalId');
        if (String.isBlank(userExtId)) {
          hasError = true;
          rowErrors.add('User External ID is missing');
        } else if (!userExternalIdMap.containsKey(userExtId)) {
          hasError = true;
          rowErrors.add('User with External ID "' + userExtId + '" not found');
        }
        
        // Account External ID
        String accountExtId = rowData.get('accountExternalId');
        if (String.isBlank(accountExtId)) {
          hasError = true;
          rowErrors.add('Account External ID is missing');
        } else if (alternateAccountKeyValues.contains(accountExtId)) {
          hasError = true;
          rowErrors.add(
            'Use Account External Id only (not Clean Region / Clean Id). Value: "' + accountExtId + '"'
          );
        } else if (!accountExternalIdMap.containsKey(accountExtId)) {
          hasError = true;
          rowErrors.add('Account with External ID "' + accountExtId + '" not found');
        }
        
        // Type value
        String typeValue = rowData.get('typeValue');
        if (String.isBlank(typeValue)) {
          hasError = true;
          rowErrors.add('Type value is missing');
        } else if (!validTypeValues.contains(typeValue)) {
          hasError = true;
          rowErrors.add('Type value "' + typeValue + '" is not a valid option. Allowed values: ' + String.join(new List<String>(validTypeValues), ', '));
        }

        if (hasError) {
          errorCount++;
        }
        
        if (!rowErrors.isEmpty()) {
          validationErrors.add('Row ' + rowNumber + ': ' + String.join(rowErrors, ', '));
        }
      }
      
      return new PreviewCSVResponse(normalizedRowsData.size(), errorCount, validationErrors);
    } catch (Exception e) {
      throw new AuraHandledException('Error parsing CSV: ' + e.getMessage());
    }
  }
  
  @AuraEnabled
  public static ProcessCSVResponse processAssignedUserCSV(List<Object> rowsData) {
    if (rowsData == null || rowsData.isEmpty()) {
      throw new AuraHandledException('Missing CSV data');
    }
    
    List<Assigned_User__c> recordsToInsert = new List<Assigned_User__c>();
    
    // Convert JS objects to Map<String, String>
    List<Map<String, String>> normalizedRowsData = normalizeJSRowsData(rowsData);
    
    if (normalizedRowsData.isEmpty()) {
      throw new AuraHandledException('No valid records found in CSV file');
    }
    
    // Collect all external IDs from CSV data
    Set<String> userExternalIds = new Set<String>();
    Set<String> accountExternalIds = new Set<String>();
    for (Map<String, String> rowData : normalizedRowsData) {
      if (rowData.containsKey('userExternalId')) {
        userExternalIds.add(rowData.get('userExternalId'));
      }
      if (rowData.containsKey('accountExternalId')) {
        accountExternalIds.add(rowData.get('accountExternalId'));
      }
    }
    
    // Query Users by External_Id__c
    Map<String, Id> userExternalIdToIdMap = new Map<String, Id>();
    Set<Id> activeUserIds = new Set<Id>();
    if (!userExternalIds.isEmpty()) {
      for (User u : [SELECT Id, External_Id__c, IsActive FROM User WHERE External_Id__c IN :userExternalIds]) {
        userExternalIdToIdMap.put(u.External_Id__c, u.Id);
        if (u.IsActive) {
          activeUserIds.add(u.Id);
        }
      }
    }
    
    Map<String, Id> accountExternalIdToIdMap = new Map<String, Id>();
    if (!accountExternalIds.isEmpty()) {
      Map<String, Account> resolved = new Map<String, Account>();
      Set<String> alternateKeys = new Set<String>();
      for (Account a : [
        SELECT Id, External_Id__c, External_Id_Clean_Region__c, External_Id_Clean__c
        FROM Account
        WHERE External_Id__c IN :accountExternalIds
        OR External_Id_Clean_Region__c IN :accountExternalIds
        OR External_Id_Clean__c IN :accountExternalIds
      ]) {
        if (String.isNotBlank(a.External_Id__c) && accountExternalIds.contains(a.External_Id__c)) {
          resolved.put(a.External_Id__c, a);
        }
        collectAlternateAccountKeyValues(a, accountExternalIds, alternateKeys, resolved);
      }
      for (String extId : accountExternalIds) {
        if (resolved.containsKey(extId)) {
          accountExternalIdToIdMap.put(extId, resolved.get(extId).Id);
        }
      }
    }
    
    // Create Assigned_User__c records
    for (Map<String, String> rowData : normalizedRowsData) {
      Assigned_User__c record = new Assigned_User__c();
      
      // Set User__c lookup field
      if (rowData.containsKey('userExternalId')) {
        String userExtId = rowData.get('userExternalId');
        if (userExternalIdToIdMap.containsKey(userExtId)) {
          Id userId = userExternalIdToIdMap.get(userExtId);
          record.User__c = userId;
          if (activeUserIds.contains(userId)) {
            record.OwnerId = userId;
          }
        } else {
          continue;
        }
      } else {
        continue; // Skip this record if user external id missing
      }
      
      // Set Account__c lookup field
      if (rowData.containsKey('accountExternalId')) {
        String accountExtId = rowData.get('accountExternalId');
        if (accountExternalIdToIdMap.containsKey(accountExtId)) {
          record.Account__c = accountExternalIdToIdMap.get(accountExtId);
        } else {
          continue;
        }
      } else {
        continue; // Skip this record if account external id missing
      }
      
      // Set Type__c picklist field
      if (rowData.containsKey('typeValue')) {
        record.Type__c = rowData.get('typeValue');
      } else {
        continue; // Skip this record if type missing
      }
      
      recordsToInsert.add(record);
    }
    
    
    // Start the batch job for DML operations
    Id batchJobId;
    Boolean isSuccess = false;
    String message;
    try {
      batchJobId = Database.executeBatch(new BatchInsertAssignedUserRecords(recordsToInsert), 100);
    } catch (Exception e) {
      isSuccess = false;
      message = 'Batch start failed: ' + e.getMessage();
    }
    
    if (batchJobId != null) {
      isSuccess = true;
      message = 'Batch job started. We would send an email notification upon completion.';
    }
    return new ProcessCSVResponse(isSuccess, message);
  }
  
  private static void collectAlternateAccountKeyValues(
    Account a,
    Set<String> requestedKeys,
    Set<String> alternateOnlyKeys,
    Map<String, Account> resolvedByExternalId
  ) {
    if (a == null || requestedKeys == null || alternateOnlyKeys == null) {
      return;
    }
  List<String> alternates = new List<String>{
      a.External_Id_Clean_Region__c,
      a.External_Id_Clean__c
    };
    for (String alt : alternates) {
      if (String.isBlank(alt) || !requestedKeys.contains(alt)) {
        continue;
      }
      Boolean hasTrueExternalId =
        String.isNotBlank(a.External_Id__c) && requestedKeys.contains(a.External_Id__c);
      if (!hasTrueExternalId && !resolvedByExternalId.containsKey(alt)) {
        alternateOnlyKeys.add(alt);
      }
    }
  }

  // private static void deleteAssignedUsersWithNoTotal_Revenue(List<id> accountsIds){
    //   if (accountsIds == null || accountsIds.isEmpty()) {
      //     return;
    //   }
    //   List<Assigned_User__c> assignedUsers = [SELECT Id, Status__c, Total_Revenue_Calculated__c FROM Assigned_User__c WHERE Account__c IN :accountsIds];
    //   List<Assigned_User__c> usersToDelete = new List<Assigned_User__c>();
    //   List<Assigned_User__c> usersToUpdate = new List<Assigned_User__c>();
    
    //   for (Assigned_User__c user : assignedUsers) {
      //     if (user.Total_Revenue_Calculated__c == null || user.Total_Revenue_Calculated__c <= 0) {
        //       usersToDelete.add(user);
      //     } else {
        //       user.Status__c = 'Inactive';
        //       usersToUpdate.add(user);
      //     }
    //   }
    //   if (!usersToDelete.isEmpty()) {
      //     delete usersToDelete;
    //   }
    //   if (!usersToUpdate.isEmpty()) {
      //     update usersToUpdate;
    //   }
  // }
  
}