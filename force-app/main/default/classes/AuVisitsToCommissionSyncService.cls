/**
 * Manual sync of Assigned User Visits roster into Assigned User (commission) records.
 */
public with sharing class AuVisitsToCommissionSyncService {

  public class SyncResult {
    @AuraEnabled public Integer visitsProcessed { get; set; }
    @AuraEnabled public Integer commissionInserted { get; set; }
    @AuraEnabled public Integer commissionUpdated { get; set; }
    @AuraEnabled public Integer commissionInactivated { get; set; }
    @AuraEnabled public String message { get; set; }
  }

  public static SyncResult syncActiveVisitsToCommission() {
    return syncActiveVisitsToCommission(null);
  }

  public static SyncResult syncActiveVisitsToCommission(Set<Id> repUserIds) {
    SyncResult result = new SyncResult();
    result.visitsProcessed = 0;
    result.commissionInserted = 0;
    result.commissionUpdated = 0;
    result.commissionInactivated = 0;

    List<Assigned_User_Visits__c> visits;
    if (repUserIds != null && !repUserIds.isEmpty()) {
      visits = [
        SELECT Id, User__c, Account__c, Status__c, Company__c, Source_Assigned_User__c
        FROM Assigned_User_Visits__c
        WHERE
          Status__c = 'Active'
          AND User__c != NULL
          AND Account__c != NULL
          AND User__c IN :repUserIds
        ORDER BY User__c, Account__c
      ];
    } else {
      visits = [
        SELECT Id, User__c, Account__c, Status__c, Company__c, Source_Assigned_User__c
        FROM Assigned_User_Visits__c
        WHERE Status__c = 'Active' AND User__c != NULL AND Account__c != NULL
        ORDER BY User__c, Account__c
      ];
    }

    if (visits.isEmpty()) {
      result.message = 'No active Assigned User Visits records to copy.';
      return result;
    }

    Set<Id> userIds = new Set<Id>();
    Set<String> activeVisitKeys = new Set<String>();
    for (Assigned_User_Visits__c visit : visits) {
      userIds.add(visit.User__c);
      activeVisitKeys.add(visitKey(visit.User__c, visit.Account__c));
    }

    Map<Id, Assigned_User__c> commissionById = new Map<Id, Assigned_User__c>();
    Map<String, Assigned_User__c> commissionByUserAccount = new Map<String, Assigned_User__c>();
    for (Assigned_User__c commission : [
      SELECT Id, User__c, Account__c, Status__c, Company__c, Type__c
      FROM Assigned_User__c
      WHERE User__c IN :userIds
    ]) {
      commissionById.put(commission.Id, commission);
      if (commission.User__c != null && commission.Account__c != null) {
        commissionByUserAccount.put(
          visitKey(commission.User__c, commission.Account__c),
          commission
        );
      }
    }

    Map<Id, String> defaultTypeByUser = new Map<Id, String>();
    List<Assigned_User__c> commissionToInsert = new List<Assigned_User__c>();
    Map<Id, Assigned_User__c> pendingCommissionByVisitId = new Map<Id, Assigned_User__c>();
    Map<Id, Assigned_User__c> commissionUpdatesById = new Map<Id, Assigned_User__c>();
    List<Assigned_User_Visits__c> visitsToLink = new List<Assigned_User_Visits__c>();

    for (Assigned_User_Visits__c visit : visits) {
      result.visitsProcessed++;
      Assigned_User__c commission = resolveCommissionTarget(
        visit,
        commissionById,
        commissionByUserAccount
      );

      if (commission == null) {
        commission = new Assigned_User__c();
        commission.User__c = visit.User__c;
        commission.Account__c = visit.Account__c;
        commission.Type__c = resolveDefaultCommissionType(visit.User__c, defaultTypeByUser);
        applyVisitToCommission(visit, commission);
        commissionToInsert.add(commission);
        pendingCommissionByVisitId.put(visit.Id, commission);
      } else {
        applyVisitToCommission(visit, commission);
        commissionUpdatesById.put(commission.Id, commission);
        if (visit.Source_Assigned_User__c != commission.Id) {
          visitsToLink.add(
            new Assigned_User_Visits__c(
              Id = visit.Id,
              Source_Assigned_User__c = commission.Id
            )
          );
        }
      }
    }

    AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(true);
    try {
      if (!commissionToInsert.isEmpty()) {
        insert commissionToInsert;
        result.commissionInserted = commissionToInsert.size();
        for (Assigned_User_Visits__c visit : visits) {
          Assigned_User__c inserted = pendingCommissionByVisitId.get(visit.Id);
          if (inserted == null || inserted.Id == null) {
            continue;
          }
          commissionById.put(inserted.Id, inserted);
          commissionByUserAccount.put(
            visitKey(inserted.User__c, inserted.Account__c),
            inserted
          );
          if (visit.Source_Assigned_User__c != inserted.Id) {
            visitsToLink.add(
              new Assigned_User_Visits__c(
                Id = visit.Id,
                Source_Assigned_User__c = inserted.Id
              )
            );
          }
        }
      }

      for (Assigned_User__c commission : commissionById.values()) {
        if (
          commission.User__c == null ||
          commission.Account__c == null ||
          !userIds.contains(commission.User__c)
        ) {
          continue;
        }
        String key = visitKey(commission.User__c, commission.Account__c);
        if (!activeVisitKeys.contains(key) && commission.Status__c != 'Inactive') {
          commission.Status__c = 'Inactive';
          commissionUpdatesById.put(commission.Id, commission);
          result.commissionInactivated++;
        }
      }

      if (!commissionUpdatesById.isEmpty()) {
        update commissionUpdatesById.values();
        result.commissionUpdated = commissionUpdatesById.size();
      }
      if (!visitsToLink.isEmpty()) {
        update visitsToLink;
      }
    } finally {
      AssignedUserVisitsSyncService.setBypassCommissionToVisitsSync(false);
    }

    result.message =
      'Copied ' +
      result.visitsProcessed +
      ' visit assignment(s) to commission AU. Inserted ' +
      result.commissionInserted +
      ', updated ' +
      result.commissionUpdated +
      ', inactivated ' +
      result.commissionInactivated +
      '.';
    return result;
  }

  private static Assigned_User__c resolveCommissionTarget(
    Assigned_User_Visits__c visit,
    Map<Id, Assigned_User__c> commissionById,
    Map<String, Assigned_User__c> commissionByUserAccount
  ) {
    if (
      visit.Source_Assigned_User__c != null &&
      commissionById.containsKey(visit.Source_Assigned_User__c)
    ) {
      return commissionById.get(visit.Source_Assigned_User__c);
    }
    return commissionByUserAccount.get(visitKey(visit.User__c, visit.Account__c));
  }

  private static void applyVisitToCommission(
    Assigned_User_Visits__c visit,
    Assigned_User__c commission
  ) {
    commission.User__c = visit.User__c;
    commission.Account__c = visit.Account__c;
    commission.Company__c = visit.Company__c;
    commission.Status__c = String.isBlank(visit.Status__c) ? 'Active' : visit.Status__c;
  }

  private static String resolveDefaultCommissionType(
    Id userId,
    Map<Id, String> defaultTypeByUser
  ) {
    if (defaultTypeByUser.containsKey(userId)) {
      return defaultTypeByUser.get(userId);
    }
    List<Assigned_User__c> existing = [
      SELECT Type__c
      FROM Assigned_User__c
      WHERE User__c = :userId AND Type__c != NULL
      LIMIT 1
    ];
    String typeValue = existing.isEmpty() ? 'Account Manager' : existing[0].Type__c;
    defaultTypeByUser.put(userId, typeValue);
    return typeValue;
  }

  private static String visitKey(Id userId, Id accountId) {
    return String.valueOf(userId) + '|' + String.valueOf(accountId);
  }
}
