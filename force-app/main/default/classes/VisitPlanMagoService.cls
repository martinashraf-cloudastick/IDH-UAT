/**
 * Month-over-month MAGO% aggregation from AccountTargetRevenue__c by External_Id_Clean_Region__c.
 */
public without sharing class VisitPlanMagoService {

  private static final String ATR_TYPE_MONTH = 'Month';
  private static final Decimal SORT_LAST_PLACEHOLDER = 999999;
  private static final Set<String> WALK_IN_ACCOUNT_TYPES = new Set<String>{
    'Dr Lead',
    'Walk-in'
  };

  public class BrandRevenueTotals {
    public Decimal mokhtabarWalkIn { get; set; }
    public Decimal alborgWalkIn { get; set; }
    public Decimal borgscanWalkIn { get; set; }
    public Decimal mokhtabarCorporate { get; set; }
    public Decimal alborgCorporate { get; set; }
    public Decimal borgscanCorporate { get; set; }

    public BrandRevenueTotals() {
      mokhtabarWalkIn = 0;
      alborgWalkIn = 0;
      borgscanWalkIn = 0;
      mokhtabarCorporate = 0;
      alborgCorporate = 0;
      borgscanCorporate = 0;
    }
  }

  public class MagoGrowth {
    @AuraEnabled public Decimal mokhtabarWalkInGrowth { get; set; }
    @AuraEnabled public Decimal alborgWalkInGrowth { get; set; }
    @AuraEnabled public Decimal borgscanWalkInGrowth { get; set; }
    @AuraEnabled public Decimal mokhtabarCorporateGrowth { get; set; }
    @AuraEnabled public Decimal alborgCorporateGrowth { get; set; }
    @AuraEnabled public Decimal borgscanCorporateGrowth { get; set; }
  }

  public class MagoAccountKey {
    public Id accountId { get; set; }
    public String externalIdCleanRegion { get; set; }
    public String accountType { get; set; }
  }

  /**
   * Rep company drives which MAGO brand columns apply. Managers often lack FLS on User.Company__c.
   */
  public static String getRepCompanyForMago(Id repUserId) {
    if (repUserId == null) {
      return null;
    }
    List<User> reps = Database.queryWithBinds(
      'SELECT Company__c FROM User WHERE Id = :repUserId LIMIT 1',
      new Map<String, Object>{ 'repUserId' => repUserId },
      AccessLevel.SYSTEM_MODE
    );
    return reps.isEmpty() ? null : reps[0].Company__c;
  }

  /**
   * Region key and account type for MAGO. Managers often lack FLS on related Account fields.
   */
  public static Map<Id, MagoAccountKey> getMagoAccountKeysByAuv(Id repUserId) {
    Map<Id, MagoAccountKey> keysByAuv = new Map<Id, MagoAccountKey>();
    if (repUserId == null) {
      return keysByAuv;
    }
    for (Assigned_User_Visits__c auv : (List<Assigned_User_Visits__c>) Database.queryWithBinds(
      'SELECT Id, Account__c, Account__r.External_Id_Clean_Region__c, Account__r.AccountType__c' +
        ' FROM Assigned_User_Visits__c' +
        ' WHERE User__c = :repUserId AND Status__c = \'Active\' AND Account__c != NULL',
      new Map<String, Object>{ 'repUserId' => repUserId },
      AccessLevel.SYSTEM_MODE
    )) {
      MagoAccountKey key = new MagoAccountKey();
      key.accountId = auv.Account__c;
      key.externalIdCleanRegion = auv.Account__r != null
        ? auv.Account__r.External_Id_Clean_Region__c
        : null;
      key.accountType = auv.Account__r != null ? auv.Account__r.AccountType__c : null;
      keysByAuv.put(auv.Id, key);
    }
    return keysByAuv;
  }

  public static Set<String> collectRegionKeys(Map<Id, MagoAccountKey> keysByAuv) {
    Set<String> regionKeys = new Set<String>();
    if (keysByAuv == null) {
      return regionKeys;
    }
    for (MagoAccountKey key : keysByAuv.values()) {
      if (key != null && String.isNotBlank(key.externalIdCleanRegion)) {
        regionKeys.add(key.externalIdCleanRegion);
      }
    }
    return regionKeys;
  }

  public static Map<String, BrandRevenueTotals> aggregateByExtIdRegion(
    Set<String> regionKeys,
    Integer year,
    Integer month
  ) {
    return aggregateByExtIdRegion(regionKeys, year, month, AccessLevel.USER_MODE);
  }

  public static Map<String, BrandRevenueTotals> aggregateByExtIdRegionForReview(
    Set<String> regionKeys,
    Integer year,
    Integer month
  ) {
    return aggregateByExtIdRegion(regionKeys, year, month, AccessLevel.SYSTEM_MODE);
  }

  /**
   * Manager review MAGO: query ATR by Account__c in system mode so manager FLS/sharing
   * cannot blank revenue. Region relationship filters are unreliable in system mode.
   */
  public static Map<String, BrandRevenueTotals> aggregateForManagerReview(
    Map<Id, MagoAccountKey> keysByAuv,
    Integer year,
    Integer month
  ) {
    Map<String, BrandRevenueTotals> totalsByRegion = new Map<String, BrandRevenueTotals>();
    Map<Id, String> regionByAccountId = new Map<Id, String>();
    Set<Id> accountIds = new Set<Id>();

    if (keysByAuv == null || keysByAuv.isEmpty() || year == null || month == null) {
      return totalsByRegion;
    }

    for (MagoAccountKey key : keysByAuv.values()) {
      if (key == null || key.accountId == null) {
        continue;
      }
      String regionKey = normalizeExtId(key.externalIdCleanRegion);
      if (regionKey == null) {
        continue;
      }
      accountIds.add(key.accountId);
      regionByAccountId.put(key.accountId, regionKey);
      if (!totalsByRegion.containsKey(regionKey)) {
        totalsByRegion.put(regionKey, new BrandRevenueTotals());
      }
    }

    if (accountIds.isEmpty()) {
      return totalsByRegion;
    }

    Map<String, Schema.SObjectField> atrFields = Schema.sObjectType.AccountTargetRevenue__c.fields.getMap();
    Map<String, Object> binds = new Map<String, Object>{
      'atrType' => ATR_TYPE_MONTH,
      'year' => year,
      'month' => month,
      'accountIds' => accountIds
    };

    AtrQueryResult queryResult = queryAtrRowsForManagerReview(atrFields, binds);
    if (queryResult.fields == null || queryResult.fields.queryFieldNames().isEmpty()) {
      return totalsByRegion;
    }

    for (SObject row : queryResult.rows) {
      AccountTargetRevenue__c atr = (AccountTargetRevenue__c) row;
      String regionKey = regionByAccountId.get(atr.Account__c);
      if (regionKey == null || !totalsByRegion.containsKey(regionKey)) {
        continue;
      }
      BrandRevenueTotals totals = totalsByRegion.get(regionKey);
      RevenueFieldNames fields = queryResult.fields;
      totals.mokhtabarWalkIn += nvl((Decimal) atr.get(fields.mokhtabarWalkIn));
      totals.alborgWalkIn += nvl((Decimal) atr.get(fields.alborgWalkIn));
      totals.borgscanWalkIn += nvl((Decimal) atr.get(fields.borgscanWalkIn));
      totals.mokhtabarCorporate += nvl((Decimal) atr.get(fields.mokhtabarCorporate));
      totals.alborgCorporate += nvl((Decimal) atr.get(fields.alborgCorporate));
      totals.borgscanCorporate += nvl((Decimal) atr.get(fields.borgscanCorporate));
    }

    return totalsByRegion;
  }

  private class AtrQueryResult {
    public List<SObject> rows;
    public RevenueFieldNames fields;
  }

  private static AtrQueryResult queryAtrRowsForManagerReview(
    Map<String, Schema.SObjectField> atrFields,
    Map<String, Object> binds
  ) {
    AtrQueryResult empty = new AtrQueryResult();
    empty.rows = new List<SObject>();

    RevenueFieldNames legacyFields = new RevenueFieldNames(atrFields, true);
    if (legacyFields.queryFieldNames().isEmpty()) {
      empty.fields = legacyFields;
      return empty;
    }

    AtrQueryResult systemResult = runAtrAccountQuery(legacyFields, binds, AccessLevel.SYSTEM_MODE);
    if (!systemResult.rows.isEmpty()) {
      return systemResult;
    }

    return runAtrAccountQuery(legacyFields, binds, AccessLevel.USER_MODE);
  }

  private static AtrQueryResult runAtrAccountQuery(
    RevenueFieldNames fields,
    Map<String, Object> binds,
    AccessLevel accessLevel
  ) {
    AtrQueryResult result = new AtrQueryResult();
    result.fields = fields;
    String soql =
      'SELECT Account__c, ' +
      String.join(new List<String>(fields.queryFieldNames()), ', ') +
      ' FROM AccountTargetRevenue__c' +
      ' WHERE Type__c = :atrType' +
      ' AND Year__c = :year' +
      ' AND Month__c = :month' +
      ' AND Account__c IN :accountIds' +
      ' LIMIT 50000';
    try {
      result.rows = Database.queryWithBinds(soql, binds, accessLevel);
    } catch (QueryException e) {
      result.rows = new List<SObject>();
    }
    return result;
  }

  private static Map<String, BrandRevenueTotals> aggregateByExtIdRegion(
    Set<String> regionKeys,
    Integer year,
    Integer month,
    AccessLevel accessLevel
  ) {
    AggregateContext context = buildAggregateContext(regionKeys, year, month);
    if (context == null) {
      return new Map<String, BrandRevenueTotals>();
    }

    List<SObject> rows;
    try {
      rows = queryAtrRows(context.fields, context.binds, accessLevel);
    } catch (QueryException e) {
      RevenueFieldNames legacyFields = new RevenueFieldNames(context.atrFields, true);
      if (legacyFields.queryFieldNames().isEmpty()) {
        return context.totalsByRegion;
      }
      context.fields = legacyFields;
      try {
        rows = queryAtrRows(context.fields, context.binds, accessLevel);
      } catch (QueryException e2) {
        return context.totalsByRegion;
      }
    }

    return accumulateTotals(rows, context.fields, context.totalsByRegion);
  }

  private class AggregateContext {
    public Map<String, BrandRevenueTotals> totalsByRegion;
    public Map<String, Schema.SObjectField> atrFields;
    public RevenueFieldNames fields;
    public Map<String, Object> binds;
  }

  private static AggregateContext buildAggregateContext(
    Set<String> regionKeys,
    Integer year,
    Integer month
  ) {
    return buildAggregateContext(regionKeys, year, month, false);
  }

  private static AggregateContext buildAggregateContext(
    Set<String> regionKeys,
    Integer year,
    Integer month,
    Boolean schemaOnlyFields
  ) {
    if (regionKeys == null || regionKeys.isEmpty() || year == null || month == null) {
      return null;
    }

    AggregateContext context = new AggregateContext();
    context.totalsByRegion = new Map<String, BrandRevenueTotals>();
    Set<String> normalizedKeys = new Set<String>();
    for (String regionKey : regionKeys) {
      String key = normalizeExtId(regionKey);
      if (key != null) {
        normalizedKeys.add(key);
        context.totalsByRegion.put(key, new BrandRevenueTotals());
      }
    }
    if (normalizedKeys.isEmpty()) {
      return null;
    }

    try {
      context.atrFields = Schema.sObjectType.AccountTargetRevenue__c.fields.getMap();
    } catch (Exception e) {
      return null;
    }

    context.fields = resolveRevenueFieldNames(context.atrFields, schemaOnlyFields);
    if (context.fields == null || context.fields.queryFieldNames().isEmpty()) {
      return null;
    }

    context.binds = new Map<String, Object>{
      'atrType' => ATR_TYPE_MONTH,
      'year' => year,
      'month' => month,
      'normalizedKeys' => normalizedKeys
    };
    return context;
  }

  private static Map<String, BrandRevenueTotals> accumulateTotals(
    List<SObject> rows,
    RevenueFieldNames fields,
    Map<String, BrandRevenueTotals> totalsByRegion
  ) {
    for (SObject row : rows) {
      AccountTargetRevenue__c atr = (AccountTargetRevenue__c) row;
      String key = normalizeExtId(atr.Account__r.External_Id_Clean_Region__c);
      if (key == null || !totalsByRegion.containsKey(key)) {
        continue;
      }
      BrandRevenueTotals totals = totalsByRegion.get(key);
      totals.mokhtabarWalkIn += nvl((Decimal) atr.get(fields.mokhtabarWalkIn));
      totals.alborgWalkIn += nvl((Decimal) atr.get(fields.alborgWalkIn));
      totals.borgscanWalkIn += nvl((Decimal) atr.get(fields.borgscanWalkIn));
      totals.mokhtabarCorporate += nvl((Decimal) atr.get(fields.mokhtabarCorporate));
      totals.alborgCorporate += nvl((Decimal) atr.get(fields.alborgCorporate));
      totals.borgscanCorporate += nvl((Decimal) atr.get(fields.borgscanCorporate));
    }
    return totalsByRegion;
  }

  private static RevenueFieldNames resolveRevenueFieldNames(
    Map<String, Schema.SObjectField> atrFields,
    Boolean schemaOnly
  ) {
    if (!hasAtrField(atrFields, 'AlMokhtabarWalkInRevenue__c')) {
      RevenueFieldNames legacyFields = new RevenueFieldNames(atrFields, true, schemaOnly);
      if (!legacyFields.queryFieldNames().isEmpty()) {
        return legacyFields;
      }
    }
    RevenueFieldNames splitFields = new RevenueFieldNames(atrFields, false, schemaOnly);
    if (!splitFields.queryFieldNames().isEmpty()) {
      return splitFields;
    }
    return new RevenueFieldNames(atrFields, true, schemaOnly);
  }

  private static Boolean hasAtrField(
    Map<String, Schema.SObjectField> atrFields,
    String fieldName
  ) {
    if (atrFields == null || String.isBlank(fieldName)) {
      return false;
    }
    if (atrFields.containsKey(fieldName)) {
      return true;
    }
    for (String key : atrFields.keySet()) {
      if (key.equalsIgnoreCase(fieldName)) {
        return true;
      }
    }
    return false;
  }

  private static List<SObject> queryAtrRows(
    RevenueFieldNames fields,
    Map<String, Object> binds,
    AccessLevel accessLevel
  ) {
    String soql =
      'SELECT Account__r.External_Id_Clean_Region__c, ' +
      String.join(new List<String>(fields.queryFieldNames()), ', ') +
      ' FROM AccountTargetRevenue__c' +
      ' WHERE Type__c = :atrType' +
      ' AND Year__c = :year' +
      ' AND Month__c = :month' +
      ' AND Account__r.External_Id_Clean_Region__c IN :normalizedKeys' +
      ' LIMIT 50000';
    return Database.queryWithBinds(soql, binds, accessLevel);
  }

  private class RevenueFieldNames {
    public final String mokhtabarWalkIn;
    public final String alborgWalkIn;
    public final String borgscanWalkIn;
    public final String mokhtabarCorporate;
    public final String alborgCorporate;
    public final String borgscanCorporate;

    public RevenueFieldNames(
      Map<String, Schema.SObjectField> atrFields,
      Boolean legacyOnly
    ) {
      this(atrFields, legacyOnly, false);
    }

    public RevenueFieldNames(
      Map<String, Schema.SObjectField> atrFields,
      Boolean legacyOnly,
      Boolean schemaOnly
    ) {
      if (legacyOnly) {
        mokhtabarWalkIn = pickField(atrFields, 'AlMokhtabar_Revenue__c', schemaOnly);
        alborgWalkIn = pickField(atrFields, 'AlBorg_Revenue__c', schemaOnly);
        borgscanWalkIn = pickField(atrFields, 'AlBorgscan_Revenue__c', schemaOnly);
        mokhtabarCorporate = pickField(atrFields, 'Corporate_Revenue__c', schemaOnly);
        alborgCorporate = pickField(atrFields, 'Corporate_Revenue__c', schemaOnly);
        borgscanCorporate = pickField(atrFields, 'Corporate_Revenue__c', schemaOnly);
        return;
      }

      mokhtabarWalkIn = pickFieldPair(
        atrFields,
        'AlMokhtabarWalkInRevenue__c',
        'AlMokhtabar_Revenue__c',
        schemaOnly
      );
      alborgWalkIn = pickFieldPair(
        atrFields,
        'AlBorgWalkInRevenue__c',
        'AlBorg_Revenue__c',
        schemaOnly
      );
      borgscanWalkIn = pickFieldPair(
        atrFields,
        'AlBorgScanWalkInRevenue__c',
        'AlBorgscan_Revenue__c',
        schemaOnly
      );
      mokhtabarCorporate = pickFieldPair(
        atrFields,
        'AlMokhtabarCorporateRevenue__c',
        'Corporate_Revenue__c',
        schemaOnly
      );
      alborgCorporate = pickFieldPair(
        atrFields,
        'AlBorgCorporateRevenue__c',
        'Corporate_Revenue__c',
        schemaOnly
      );
      borgscanCorporate = pickFieldPair(
        atrFields,
        'AlBorgScanCorporateRevenue__c',
        'Corporate_Revenue__c',
        schemaOnly
      );
    }

    public Set<String> queryFieldNames() {
      Set<String> names = new Set<String>();
      addIfPresent(names, mokhtabarWalkIn);
      addIfPresent(names, alborgWalkIn);
      addIfPresent(names, borgscanWalkIn);
      addIfPresent(names, mokhtabarCorporate);
      addIfPresent(names, alborgCorporate);
      addIfPresent(names, borgscanCorporate);
      return names;
    }

    private void addIfPresent(Set<String> names, String fieldName) {
      if (String.isNotBlank(fieldName)) {
        names.add(fieldName);
      }
    }

    private String pickField(
      Map<String, Schema.SObjectField> atrFields,
      String fieldName,
      Boolean schemaOnly
    ) {
      if (schemaOnly) {
        return VisitPlanMagoService.pickSchemaField(atrFields, fieldName);
      }
      return VisitPlanMagoService.isAtrFieldQueryable(fieldName) ? fieldName : null;
    }

    private String pickFieldPair(
      Map<String, Schema.SObjectField> atrFields,
      String primary,
      String fallback,
      Boolean schemaOnly
    ) {
      if (schemaOnly) {
        return VisitPlanMagoService.pickSchemaFieldPair(atrFields, primary, fallback);
      }
      return VisitPlanMagoService.pickAtrField(primary, fallback);
    }
  }

  private static String pickSchemaField(
    Map<String, Schema.SObjectField> atrFields,
    String fieldName
  ) {
    if (String.isBlank(fieldName) || atrFields == null) {
      return null;
    }
    if (atrFields.containsKey(fieldName)) {
      return fieldName;
    }
    for (String key : atrFields.keySet()) {
      if (key.equalsIgnoreCase(fieldName)) {
        return key;
      }
    }
    return null;
  }

  private static String pickSchemaFieldPair(
    Map<String, Schema.SObjectField> atrFields,
    String primary,
    String fallback
  ) {
    String primaryField = pickSchemaField(atrFields, primary);
    if (primaryField != null) {
      return primaryField;
    }
    return pickSchemaField(atrFields, fallback);
  }

  @TestVisible
  private static Set<String> resolveAtrQueryFields() {
    return new RevenueFieldNames(
        Schema.sObjectType.AccountTargetRevenue__c.fields.getMap(),
        false
      )
      .queryFieldNames();
  }

  private static String pickAtrField(String primary, String fallback) {
    if (isAtrFieldQueryable(primary)) {
      return primary;
    }
    if (isAtrFieldQueryable(fallback)) {
      return fallback;
    }
    return null;
  }

  @TestVisible
  private static String pickLegacyAtrFieldForTest(String fieldName) {
    return isAtrFieldQueryable(fieldName) ? fieldName : null;
  }

  @TestVisible
  private static String pickAtrFieldForTest(String primary, String fallback) {
    return pickAtrField(primary, fallback);
  }

  private static Boolean isAtrFieldQueryable(String fieldName) {
    return hasAtrField(Schema.sObjectType.AccountTargetRevenue__c.fields.getMap(), fieldName);
  }

  public static MagoGrowth computeGrowth(BrandRevenueTotals current, BrandRevenueTotals prior) {
    MagoGrowth growth = new MagoGrowth();
    if (current == null || prior == null) {
      return growth;
    }
    growth.mokhtabarWalkInGrowth = growthRatio(current.mokhtabarWalkIn, prior.mokhtabarWalkIn);
    growth.alborgWalkInGrowth = growthRatio(current.alborgWalkIn, prior.alborgWalkIn);
    growth.borgscanWalkInGrowth = growthRatio(current.borgscanWalkIn, prior.borgscanWalkIn);
    growth.mokhtabarCorporateGrowth = growthRatio(
      current.mokhtabarCorporate,
      prior.mokhtabarCorporate
    );
    growth.alborgCorporateGrowth = growthRatio(current.alborgCorporate, prior.alborgCorporate);
    growth.borgscanCorporateGrowth = growthRatio(
      current.borgscanCorporate,
      prior.borgscanCorporate
    );
    return growth;
  }

  public static Decimal growthRatio(Decimal current, Decimal prior) {
    if (prior == null || prior == 0) {
      return null;
    }
    return nvl(current) / prior;
  }

  public static Boolean isWalkInAccountType(String accountType) {
    return accountType != null && WALK_IN_ACCOUNT_TYPES.contains(accountType);
  }

  public static Boolean showMokhtabarColumns(String userCompany) {
    return userCompany == 'Al Mokhtabar' || userCompany == 'IDH';
  }

  public static Boolean showAlborgColumns(String userCompany) {
    return userCompany == 'Al Borg' || userCompany == 'IDH';
  }

  public static Boolean showBorgscanColumns(String userCompany) {
    return userCompany == 'Borgscan' ||
      userCompany == 'Al Borgscan' ||
      userCompany == 'IDH';
  }

  public static Decimal computePriorityGrowth(
    MagoGrowth growth,
    String userCompany,
    String accountType
  ) {
    if (growth == null) {
      return SORT_LAST_PLACEHOLDER;
    }
    Boolean walkIn = isWalkInAccountType(accountType);
    List<Decimal> eligible = new List<Decimal>();

    if (walkIn) {
      addIfEligible(eligible, growth.mokhtabarWalkInGrowth, showMokhtabarColumns(userCompany));
      addIfEligible(eligible, growth.alborgWalkInGrowth, showAlborgColumns(userCompany));
      addIfEligible(eligible, growth.borgscanWalkInGrowth, showBorgscanColumns(userCompany));
    } else {
      addIfEligible(eligible, growth.mokhtabarCorporateGrowth, showMokhtabarColumns(userCompany));
      addIfEligible(eligible, growth.alborgCorporateGrowth, showAlborgColumns(userCompany));
      addIfEligible(eligible, growth.borgscanCorporateGrowth, showBorgscanColumns(userCompany));
    }

    if (eligible.isEmpty()) {
      return SORT_LAST_PLACEHOLDER;
    }
    eligible.sort();
    return eligible[0];
  }

  private static void addIfEligible(List<Decimal> eligible, Decimal value, Boolean include) {
    if (include && value != null) {
      eligible.add(value);
    }
  }

  public static Decimal getSortLastPlaceholder() {
    return SORT_LAST_PLACEHOLDER;
  }

  public static String formatMagoDisplay(Decimal priorityGrowth) {
    if (priorityGrowth == null || priorityGrowth >= SORT_LAST_PLACEHOLDER) {
      return null;
    }
    return String.valueOf((priorityGrowth * 100).setScale(1, RoundingMode.HALF_UP)) + '%';
  }

  @TestVisible
  public static String normalizeExtId(String extId) {
    if (String.isBlank(extId)) {
      return null;
    }
    String trimmed = extId.trim();
    return trimmed == '0' ? null : trimmed;
  }

  private static Decimal nvl(Decimal value) {
    return value == null ? 0 : value;
  }
}
