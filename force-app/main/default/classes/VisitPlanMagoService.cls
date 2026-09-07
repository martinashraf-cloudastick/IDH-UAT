/**
 * Month-over-month MAGO% aggregation from AccountTargetRevenue__c by External_Id_Clean_Region__c.
 */
public with sharing class VisitPlanMagoService {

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

  public static Map<String, BrandRevenueTotals> aggregateByExtIdRegion(
    Set<String> regionKeys,
    Integer year,
    Integer month
  ) {
    Map<String, BrandRevenueTotals> totalsByRegion = new Map<String, BrandRevenueTotals>();
    if (regionKeys == null || regionKeys.isEmpty() || year == null || month == null) {
      return totalsByRegion;
    }

    Set<String> normalizedKeys = new Set<String>();
    for (String regionKey : regionKeys) {
      String key = normalizeExtId(regionKey);
      if (key != null) {
        normalizedKeys.add(key);
        totalsByRegion.put(key, new BrandRevenueTotals());
      }
    }
    if (normalizedKeys.isEmpty()) {
      return totalsByRegion;
    }

    Map<String, Schema.SObjectField> atrFields = Schema.sObjectType.AccountTargetRevenue__c.fields
      .getMap();
    RevenueFieldNames fields = new RevenueFieldNames(atrFields, false);
    if (fields.queryFieldNames().isEmpty()) {
      fields = new RevenueFieldNames(atrFields, true);
    }
    if (fields.queryFieldNames().isEmpty()) {
      return totalsByRegion;
    }

    Map<String, Object> binds = new Map<String, Object>{
      'atrType' => ATR_TYPE_MONTH,
      'year' => year,
      'month' => month,
      'normalizedKeys' => normalizedKeys
    };

    List<SObject> rows;
    try {
      rows = queryAtrRows(fields, binds);
    } catch (QueryException e) {
      RevenueFieldNames legacyFields = new RevenueFieldNames(atrFields, true);
      if (legacyFields.queryFieldNames().isEmpty()) {
        throw e;
      }
      fields = legacyFields;
      rows = queryAtrRows(fields, binds);
    }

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

  private static List<SObject> queryAtrRows(
    RevenueFieldNames fields,
    Map<String, Object> binds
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
    return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
  }

  private class RevenueFieldNames {
    public final String mokhtabarWalkIn;
    public final String alborgWalkIn;
    public final String borgscanWalkIn;
    public final String mokhtabarCorporate;
    public final String alborgCorporate;
    public final String borgscanCorporate;

    public RevenueFieldNames(Map<String, Schema.SObjectField> atrFields, Boolean legacyOnly) {
      if (legacyOnly) {
        mokhtabarWalkIn = pickLegacyField('AlMokhtabar_Revenue__c');
        alborgWalkIn = pickLegacyField('AlBorg_Revenue__c');
        borgscanWalkIn = pickLegacyField('AlBorgscan_Revenue__c');
        mokhtabarCorporate = pickLegacyField('Corporate_Revenue__c');
        alborgCorporate = pickLegacyField('Corporate_Revenue__c');
        borgscanCorporate = pickLegacyField('Corporate_Revenue__c');
        return;
      }

      mokhtabarWalkIn = VisitPlanMagoService.pickAtrField(
        'AlMokhtabarWalkInRevenue__c',
        'AlMokhtabar_Revenue__c'
      );
      alborgWalkIn = VisitPlanMagoService.pickAtrField(
        'AlBorgWalkInRevenue__c',
        'AlBorg_Revenue__c'
      );
      borgscanWalkIn = VisitPlanMagoService.pickAtrField(
        'AlBorgScanWalkInRevenue__c',
        'AlBorgscan_Revenue__c'
      );
      mokhtabarCorporate = VisitPlanMagoService.pickAtrField(
        'AlMokhtabarCorporateRevenue__c',
        'Corporate_Revenue__c'
      );
      alborgCorporate = VisitPlanMagoService.pickAtrField(
        'AlBorgCorporateRevenue__c',
        'Corporate_Revenue__c'
      );
      borgscanCorporate = VisitPlanMagoService.pickAtrField(
        'AlBorgScanCorporateRevenue__c',
        'Corporate_Revenue__c'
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

    private String pickLegacyField(String fieldName) {
      return VisitPlanMagoService.isAtrFieldQueryable(fieldName) ? fieldName : null;
    }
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
    if (String.isBlank(fieldName)) {
      return false;
    }
    if (!Schema.sObjectType.AccountTargetRevenue__c.fields.getMap().containsKey(fieldName)) {
      return false;
    }
    try {
      Database.query(
        'SELECT Account__r.External_Id_Clean_Region__c, ' +
          fieldName +
          ' FROM AccountTargetRevenue__c LIMIT 0'
      );
      return true;
    } catch (Exception e) {
      return false;
    }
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
