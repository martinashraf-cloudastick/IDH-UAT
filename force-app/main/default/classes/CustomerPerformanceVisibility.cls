/**
 * Which accounts the current user may see in the Customer Performance report.
 *
 *  - Full access: profiles listed in the Customer_Performance_Full_Access_Profiles custom label
 *    (semicolon separated; by default Chief Operations & Sales Officer, Commercial Director,
 *    Commercial Planning, System Administrator) see every account.
 *  - Everyone else follows the access already set up in the org:
 *      1. accounts shared with them (Assigned User shares, role hierarchy, ownership), read
 *         with sharing so Salesforce decides; and
 *      2. accounts whose Category__c is mapped to their role in Director_Category_Mapping__c.
 *
 * The report queries run without sharing (they aggregate ATR across accounts), so every query
 * adds clause() to apply this scope.
 */
public without sharing class CustomerPerformanceVisibility {
  /** Safety cap on the shared-account read (Account has ~14k rows in total). */
  private static final Integer SHARED_ACCOUNT_CAP = 40000;

  @TestVisible
  private static Set<String> fullAccessProfilesOverride;

  /** When set in tests, skips profile / sharing discovery (prod OWD can be wider than UAT). */
  @TestVisible
  private static Scope scopeOverride;

  public class Scope {
    public Boolean full = false;
    public Set<Id> accountIds = new Set<Id>();
    public Set<String> categories = new Set<String>();

    /**
     * SOQL condition limiting rows to visible accounts; null when the user sees everything.
     * idField is the account Id path (Account__c, Id, ...), categoryField the Category__c path.
     * Uses the binds visAccountIds / visCategories (see addBinds).
     */
    public String clause(String idField, String categoryField) {
      if (full) {
        return null;
      }
      String c = idField + ' IN :visAccountIds';
      if (!categories.isEmpty()) {
        c += ' OR ' + categoryField + ' IN :visCategories';
      }
      return '(' + c + ')';
    }

    public void addBinds(Map<String, Object> binds) {
      if (full) {
        return;
      }
      binds.put('visAccountIds', accountIds);
      if (!categories.isEmpty()) {
        binds.put('visCategories', categories);
      }
    }

    public Boolean allows(Id accountId, String category) {
      return full || accountIds.contains(accountId) || (category != null && categories.contains(category));
    }
  }

  private static Scope cached;
  private static Id cachedUserId;

  public static Scope forCurrentUser() {
    if (scopeOverride != null) {
      return scopeOverride;
    }
    if (cached != null && cachedUserId == UserInfo.getUserId()) {
      return cached;
    }
    cachedUserId = UserInfo.getUserId();
    Scope scope = new Scope();
    User me = [SELECT Profile.Name, UserRole.DeveloperName FROM User WHERE Id = :UserInfo.getUserId()];
    if (me.Profile != null && fullAccessProfiles().contains(me.Profile.Name.trim().toLowerCase())) {
      scope.full = true;
      cached = scope;
      return scope;
    }
    scope.accountIds = new SharedAccounts().load();
    if (me.UserRole != null) {
      for (Director_Category_Mapping__c m : [
        SELECT Category__c
        FROM Director_Category_Mapping__c
        WHERE Active__c = true AND Director_Role__c = :me.UserRole.DeveloperName AND Category__c != NULL
      ]) {
        scope.categories.add(m.Category__c);
      }
    }
    cached = scope;
    return scope;
  }

  public static Set<String> fullAccessProfiles() {
    Set<String> out = new Set<String>();
    if (fullAccessProfilesOverride != null) {
      for (String p : fullAccessProfilesOverride) {
        out.add(p.trim().toLowerCase());
      }
      return out;
    }
    for (String part : System.Label.Customer_Performance_Full_Access_Profiles.split(';')) {
      if (String.isNotBlank(part)) {
        out.add(part.trim().toLowerCase());
      }
    }
    return out;
  }

  /** Reads Account with sharing, so the org's sharing rules and role hierarchy decide. */
  private with sharing class SharedAccounts {
    Set<Id> load() {
      return new Map<Id, Account>([SELECT Id FROM Account LIMIT :SHARED_ACCOUNT_CAP]).keySet();
    }
  }
}