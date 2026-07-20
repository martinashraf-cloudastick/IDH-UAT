/**
 * Loads role-based commission salary caps from Commission_Salary_Cap__mdt.
 */
public without sharing class CommissionSalaryCapLookupService {

  @TestVisible
  private static Map<String, Decimal> capMonthsByRole;

  public static Decimal getCapMonths(String role) {
    if (String.isBlank(role)) {
      return null;
    }
    ensureLoaded();
    return capMonthsByRole.get(role);
  }

  public static Decimal getCapAmount(String role, Decimal salary) {
    Decimal months = getCapMonths(role);
    if (months == null || salary == null || salary <= 0) {
      return null;
    }
    return months * salary;
  }

  @TestVisible
  private static void ensureLoaded() {
    if (capMonthsByRole != null && !Test.isRunningTest()) {
      return;
    }
    if (capMonthsByRole == null) {
      capMonthsByRole = new Map<String, Decimal>();
    }
    for (Commission_Salary_Cap__mdt cap : Commission_Salary_Cap__mdt.getAll().values()) {
      if (String.isNotBlank(cap.Role__c) && cap.Cap_Months__c != null) {
        capMonthsByRole.put(cap.Role__c, cap.Cap_Months__c);
      }
    }
  }

  @TestVisible
  static void resetCacheForTest() {
    capMonthsByRole = null;
  }

  @TestVisible
  static void putCapMonthsForTest(String role, Decimal months) {
    ensureLoaded();
    capMonthsByRole.put(role, months);
  }
}