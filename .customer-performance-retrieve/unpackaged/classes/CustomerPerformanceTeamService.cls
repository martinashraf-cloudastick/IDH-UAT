/**
 * AM / PM team resolution for the Customer Performance report.
 *
 * Reps come from monthly AUTR in the selected period. Each rep sits on the AM side
 * (corporate: AM-* / B2B segment) or the PM side (walk-in: PM-Lab, Borg Scan, *&Scan).
 * Managers are found by climbing AM_Manager__c (AM side) or PM_Manager__c (PM side),
 * falling back to ManagerId, the same chain AssignedUserHelperclass uses for sharing.
 * Picking a person in the AM/PM filter selects them plus every rep under them.
 *
 * Runs without sharing: User and AUTR rows must be readable for the whole team;
 * access to the report itself is gated by CustomerPerformanceController.
 */
public without sharing class CustomerPerformanceTeamService {
  public static final String SIDE_AM = 'AM';
  public static final String SIDE_PM = 'PM';
  public static final String AU_TERRITORY_MANAGER = 'Territory Manager';
  public static final String AU_ACCOUNT_MANAGER = 'Account Manager';

  private static final Integer MAX_DEPTH = 6;
  private static final Integer AUTR_ROW_CAP = 50000;

  public class Assignment {
    public Id accountId;
    public Id userId;
    public String auType;
  }

  public class TeamIndex {
    /** side -> person -> reps at or under that person (includes the person when they are a rep). */
    public Map<String, Map<Id, Set<Id>>> repsUnderBySide = new Map<String, Map<Id, Set<Id>>>{
      SIDE_AM => new Map<Id, Set<Id>>(),
      SIDE_PM => new Map<Id, Set<Id>>()
    };
    public Map<String, Set<Id>> repsBySide = new Map<String, Set<Id>>{
      SIDE_AM => new Set<Id>(),
      SIDE_PM => new Set<Id>()
    };
    public Map<Id, User> users = new Map<Id, User>();
  }

  /**
   * Monthly AUTR assignments (account, user, AU type) for the given Year__c/Month__c clause,
   * limited to accounts the current user may see in the report.
   */
  public static List<Assignment> loadAssignments(String periodClause, CustomerPerformanceVisibility.Scope vis) {
    List<Assignment> out = new List<Assignment>();
    if (String.isBlank(periodClause)) {
      return out;
    }
    String soql =
      'SELECT Assigned_User__r.Account__c, Assigned_User__r.Account__r.Category__c, ' +
      'Assigned_User__r.User__c, Assigned_User__r.Type__c ' +
      'FROM AssignedUserTargetRevenue__c ' +
      'WHERE Type__c = \'Month\' ' +
      'AND Assigned_User__r.Account__c != NULL ' +
      'AND Assigned_User__r.User__c != NULL ' +
      'AND (' + periodClause + ') ' +
      'LIMIT ' + AUTR_ROW_CAP;
    for (AssignedUserTargetRevenue__c autr : Database.query(soql)) {
      if (vis != null && !vis.allows(
        autr.Assigned_User__r.Account__c,
        autr.Assigned_User__r.Account__r == null ? null : autr.Assigned_User__r.Account__r.Category__c
      )) {
        continue;
      }
      Assignment a = new Assignment();
      a.accountId = autr.Assigned_User__r.Account__c;
      a.userId = autr.Assigned_User__r.User__c;
      a.auType = autr.Assigned_User__r.Type__c;
      out.add(a);
    }
    return out;
  }

  public static TeamIndex buildIndex(List<Assignment> assignments) {
    TeamIndex index = new TeamIndex();
    Map<Id, String> auTypeByUser = new Map<Id, String>();
    for (Assignment a : assignments) {
      String existing = auTypeByUser.get(a.userId);
      if (existing == null || (!isRepType(existing) && isRepType(a.auType))) {
        auTypeByUser.put(a.userId, a.auType);
      }
    }
    if (auTypeByUser.isEmpty()) {
      return index;
    }

    index.users = loadUsersWithManagers(auTypeByUser.keySet());

    for (Id repId : auTypeByUser.keySet()) {
      String side = sideOf(index.users.get(repId), auTypeByUser.get(repId));
      if (side == null) {
        continue;
      }
      index.repsBySide.get(side).add(repId);
      Map<Id, Set<Id>> repsUnder = index.repsUnderBySide.get(side);
      Set<Id> visited = new Set<Id>();
      Id current = repId;
      for (Integer depth = 0; depth <= MAX_DEPTH && current != null; depth++) {
        if (visited.contains(current)) {
          break;
        }
        visited.add(current);
        if (!repsUnder.containsKey(current)) {
          repsUnder.put(current, new Set<Id>());
        }
        repsUnder.get(current).add(repId);
        current = managerOf(index.users.get(current), side);
      }
    }
    return index;
  }

  /** The person plus every rep under them on the given side; empty set when the person is unknown. */
  public static Set<Id> resolveTeam(TeamIndex index, String side, Id personId) {
    if (personId == null) {
      return null;
    }
    Set<Id> reps = index.repsUnderBySide.get(side).get(personId);
    Set<Id> team = reps == null ? new Set<Id>() : new Set<Id>(reps);
    team.add(personId);
    return team;
  }

  public static List<CustomerPerformanceController.FilterOption> buildOptions(TeamIndex index, String side) {
    Map<Id, Set<Id>> repsUnder = index.repsUnderBySide.get(side);
    Set<Id> reps = index.repsBySide.get(side);
    List<OptionSortable> sortable = new List<OptionSortable>();
    for (Id personId : repsUnder.keySet()) {
      User u = index.users.get(personId);
      if (u == null) {
        continue;
      }
      Set<Id> under = repsUnder.get(personId);
      Integer teamSize = under.size();
      Boolean isRep = reps.contains(personId);
      CustomerPerformanceController.FilterOption opt = new CustomerPerformanceController.FilterOption();
      opt.value = personId;
      opt.label = u.Name;
      if (isRep && teamSize == 1) {
        opt.subLabel = 'Rep';
      } else {
        Integer others = isRep ? teamSize - 1 : teamSize;
        opt.subLabel = 'Manager · ' + others + (others == 1 ? ' rep' : ' reps');
      }
      if (!u.IsActive) {
        opt.subLabel += ' · inactive';
      }
      sortable.add(new OptionSortable(opt));
    }
    sortable.sort();
    List<CustomerPerformanceController.FilterOption> out = new List<CustomerPerformanceController.FilterOption>();
    for (OptionSortable s : sortable) {
      out.add(s.option);
    }
    return out;
  }

  public static String userName(TeamIndex index, Id userId) {
    User u = userId == null ? null : index.users.get(userId);
    return u == null ? null : u.Name;
  }

  @TestVisible
  private static String sideOf(User u, String auType) {
    String segment = u == null ? null : u.BusinessSegment__c;
    if (String.isNotBlank(segment)) {
      if (segment == 'B2B' || segment.startsWith('AM')) {
        return SIDE_AM;
      }
      return SIDE_PM;
    }
    if (auType == AU_ACCOUNT_MANAGER) {
      return SIDE_AM;
    }
    if (auType == AU_TERRITORY_MANAGER) {
      return SIDE_PM;
    }
    return null;
  }

  private static Boolean isRepType(String auType) {
    return auType == AU_ACCOUNT_MANAGER || auType == AU_TERRITORY_MANAGER;
  }

  private static Id managerOf(User u, String side) {
    if (u == null) {
      return null;
    }
    Id sideManager = side == SIDE_AM ? u.AM_Manager__c : u.PM_Manager__c;
    return sideManager != null ? sideManager : u.ManagerId;
  }

  /** Loads the seed users and their AM/PM/line managers level by level (one query per level). */
  private static Map<Id, User> loadUsersWithManagers(Set<Id> seedIds) {
    Map<Id, User> users = new Map<Id, User>();
    Set<Id> toLoad = new Set<Id>(seedIds);
    for (Integer depth = 0; depth <= MAX_DEPTH && !toLoad.isEmpty(); depth++) {
      Set<Id> next = new Set<Id>();
      for (User u : [
        SELECT Id, Name, IsActive, BusinessSegment__c, AM_Manager__c, PM_Manager__c, ManagerId
        FROM User
        WHERE Id IN :toLoad
      ]) {
        users.put(u.Id, u);
        for (Id managerId : new List<Id>{ u.AM_Manager__c, u.PM_Manager__c, u.ManagerId }) {
          if (managerId != null && !users.containsKey(managerId) && !toLoad.contains(managerId)) {
            next.add(managerId);
          }
        }
      }
      toLoad = next;
    }
    return users;
  }

  private class OptionSortable implements Comparable {
    CustomerPerformanceController.FilterOption option;
    OptionSortable(CustomerPerformanceController.FilterOption option) {
      this.option = option;
    }
    public Integer compareTo(Object other) {
      String a = option.label == null ? '' : option.label.toLowerCase();
      String b = ((OptionSortable) other).option.label;
      b = b == null ? '' : b.toLowerCase();
      return a.compareTo(b);
    }
  }
}