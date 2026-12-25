/**
 * Gift-activity owner queries for Gifts ROI team filters.
 */
public without sharing class GiftsRoiReportTeamQuery {

  public static List<GiftsRoiReportController.FilterOption> loadAccountFilterOptions() {
    Set<Id> accountIds = loadGiftAccountIds();
    return loadAccountOptionsByIds(accountIds, null);
  }

  public static List<GiftsRoiReportController.FilterOption> loadAccountOptionsByIds(
    Set<Id> accountIds,
    String searchTerm
  ) {
    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    if (accountIds == null || accountIds.isEmpty()) {
      return options;
    }

    String pattern = toLikePattern(searchTerm);
    String soql =
      'SELECT Id, Name, External_Id_Clean_Region__c ' +
      'FROM Account ' +
      'WHERE Id IN :accountIds ';
    if (pattern != null) {
      soql += 'AND (Name LIKE :pattern OR External_Id_Clean_Region__c LIKE :pattern) ';
    }
    soql += 'WITH USER_MODE ORDER BY Name ASC LIMIT 2000';

    Map<Id, GiftsRoiReportController.FilterOption> byId =
      new Map<Id, GiftsRoiReportController.FilterOption>();
    for (Account acc : Database.query(soql)) {
      if (byId.containsKey(acc.Id)) {
        continue;
      }
      GiftsRoiReportController.FilterOption opt = new GiftsRoiReportController.FilterOption();
      opt.value = acc.Id;
      opt.label = acc.Name;
      opt.externalId = acc.External_Id_Clean_Region__c;
      byId.put(acc.Id, opt);
    }

    List<GiftsRoiReportController.FilterOption> sorted =
      new List<GiftsRoiReportController.FilterOption>(byId.values());
    sorted.sort(new AccountOptionComparator());
    return sorted;
  }

  private class AccountOptionComparator implements Comparator<GiftsRoiReportController.FilterOption> {
    public Integer compare(
      GiftsRoiReportController.FilterOption left,
      GiftsRoiReportController.FilterOption right
    ) {
      String leftLabel = left != null && left.label != null ? left.label : '';
      String rightLabel = right != null && right.label != null ? right.label : '';
      return leftLabel.toLowerCase().compareTo(rightLabel.toLowerCase());
    }
  }

  private static String toLikePattern(String searchTerm) {
    if (String.isBlank(searchTerm) || searchTerm.trim().length() < 2) {
      return null;
    }
    String escaped = searchTerm.trim();
    escaped = escaped.replace('\\', '\\\\');
    escaped = escaped.replace('%', '\\%');
    escaped = escaped.replace('_', '\\_');
    return '%' + escaped + '%';
  }

  public static List<GiftsRoiReportController.FilterOption> loadCompanyFilterOptions() {
    Set<String> values = new Set<String>();
    for (AggregateResult ar : [
      SELECT Company__c val
      FROM Account_Activity__c
      WHERE Company__c != NULL
      GROUP BY Company__c
      LIMIT 200
    ]) {
      values.add((String) ar.get('val'));
    }
    for (AggregateResult ar : [
      SELECT Company__c val
      FROM Visit__c
      WHERE Company__c != NULL
      GROUP BY Company__c
      LIMIT 200
    ]) {
      values.add((String) ar.get('val'));
    }
    values.add('IDH');
    List<String> sorted = new List<String>(values);
    sorted.sort();
    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    for (String val : sorted) {
      GiftsRoiReportController.FilterOption opt = new GiftsRoiReportController.FilterOption();
      opt.value = val;
      opt.label = val;
      options.add(opt);
    }
    return options;
  }

  public static List<GiftsRoiReportController.FilterOption> loadBusinessSegmentFilterOptions() {
    return loadDistinctUserPicklistOptions('BusinessSegment__c');
  }

  private static List<GiftsRoiReportController.FilterOption> loadDistinctUserPicklistOptions(
    String fieldApi
  ) {
    Set<Id> ownerIds = loadGiftOwnerIds();
    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    if (ownerIds.isEmpty()) {
      return options;
    }
    String soql =
      'SELECT ' +
      fieldApi +
      ' val FROM User WHERE Id IN :ownerIds AND IsActive = TRUE AND ' +
      fieldApi +
      ' != NULL GROUP BY ' +
      fieldApi +
      ' ORDER BY ' +
      fieldApi +
      ' ASC LIMIT 200';
    for (AggregateResult ar : Database.query(soql)) {
      String val = (String) ar.get('val');
      if (String.isBlank(val)) {
        continue;
      }
      GiftsRoiReportController.FilterOption opt = new GiftsRoiReportController.FilterOption();
      opt.value = val;
      opt.label = val;
      options.add(opt);
    }
    return options;
  }

  private static Set<Id> loadGiftAccountIds() {
    Set<Id> accountIds = new Set<Id>();
    for (AggregateResult ar : [
      SELECT Account__c accId
      FROM Visit__c
      WHERE Account__c != NULL
      GROUP BY Account__c
      LIMIT 2000
    ]) {
      accountIds.add((Id) ar.get('accId'));
    }
    for (AggregateResult ar : [
      SELECT Account__c accId
      FROM Account_Activity__c
      WHERE Account__c != NULL
      GROUP BY Account__c
      LIMIT 2000
    ]) {
      accountIds.add((Id) ar.get('accId'));
    }
    return accountIds;
  }

  private static Set<Id> loadGiftOwnerIds() {
    Set<Id> ownerIds = new Set<Id>();
    for (AggregateResult ar : [
      SELECT OwnerId ownerId
      FROM Visit__c
      WHERE OwnerId != NULL
      GROUP BY OwnerId
      LIMIT 2000
    ]) {
      ownerIds.add((Id) ar.get('ownerId'));
    }
    for (AggregateResult ar : [
      SELECT OwnerId ownerId
      FROM Account_Activity__c
      WHERE OwnerId != NULL
      GROUP BY OwnerId
      LIMIT 2000
    ]) {
      ownerIds.add((Id) ar.get('ownerId'));
    }
    return ownerIds;
  }
}