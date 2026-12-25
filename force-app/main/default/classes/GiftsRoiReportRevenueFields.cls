/**
 * AccountTargetRevenue__c field selection for Gifts ROI (company + revenue type).
 */
public with sharing class GiftsRoiReportRevenueFields {
  public static final String TYPE_WALK_IN = 'WALK_IN';
  public static final String TYPE_CORPORATE = 'CORPORATE';
  public static final String TYPE_ALL = 'ALL';

  private static final String FIELD_WALK_IN_ALL = 'Walkin_Revenue__c';
  private static final String FIELD_CORPORATE_ALL = 'Corporate_Revenue__c';
  private static final String FIELD_TOTAL_ALL = 'Total_Revenue_Calculated__c';

  private static final Set<String> ALLOWED_FIELDS = new Set<String>{
    FIELD_WALK_IN_ALL,
    FIELD_CORPORATE_ALL,
    FIELD_TOTAL_ALL,
    'AlMokhtabarWalkInRevenue__c',
    'AlMokhtabarCorporateRevenue__c',
    'AlMokhtabar_Revenue__c',
    'AlBorgWalkInRevenue__c',
    'AlBorgCorporateRevenue__c',
    'AlBorg_Revenue__c',
    'AlBorgScanWalkInRevenue__c',
    'AlBorgScanCorporateRevenue__c',
    'AlBorgscan_Revenue__c'
  };

  public static List<GiftsRoiReportController.FilterOption> buildRevenueTypeOptions() {
    List<GiftsRoiReportController.FilterOption> options =
      new List<GiftsRoiReportController.FilterOption>();
    options.add(opt(TYPE_WALK_IN, 'Walk-in'));
    options.add(opt(TYPE_CORPORATE, 'Corporate'));
    options.add(opt(TYPE_ALL, 'All'));
    return options;
  }

  public static String normalizeRevenueType(String revenueType) {
    if (String.isBlank(revenueType)) {
      return TYPE_ALL;
    }
    String key = revenueType.trim().toUpperCase();
    if (key == 'WALKIN' || key == 'WALK-IN' || key == 'WALK_IN') {
      return TYPE_WALK_IN;
    }
    if (key == 'CORPORATE') {
      return TYPE_CORPORATE;
    }
    if (key == TYPE_ALL || key == 'ALL') {
      return TYPE_ALL;
    }
    throw new AuraHandledException('Unknown revenue type.');
  }

  /**
   * @param company blank = all companies (aggregate IDH columns on ATR).
   */
  public static String resolveFieldApi(String company, String revenueType) {
    String typeKey = normalizeRevenueType(revenueType);
    String companyKey = normalizeCompanyKey(company);

    if (companyKey == 'ALL' || companyKey == 'IDH') {
      if (TYPE_WALK_IN.equals(typeKey)) {
        return FIELD_WALK_IN_ALL;
      }
      if (TYPE_CORPORATE.equals(typeKey)) {
        return FIELD_CORPORATE_ALL;
      }
      return FIELD_TOTAL_ALL;
    }
    if ('AL_MOKHTABAR'.equals(companyKey)) {
      return brandField('AlMokhtabar', typeKey, 'AlMokhtabar_Revenue__c');
    }
    if ('AL_BORG'.equals(companyKey)) {
      return brandField('AlBorg', typeKey, 'AlBorg_Revenue__c');
    }
    if ('AL_BORG_SCAN'.equals(companyKey)) {
      return brandField('AlBorgScan', typeKey, 'AlBorgscan_Revenue__c');
    }
    throw new AuraHandledException('Unsupported company for revenue.');
  }

  private static String brandField(String prefix, String typeKey, String totalField) {
    if (TYPE_WALK_IN.equals(typeKey)) {
      return prefix + 'WalkInRevenue__c';
    }
    if (TYPE_CORPORATE.equals(typeKey)) {
      return prefix + 'CorporateRevenue__c';
    }
    return totalField;
  }

  private static String normalizeCompanyKey(String company) {
    if (String.isBlank(company)) {
      return 'ALL';
    }
    String c = company.trim();
    if (c.equalsIgnoreCase('IDH')) {
      return 'IDH';
    }
    if (c.equalsIgnoreCase('Al Mokhtabar')) {
      return 'AL_MOKHTABAR';
    }
    if (c.equalsIgnoreCase('Al Borg')) {
      return 'AL_BORG';
    }
    if (c.equalsIgnoreCase('Al Borg Scan') || c.equalsIgnoreCase('Al Borgscan')) {
      return 'AL_BORG_SCAN';
    }
    throw new AuraHandledException('Unsupported company: ' + c);
  }

  public static Boolean isAllowedField(String fieldApi) {
    return ALLOWED_FIELDS.contains(fieldApi);
  }

  public static Decimal readAmount(AccountTargetRevenue__c row, String fieldApi) {
    if (row == null || String.isBlank(fieldApi) || !isAllowedField(fieldApi)) {
      return 0;
    }
    Object raw = row.get(fieldApi);
    return raw == null ? 0 : (Decimal) raw;
  }

  private static GiftsRoiReportController.FilterOption opt(String value, String label) {
    GiftsRoiReportController.FilterOption o = new GiftsRoiReportController.FilterOption();
    o.value = value;
    o.label = label;
    return o;
  }
}