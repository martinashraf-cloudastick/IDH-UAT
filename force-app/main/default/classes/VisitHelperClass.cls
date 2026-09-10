public without sharing class VisitHelperClass {

    private static final Set<String> GEOFENCE_BYPASS_ASSIGNED_TYPES = new Set<String>{
        'Account Manager',
        'Head Client Relationship'
    };
    public static void matchNewslettersToVisits(List<Visit__c> visits) {
        // ...existing code...
        
        if (visits == null || visits.isEmpty()) {
            // ...existing code...
            return;
        }
        
        Set<Id> visitIds = new Set<Id>();
        for (Visit__c v : visits) {
            visitIds.add(v.Id);
        }
        // ...existing code...
        
        List<Visit__c> visitData = [
            SELECT Id, Account__c, Account__r.Class__c, Account__r.Speciality__c, 
            Account__r.Category__c, Visit_Date__c
            FROM Visit__c 
            WHERE Id IN :visitIds AND Account__c != null
        ];
        // ...existing code...
        
        Map<Id, Newsletter__c> newsletters = new Map<Id, Newsletter__c>([
            SELECT Id, Name, Category__c, Start_Date__c, End_Date__c, Class__c,
            (SELECT Speciality__c FROM Newsletter_Specialties__r) 
            FROM Newsletter__c 
            WHERE Published__c = TRUE
        ]);
        // ...existing code...
        
        List<Visit_Newsletter__c> visitNewsletterRecords = new List<Visit_Newsletter__c>();
        
        for (Visit__c visit : visitData) {
            // ...existing code...
            String category = visit.Account__r.Category__c;
            String specialty = visit.Account__r.Speciality__c;
            String accClass = visit.Account__r.Class__c;
            DateTime visitDateTime = visit.Visit_Date__c;
            
            // ...existing code...
            
            Set<Id> potentialNewsletters = new Set<Id>(newsletters.keySet());
            Set<Id> matchedNewsletters = new Set<Id>();
            
            for (Id nlId : potentialNewsletters) {
                Newsletter__c newsletter = newsletters.get(nlId);
                boolean isMatch = true;
                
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
                    boolean hasSpecialty = !newsletter.Newsletter_Specialties__r.isEmpty();
                    
                    if ((hasSpecialty && specialty != null) ||
                    (!hasSpecialty && specialty == null)) {
                        if (hasSpecialty) {
                            boolean hasSpecialtyMatch = false;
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
                    matchedNewsletters.add(nlId);
                    // ...existing code...
                }
            }
            
            // ...existing code...
            
            for (Id newsletterId : matchedNewsletters) {
                Visit_Newsletter__c vn = new Visit_Newsletter__c(
                    Visit__c = visit.Id,
                Newsletter__c = newsletterId,
                Name = newsletters.get(newsletterId).Name
                    );
                visitNewsletterRecords.add(vn);
            }
        }
        
        if (!visitNewsletterRecords.isEmpty()) {
            try {
                insert visitNewsletterRecords;
                // ...existing code...
            } catch (Exception e) {
                // ...existing code...
            }
        } else {
            // ...existing code...
        }
        
        // ...existing code...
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