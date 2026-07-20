/**
 * Traverses the User ManagerId hierarchy downward (children, grandchildren, …)
 * from a given root user. Used by the pace dashboard to scope team visibility
 * to the running user's own reporting subtree.
 *
 * Runs without sharing so that User records are always readable regardless of
 * the running user's object permissions on User.
 */
public without sharing class EmployeePaceHierarchyService {

  private static final Integer MAX_DEPTH = 20;

  /**
   * Returns the IDs of all active users that transitively report to
   * rootManagerId by following User.ManagerId upward to rootManagerId.
   *
   * Algorithm: BFS level-by-level — one SOQL per depth level.
   *   frontier starts as {rootManagerId}
   *   each iteration queries: SELECT Id FROM User WHERE ManagerId IN :frontier
   *   collected IDs become the next frontier
   *
   * Cycle-safe: users already collected are never re-queried or re-added.
   * rootManagerId is NOT included in the returned set.
   * Stops early when no new reports are found at a given level.
   */
  public static Set<Id> getDescendantUserIds(Id rootManagerId) {
    Set<Id> descendants = new Set<Id>();
    if (rootManagerId == null) {
      return descendants;
    }

    Set<Id> frontier = new Set<Id>{ rootManagerId };
    Integer depth = 0;

    while (!frontier.isEmpty() && depth < MAX_DEPTH) {
      List<User> directReports = [
        SELECT Id
        FROM User
        WHERE ManagerId IN :frontier AND IsActive = TRUE
      ];

      if (directReports.isEmpty()) {
        break;
      }

      Set<Id> next = new Set<Id>();
      for (User u : directReports) {
        if (u.Id == rootManagerId || descendants.contains(u.Id)) {
          continue;
        }
        descendants.add(u.Id);
        next.add(u.Id);
      }
      frontier = next;
      depth++;
    }
    return descendants;
  }

  /**
   * Returns true when userId has at least one active direct report,
   * i.e. at least one active User whose ManagerId equals userId.
   */
  public static Boolean hasDirectReports(Id userId) {
    if (userId == null) {
      return false;
    }
    return [
      SELECT COUNT()
      FROM User
      WHERE ManagerId = :userId AND IsActive = TRUE
    ] > 0;
  }
}