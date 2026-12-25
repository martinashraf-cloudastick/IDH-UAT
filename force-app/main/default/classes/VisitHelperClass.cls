public without sharing class VisitHelperClass {

    private static final Set<String> GEOFENCE_BYPASS_ASSIGNED_TYPES = new Set<String>{
        'Account Manager',
        'Head Client Relationship'
    };
    @TestVisible
    private static final String NL_LABEL_ALL_IDH = 'ALL IDH Companies';

    public static void matchNewslettersToVisits(List<Visit__c> visits) {
        if (visits == null || visits.isEmpty()) {
            return;
        }

        Set<Id> visitIds = new Set<Id>();
        for (Visit__c v : visits) {
            if (v != null && v.Id != null) {
                visitIds.add(v.Id);
            }
        }
        if (visitIds.isEmpty()) {
            return;
        }

        pruneVisitNewslettersOutsideRepCompany(visitIds);

        List<Visit__c> visitData = [
            SELECT
                Id,
                Account__c,
                Assigned_To__c,
                Assigned_To__r.Company__c,
                Account__r.Class__c,
                Account__r.Speciality__c,
                Account__r.Category__c,
                Visit_Date__c
            FROM Visit__c
            WHERE Id IN :visitIds AND Account__c != NULL
        ];
        if (visitData.isEmpty()) {
            return;
        }

        Map<Id, Newsletter__c> newsletters = new Map<Id, Newsletter__c>([
            SELECT
                Id,
                Name,
                Category__c,
                Start_Date__c,
                End_Date__c,
                Class__c,
                Label_for_Certain_IDH_Company__c,
                (SELECT Speciality__c FROM Newsletter_Specialties__r)
            FROM Newsletter__c
            WHERE Published__c = TRUE
        ]);

        Set<String> existingVisitNewsletterKeys = new Set<String>();
        for (Visit_Newsletter__c existing : [
            SELECT Visit__c, Newsletter__c
            FROM Visit_Newsletter__c
            WHERE Visit__c IN :visitIds
        ]) {
            existingVisitNewsletterKeys.add(
                visitNewsletterPairKey(existing.Visit__c, existing.Newsletter__c)
            );
        }

        List<Visit_Newsletter__c> visitNewsletterRecords = new List<Visit_Newsletter__c>();

        for (Visit__c visit : visitData) {
            String category = visit.Account__r.Category__c;
            String specialty = visit.Account__r.Speciality__c;
            String accClass = visit.Account__r.Class__c;
            DateTime visitDateTime = visit.Visit_Date__c;
            String repCompany = visit.Assigned_To__r != null
                ? visit.Assigned_To__r.Company__c
                : null;

            Set<Id> matchedNewsletters = new Set<Id>();

            for (Newsletter__c newsletter : newsletters.values()) {
                if (!newsletterVisibleToRepCompany(newsletter.Label_for_Certain_IDH_Company__c, repCompany)) {
                    continue;
                }

                Boolean isMatch = true;

                if ((newsletter.Category__c != null && category != null) ||
                    (newsletter.Category__c == null && category == null)) {
                    if (newsletter.Category__c != null) {
                        List<String> nlCategoryList = newsletter.Category__c.split(';');
                        if (!nlCategoryList.contains(category)) {
                            isMatch = false;
                        }
                    }
                } else {
                    isMatch = false;
                }

                if (isMatch) {
                    Boolean hasSpecialty = !newsletter.Newsletter_Specialties__r.isEmpty();

                    if ((hasSpecialty && specialty != null) ||
                        (!hasSpecialty && specialty == null)) {
                        if (hasSpecialty) {
                            Boolean hasSpecialtyMatch = false;
                            for (Newsletter_Specialty__c ns : newsletter.Newsletter_Specialties__r) {
                                if (ns.Speciality__c == specialty) {
                                    hasSpecialtyMatch = true;
                                    break;
                                }
                            }
                            if (!hasSpecialtyMatch) {
                                isMatch = false;
                            }
                        }
                    } else {
                        isMatch = false;
                    }
                }

                if (isMatch) {
                    if ((newsletter.Class__c != null && accClass != null) ||
                        (newsletter.Class__c == null && accClass == null)) {
                        if (newsletter.Class__c != null) {
                            List<String> nlClassList = newsletter.Class__c.split(';');
                            if (!nlClassList.contains(accClass)) {
                                isMatch = false;
                            }
                        }
                    } else {
                        isMatch = false;
                    }
                }

                if (isMatch && newsletter.Start_Date__c != null && newsletter.End_Date__c != null) {
                    if (visitDateTime == null ||
                        visitDateTime < newsletter.Start_Date__c ||
                        visitDateTime > newsletter.End_Date__c) {
                        isMatch = false;
                    }
                }

                if (isMatch) {
                    matchedNewsletters.add(newsletter.Id);
                }
            }

            for (Id newsletterId : matchedNewsletters) {
                String pairKey = visitNewsletterPairKey(visit.Id, newsletterId);
                if (existingVisitNewsletterKeys.contains(pairKey)) {
                    continue;
                }
                visitNewsletterRecords.add(
                    new Visit_Newsletter__c(
                        Visit__c = visit.Id,
                        Newsletter__c = newsletterId,
                        Name = newsletters.get(newsletterId).Name
                    )
                );
                existingVisitNewsletterKeys.add(pairKey);
            }
        }

        if (!visitNewsletterRecords.isEmpty()) {
            try {
                insert visitNewsletterRecords;
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'matchNewslettersToVisits insert failed: ' + e.getMessage());
            }
        }
    }

    /**
     * Removes visit newsletter links that are not visible to the assigned rep's company.
     */
    public static void pruneVisitNewslettersOutsideRepCompany(Set<Id> visitIds) {
        if (visitIds == null || visitIds.isEmpty()) {
            return;
        }
        List<Visit_Newsletter__c> toDelete = new List<Visit_Newsletter__c>();
        for (Visit_Newsletter__c row : [
            SELECT
                Id,
                Newsletter__r.Label_for_Certain_IDH_Company__c,
                Visit__r.Assigned_To__r.Company__c
            FROM Visit_Newsletter__c
            WHERE Visit__c IN :visitIds
        ]) {
            if (
                !newsletterVisibleToRepCompany(
                    row.Newsletter__r.Label_for_Certain_IDH_Company__c,
                    row.Visit__r.Assigned_To__r.Company__c
                )
            ) {
                toDelete.add(row);
            }
        }
        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
    }

    @TestVisible
    public static Boolean newsletterVisibleToRepCompany(
        String newsletterCompanyLabels,
        String repCompany
    ) {
        if (String.isBlank(newsletterCompanyLabels)) {
            return true;
        }
        if (repCompany == 'IDH') {
            return true;
        }
        List<String> labels = newsletterCompanyLabels.split(';');
        for (String raw : labels) {
            String label = canonicalNewsletterCompanyLabel(raw);
            if (label == NL_LABEL_ALL_IDH) {
                return true;
            }
        }
        if (String.isBlank(repCompany)) {
            return false;
        }
        Set<String> allowed = newsletterCompanyLabelsForRep(repCompany);
        for (String raw : labels) {
            String label = canonicalNewsletterCompanyLabel(raw);
            if (label != null && allowed.contains(label)) {
                return true;
            }
        }
        return false;
    }

    /** Maps prod newsletter labels to picklist API values used in company rules. */
    private static String canonicalNewsletterCompanyLabel(String raw) {
        if (raw == null) {
            return null;
        }
        String label = raw.trim();
        if (label == 'Al Mokhtabar') {
            return 'AlMokhtaber';
        }
        if (label == 'Al Borg') {
            return 'Borg';
        }
        return label;
    }

    private static Set<String> newsletterCompanyLabelsForRep(String repCompany) {
        Set<String> labels = new Set<String>();
        if (repCompany == 'Al Mokhtabar') {
            labels.add('AlMokhtaber');
        } else if (repCompany == 'Al Borg') {
            labels.add('Borg');
        } else if (repCompany == 'Borgscan' || repCompany == 'Al Borgscan') {
            labels.add('BorgSvcan');
        }
        return labels;
    }

    private static String visitNewsletterPairKey(Id visitId, Id newsletterId) {
        return String.valueOf(visitId) + '|' + String.valueOf(newsletterId);
    }
    
    public static void deleteManualVisitShares(List<Visit__c> visits) {
        Set<Id> visitIds = new Set<Id>();
        for (Visit__c v : visits) visitIds.add(v.Id);
        if (visitIds.isEmpty()) return;
        
        List<Visit__Share> sharesToDelete = [
            SELECT Id
            FROM Visit__Share
            WHERE ParentId IN :visitIds
            AND RowCause = :Schema.Visit__Share.RowCause.Manual
        ];
        if (!sharesToDelete.isEmpty()) Database.delete(sharesToDelete, false);
    }
    
    public static void giveVisitAccess(List<Visit__c> visits) {
        giveVisitAccess(visits, null);
    }
    
    public static void giveVisitAccess(List<Visit__c> visits, Map<Id, Visit__c> oldMap) {
        if (visits == null || visits.isEmpty()) return;
        
        // Collect owners (for update, only changed ownership rows)
        Set<Id> ownerIds = new Set<Id>();
        List<Visit__c> work = new List<Visit__c>();
        for (Visit__c v : visits) {
            Visit__c prior = oldMap != null ? oldMap.get(v.Id) : null;
            if (prior == null || v.OwnerId != prior.OwnerId) {
                ownerIds.add(v.OwnerId);
                work.add(v);
            }
        }
        if (ownerIds.isEmpty()) return;
        
        // 1. Walk manager chain
        Map<Id, User> allUsersMap = AssignedUserHelperclass.fetchManagerChainUsers(ownerIds);
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : allUsersMap.values()) {
            if (u.IsActive == true) activeUserIds.add(u.Id);
        }
        
        // 2. Manager Groups
        Map<Id, Id> userToManagerGroupIdMap = new Map<Id, Id>();
        if (!allUsersMap.isEmpty()) {
            for (Group g : [
                SELECT Id, RelatedId
                FROM Group
                WHERE Type = 'Manager' AND RelatedId IN :allUsersMap.keySet()
            ]) {
                userToManagerGroupIdMap.put(g.RelatedId, g.Id);
            }
        }
        
        // 3. Build shares
        Map<String, Visit__Share> byKey = new Map<String, Visit__Share>();
        for (Visit__c v : work) {
            User owner = allUsersMap.get(v.OwnerId);
            if (owner == null) continue;
            
            String accountType = (v.Account__r != null) ? v.Account__r.AccountType__c : null;
            
            Set<Id> granteeIds = new Set<Id>();
            granteeIds.add(owner.Id);
            AssignedUserHelperclass.collectManagerGroupGrantees(owner.Id, accountType, allUsersMap, userToManagerGroupIdMap, granteeIds);
            
            // Filter: active users and groups only
            Set<Id> filteredGrantees = new Set<Id>();
            for (Id gId : granteeIds) {
                String prefix = String.valueOf(gId).substring(0, 3);
                if (prefix == '005') {
                    if (activeUserIds.contains(gId)) filteredGrantees.add(gId);
                } else if (prefix == '00G') {
                    filteredGrantees.add(gId);
                }
            }
            // ...existing code...
            for (Id granteeId : filteredGrantees) {
                String key = v.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    byKey.put(key, createVisitShare(v.Id, granteeId));
                }
            }
        }
        // ...existing code...
        // 4. Bulk insert
        if (!byKey.isEmpty()) {
            Database.SaveResult[] results = Database.insert(byKey.values(), false);
            for (Database.SaveResult sr : results) {
                if (!sr.isSuccess()) {
                    for (Database.Error err : sr.getErrors()) {
                        // ...existing code...
                    }
                }
            }
        }
    }

    /**
     * Visit assignment sharing uses Assigned_User_Visits__c (AU-for Visits), not commission AU.
     * Managers on the roster get manual Visit shares; reps rely on visit ownership.
     */
    public static void giveVisitAccessFromAssignedUserVisits(List<Assigned_User_Visits__c> rows) {
        if (rows == null || rows.isEmpty()) {
            return;
        }

        List<Assigned_User_Visits__c> work = rows;
        if (Trigger.isExecuting && Trigger.isUpdate && Trigger.oldMap != null) {
            List<Assigned_User_Visits__c> filtered = new List<Assigned_User_Visits__c>();
            for (Assigned_User_Visits__c auv : rows) {
                Assigned_User_Visits__c old = (Assigned_User_Visits__c) Trigger.oldMap.get(auv.Id);
                if (old == null) {
                    continue;
                }
                if (auv.User__c != old.User__c
                    || auv.Account__c != old.Account__c
                    || auv.Status__c != old.Status__c) {
                    filtered.add(auv);
                }
            }
            if (filtered.isEmpty()) {
                return;
            }
            work = filtered;
        }

        Set<Id> accountIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : work) {
            if (auv.Account__c != null) {
                accountIds.add(auv.Account__c);
            }
        }
        giveVisitAccessFromAccounts(accountIds);
    }

    @TestVisible
    private static final Integer VISIT_ASSIGNMENT_SHARE_PAGE_SIZE = 40;

  /** Bulk jobs only: recalculate sharing on recent visits (full history otherwise). */
  @TestVisible
  private static final Integer BULK_VISIT_SHARING_LOOKBACK_DAYS = 30;

  public static Boolean limitVisitSharingToBulkLookback() {
    return System.isBatch() || System.isQueueable();
  }

  public static DateTime bulkVisitSharingLookbackStart() {
    Date startDay = Date.today().addDays(-1 * BULK_VISIT_SHARING_LOOKBACK_DAYS);
    return DateTime.newInstance(startDay, Time.newInstance(0, 0, 0, 0));
  }

    public static void scheduleAssignmentSharingForAutoPlannedVisits(List<Visit__c> visits) {
        if (visits == null || visits.isEmpty()) {
            return;
        }
        List<Id> accountIds = new List<Id>();
        Set<Id> seen = new Set<Id>();
        for (Visit__c v : visits) {
            if (
                v == null ||
                v.Visit_Type__c != 'Planned (Automatically)' ||
                v.Account__c == null
            ) {
                continue;
            }
            if (seen.add(v.Account__c)) {
                accountIds.add(v.Account__c);
            }
        }
        if (accountIds.isEmpty()) {
            return;
        }
        // Apex allows only one child queueable per queueable transaction; defer sharing
        // until plan materialization completes (VisitPlanApprovalVisitQueueable).
        if (System.isQueueable()) {
            return;
        }
        enqueueAssignmentSharingForAccountIds(new Set<Id>(accountIds));
    }

    public static void scheduleAssignmentSharingForAutoPlannedVisitAccounts(Set<Id> accountIds) {
        enqueueAssignmentSharingForAccountIds(accountIds);
    }

    public static void enqueueAssignmentSharingForAccountIds(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        if (Test.isRunningTest() || Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return;
        }
        List<Id> ordered = new List<Id>(accountIds);
        Id first = ordered[0];
        List<Id> pending = new List<Id>();
        for (Integer i = 1; i < ordered.size(); i++) {
            pending.add(ordered[i]);
        }
        System.enqueueJob(new VisitAssignmentShareQueueable(first, null, pending));
    }

    public static void giveVisitAccessFromAccounts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        List<Id> ordered = new List<Id>(accountIds);
        for (Integer i = 0; i < ordered.size(); i++) {
            Id accountId = ordered[i];
            Id resumeCursor = giveVisitAccessForAccount(accountId, null);
            if (resumeCursor == null) {
                continue;
            }
            List<Id> pending = new List<Id>();
            for (Integer j = i + 1; j < ordered.size(); j++) {
                pending.add(ordered[j]);
            }
            if (!Test.isRunningTest() && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
                System.enqueueJob(
                    new VisitAssignmentShareQueueable(accountId, resumeCursor, pending)
                );
            }
            return;
        }
    }

    /**
     * Rebuilds assignment-based visit shares for one account, paging visits to stay under DML limits.
     * @param afterVisitId When set, only visits with Id greater than this value are processed (resume).
     * @return Resume visit Id when stopped early for DML/queueable limits; null when this account is done.
     */
    public static Id giveVisitAccessForAccount(Id accountId, Id afterVisitId) {
        if (accountId == null) {
            return null;
        }

        List<Assigned_User_Visits__c> assignments = [
            SELECT User__c, Account__c, Account__r.AccountType__c
            FROM Assigned_User_Visits__c
            WHERE Account__c = :accountId
            AND Status__c = 'Active'
            AND User__c != NULL
            AND User__r.IsActive = TRUE
        ];
        if (assignments.isEmpty()) {
            return null;
        }

        Set<Id> assignedUserIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : assignments) {
            assignedUserIds.add(auv.User__c);
        }
        Map<Id, User> allUsersMap = AssignedUserHelperclass.fetchManagerChainUsers(
            assignedUserIds
        );
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : allUsersMap.values()) {
            if (u.IsActive == true) {
                activeUserIds.add(u.Id);
            }
        }
        Map<Id, Id> userToManagerGroupIdMap = new Map<Id, Id>();
        if (!allUsersMap.isEmpty()) {
            for (Group g : [
                SELECT Id, RelatedId
                FROM Group
                WHERE Type = 'Manager' AND RelatedId IN :allUsersMap.keySet()
            ]) {
                userToManagerGroupIdMap.put(g.RelatedId, g.Id);
            }
        }

        Id cursor = afterVisitId;
        Boolean useLookback = limitVisitSharingToBulkLookback();
        DateTime lookbackStart = useLookback ? bulkVisitSharingLookbackStart() : null;
        while (true) {
            List<Visit__c> page;
            if (cursor == null) {
                if (useLookback) {
                    page = [
                        SELECT Id, Account__c
                        FROM Visit__c
                        WHERE Account__c = :accountId
                        AND Visit_Date__c >= :lookbackStart
                        ORDER BY Id
                        LIMIT :VISIT_ASSIGNMENT_SHARE_PAGE_SIZE
                    ];
                } else {
                    page = [
                        SELECT Id, Account__c
                        FROM Visit__c
                        WHERE Account__c = :accountId
                        ORDER BY Id
                        LIMIT :VISIT_ASSIGNMENT_SHARE_PAGE_SIZE
                    ];
                }
            } else if (useLookback) {
                page = [
                    SELECT Id, Account__c
                    FROM Visit__c
                    WHERE Account__c = :accountId
                    AND Visit_Date__c >= :lookbackStart
                    AND Id > :cursor
                    ORDER BY Id
                    LIMIT :VISIT_ASSIGNMENT_SHARE_PAGE_SIZE
                ];
            } else {
                page = [
                    SELECT Id, Account__c
                    FROM Visit__c
                    WHERE Account__c = :accountId
                    AND Id > :cursor
                    ORDER BY Id
                    LIMIT :VISIT_ASSIGNMENT_SHARE_PAGE_SIZE
                ];
            }
            if (page.isEmpty()) {
                return null;
            }

            Map<String, Visit__Share> byKey = new Map<String, Visit__Share>();
            for (Assigned_User_Visits__c auv : assignments) {
                User assignedUser = allUsersMap.get(auv.User__c);
                if (assignedUser == null) {
                    continue;
                }
                String accountType = (auv.Account__r != null)
                    ? auv.Account__r.AccountType__c
                    : null;
                Set<Id> granteeIds = new Set<Id>();
                AssignedUserHelperclass.collectManagerGroupGrantees(
                    assignedUser.Id,
                    accountType,
                    allUsersMap,
                    userToManagerGroupIdMap,
                    granteeIds
                );
                Set<Id> filteredGrantees = AssignedUserHelperclass.filterActiveGrantees(
                    granteeIds,
                    activeUserIds
                );
                filteredGrantees.remove(auv.User__c);
                for (Visit__c v : page) {
                    for (Id granteeId : filteredGrantees) {
                        String key = v.Id + ':' + granteeId;
                        if (!byKey.containsKey(key)) {
                            byKey.put(key, createVisitShare(v.Id, granteeId));
                        }
                    }
                }
            }

            Integer dmlBudget = Limits.getLimitDmlRows() - Limits.getDmlRows() - 50;
            Integer shareCount = byKey.size();
            if (shareCount > dmlBudget) {
                return cursor;
            }
            if (!byKey.isEmpty()) {
                Database.insert(byKey.values(), false);
            }

            cursor = page[page.size() - 1].Id;
            if (page.size() < VISIT_ASSIGNMENT_SHARE_PAGE_SIZE) {
                return null;
            }
        }
        return null;
    }

    public static void giveGeofenceBypassManagerVisitAccess(List<Visit__c> visits, Map<Id, Visit__c> oldMap) {
        if (visits == null || visits.isEmpty()) return;

        List<Visit__c> work = new List<Visit__c>();
        Set<Id> accountIds = new Set<Id>();
        for (Visit__c v : visits) {
            if (v.Account__c == null) continue;
            Visit__c prior = oldMap != null ? oldMap.get(v.Id) : null;
            if (prior == null || v.Account__c != prior.Account__c) {
                work.add(v);
                accountIds.add(v.Account__c);
            }
        }
        if (work.isEmpty()) return;

        Map<Id, Set<Id>> accountToUserIds = new Map<Id, Set<Id>>();
        for (Assigned_User__c au : [
            SELECT Account__c, User__c
            FROM Assigned_User__c
            WHERE Account__c IN :accountIds
            AND Type__c IN :GEOFENCE_BYPASS_ASSIGNED_TYPES
            AND Status__c = 'Active'
            AND User__c != null
        ]) {
            Set<Id> userIds = accountToUserIds.get(au.Account__c);
            if (userIds == null) {
                userIds = new Set<Id>();
                accountToUserIds.put(au.Account__c, userIds);
            }
            userIds.add(au.User__c);
        }

        Map<String, Visit__Share> byKey = new Map<String, Visit__Share>();
        for (Visit__c v : work) {
            Set<Id> grantees = accountToUserIds.get(v.Account__c);
            if (grantees == null) continue;
            for (Id granteeId : grantees) {
                String key = v.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    byKey.put(key, createVisitShare(v.Id, granteeId));
                }
            }
        }
        if (!byKey.isEmpty()) {
            Database.insert(byKey.values(), false);
        }
    }

    private static Visit__Share createVisitShare(Id visitId, Id userOrGroupId) {
        return new Visit__Share(
            ParentId = visitId,
        UserOrGroupId = userOrGroupId,
        AccessLevel = 'Edit',
        RowCause = Schema.Visit__Share.RowCause.Manual
            );
    }
    public static void validateUniqueAccountPerDay(List<Visit__c> newRecs) {
        validateUniqueAccountPerDay(newRecs, null);
    }
    
    // Main validator for before insert + before update
    public static void validateUniqueAccountPerDay(List<Visit__c> newRecs, Map<Id, Visit__c> oldMap) {
        if (newRecs == null || newRecs.isEmpty()) return;
        
        // Collect candidates (on update, only those where acct or calendar day changed)
        Map<String, List<Visit__c>> keyToNew = new Map<String, List<Visit__c>>();
        Set<Id> acctIds   = new Set<Id>();
        Set<Date> days    = new Set<Date>();
        Set<Id> excludeIds = new Set<Id>(); // to exclude self on update
        
        for (Visit__c v : newRecs) {
            if (v.Account__c == null || v.Visit_Date__c == null) continue;
            
            Boolean changed = true; // inserts -> true
            if (oldMap != null && v.Id != null) {
                Visit__c oldV = oldMap.get(v.Id);
                if (oldV != null) {
                    Date oldDay = (oldV.Visit_Date__c == null) ? null
                        : Date.newInstance(oldV.Visit_Date__c.year(), oldV.Visit_Date__c.month(), oldV.Visit_Date__c.day());
                    Date newDay = Date.newInstance(v.Visit_Date__c.year(), v.Visit_Date__c.month(), v.Visit_Date__c.day());
                    changed = (oldV.Account__c != v.Account__c) || (oldDay != newDay);
                }
                excludeIds.add(v.Id);
            }
            if (!changed) continue;
            
            Date d = Date.newInstance(v.Visit_Date__c.year(), v.Visit_Date__c.month(), v.Visit_Date__c.day());
            String key = v.Account__c + '|' + String.valueOf(d);
            
            List<Visit__c> bucket = keyToNew.get(key);
            if (bucket == null) { bucket = new List<Visit__c>(); keyToNew.put(key, bucket); }
            bucket.add(v);
            
            acctIds.add(v.Account__c);
            days.add(d);
        }
        
        // Intra-transaction duplicates
        for (List<Visit__c> bucket : keyToNew.values()) {
            if (bucket.size() > 1) {
                for (Visit__c v : bucket) {
                    v.addError('This account is already reserved for this day (duplicate in current save).');
                }
            }
        }
        if (acctIds.isEmpty() || days.isEmpty()) return;
        
        // DB collisions (exclude self on update)
        List<Visit__c> existing = (oldMap == null)
            ? [
                SELECT Id, Account__c, Visit_Date__c
                FROM Visit__c
                WHERE Account__c IN :acctIds
                AND DAY_ONLY(Visit_Date__c) IN :days
            ]
            : [
                SELECT Id, Account__c, Visit_Date__c
                FROM Visit__c
                WHERE Account__c IN :acctIds
                AND DAY_ONLY(Visit_Date__c) IN :days
                AND Id NOT IN :excludeIds
            ];
        
        Set<String> existingKeys = new Set<String>();
        for (Visit__c e : existing) {
            if (e.Account__c == null || e.Visit_Date__c == null) continue;
            Date d = Date.newInstance(e.Visit_Date__c.year(), e.Visit_Date__c.month(), e.Visit_Date__c.day());
            existingKeys.add(e.Account__c + '|' + String.valueOf(d));
        }
        
        for (List<Visit__c> bucket : keyToNew.values()) {
            for (Visit__c v : bucket) {
                Date d = Date.newInstance(v.Visit_Date__c.year(), v.Visit_Date__c.month(), v.Visit_Date__c.day());
                String key = v.Account__c + '|' + String.valueOf(d);
                if (existingKeys.contains(key)) {
                    v.Account__c.addError('This account is already reserved for this day.');
                }
            }
        }
    }
    
    
}