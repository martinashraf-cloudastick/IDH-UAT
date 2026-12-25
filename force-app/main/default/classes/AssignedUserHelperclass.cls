public without sharing class AssignedUserHelperclass {
    
    
    public static void deleteManualAccountShares(List<Assigned_User__c> assignedUsers) {
        Set<Id> accountIdsToDeleteSharesFor = new Set<Id>();
        // Only delete shares for the AU's own assigned account. Parent / grandparent
        // shares are not re-created by giveAccess, so deleting them here would wipe
        // shares created by other batch chunks for those higher-level accounts.
        for (Assigned_User__c au : assignedUsers) {
            if (au.Account__c != null) {
                accountIdsToDeleteSharesFor.add(au.Account__c);
            }
        }
        deleteManualAccountSharesForAccountIds(accountIdsToDeleteSharesFor);
    }

    public static void deleteManualAccountSharesForAccountIds(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        Set<Id> accountIdsToDeleteSharesFor = accountIds;
        
        // Find all existing manual shares for the accounts in scope.
        // It's crucial to only delete shares with the 'Manual' RowCause to avoid
        // interfering with other sharing mechanisms.
        List<AccountShare> sharesToDelete = [
            SELECT Id
            FROM AccountShare
            WHERE AccountId IN :accountIdsToDeleteSharesFor
            AND RowCause = :Schema.AccountShare.RowCause.Manual
        ];
        
        if (!sharesToDelete.isEmpty()) {
            // Using 'false' for allOrNone allows the operation to partially succeed
            // if some share records are locked or cannot be deleted.
            Database.delete(sharesToDelete, false);
        }
    }

    /**
     * Account Read for reps on Monthly Visit Planning when assignment is AU-for Visits only.
     */
    public static void giveAccountAccessFromVisitAssignments(
        List<Assigned_User_Visits__c> visitAssignments
    ) {
        if (visitAssignments == null || visitAssignments.isEmpty()) {
            return;
        }

        Set<Id> userIds = new Set<Id>();
        Set<Id> accountIds = new Set<Id>();
        for (Assigned_User_Visits__c auv : visitAssignments) {
            if (auv.User__c != null) {
                userIds.add(auv.User__c);
            }
            if (auv.Account__c != null) {
                accountIds.add(auv.Account__c);
            }
        }
        if (userIds.isEmpty() || accountIds.isEmpty()) {
            return;
        }

        Map<Id, Account> accountMap = new Map<Id, Account>([
            SELECT Id, AccountType__c
            FROM Account
            WHERE Id IN :accountIds
        ]);
        Map<Id, User> allUsersMap = fetchManagerChainUsers(userIds);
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

        Map<String, AccountShare> byKey = new Map<String, AccountShare>();
        for (Assigned_User_Visits__c auv : visitAssignments) {
            if (auv.Status__c == 'Inactive' || auv.User__c == null || auv.Account__c == null) {
                continue;
            }
            User assignedUser = allUsersMap.get(auv.User__c);
            Account assignedAccount = accountMap.get(auv.Account__c);
            if (assignedUser == null || assignedAccount == null) {
                continue;
            }
            String accountType = assignedAccount.AccountType__c;
            Set<Id> granteeIds = new Set<Id>();
            collectManagerGroupGrantees(
                assignedUser.Id,
                accountType,
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
            Set<Id> filteredGrantees = filterActiveGrantees(granteeIds, activeUserIds);
            if (filteredGrantees.isEmpty()) {
                continue;
            }
            for (Id granteeId : filteredGrantees) {
                String key = assignedAccount.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    byKey.put(key, createShare(assignedAccount.Id, granteeId));
                }
            }
        }
        if (!byKey.isEmpty()) {
            Database.insert(byKey.values(), false);
        }
    }

    /*public static void giveAccess(List<Assigned_User__c> newList) {
        
        // Sets for collecting initial IDs from the trigger list
        Set<Id> initialAccountIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for(Assigned_User__c au : newList){
            initialAccountIds.add(au.Account__c);
            userIds.add(au.User__c);
        }
        
        if (initialAccountIds.isEmpty()) {
            return; // No accounts to process
        }
        
        // 1. Query all Accounts and their PARENT hierarchies in a single query.
        // We also collect all unique account IDs in the hierarchies into a single Set.
        Map<Id, Account> accountsInHierarchies = new Map<Id, Account>();
        Set<Id> allManagerRelatedUserIds = new Set<Id>(); // For querying users and groups
        
        for (Account acc : [
            SELECT Id, Name, AccountType__c,
            ParentId, Parent.Name, Parent.AccountType__c,
            Parent.ParentId, Parent.Parent.Name, Parent.Parent.AccountType__c,
            Parent.Parent.ParentId, Parent.Parent.Parent.Name, Parent.Parent.Parent.AccountType__c,
            Parent.Parent.Parent.ParentId, Parent.Parent.Parent.Parent.Name, Parent.Parent.Parent.Parent.AccountType__c
            FROM Account
            WHERE Id IN :initialAccountIds
        ]) {
            // Add the account and all its parents to the map
            accountsInHierarchies.put(acc.Id, acc);
            if(acc.ParentId != null) {
                accountsInHierarchies.put(acc.Parent.Id, acc.Parent);
                if(acc.Parent.ParentId != null) {
                    accountsInHierarchies.put(acc.Parent.Parent.Id, acc.Parent.Parent);
                    if(acc.Parent.Parent.ParentId != null) {
                        accountsInHierarchies.put(acc.Parent.Parent.Parent.Id, acc.Parent.Parent.Parent);
                        if(acc.Parent.Parent.Parent.ParentId != null) {
                            accountsInHierarchies.put(acc.Parent.Parent.Parent.Parent.Id, acc.Parent.Parent.Parent.Parent);
                        }
                    }
                }
            }
        }
        
        // 2. Query all relevant Users and collect manager IDs
        Map<Id, User> usersMap = new Map<Id, User>();
        if (!userIds.isEmpty()) {
            for (User u : [SELECT Id, Full_Time__c, PM_Manager__c, AM_Manager__c FROM User WHERE Id IN :userIds]) {
                usersMap.put(u.Id, u);
                allManagerRelatedUserIds.add(u.Id); // Add the assigned user
                if (u.Full_Time__c == true) {
                    if (u.PM_Manager__c != null) allManagerRelatedUserIds.add(u.PM_Manager__c);
                    if (u.AM_Manager__c != null) allManagerRelatedUserIds.add(u.AM_Manager__c);
                }
            }
        }
        
        // 3. Query for Manager Groups for all relevant User IDs
        Map<Id, Id> userToManagerGroupIdMap = new Map<Id, Id>();
        if(!allManagerRelatedUserIds.isEmpty()){
            for(Group g : [SELECT Id, RelatedId FROM Group WHERE Type = 'Manager' AND RelatedId IN :allManagerRelatedUserIds]){
                userToManagerGroupIdMap.put(g.RelatedId, g.Id);
            }
        }
        
        // 4. Prepare all share records
        List<AccountShare> sharesToInsert = new List<AccountShare>();
        
        for (Assigned_User__c au : newList) {
            User assignedUser = usersMap.get(au.User__c);
            Account initialAccount = accountsInHierarchies.get(au.Account__c);
            
            if (assignedUser == null || initialAccount == null) {
                continue; // Skip if data is missing
            }
            
            // Step 4a: Determine the complete set of users and groups who need access
            Set<Id> granteeIds = new Set<Id>();
            granteeIds.add(assignedUser.Id); // Always grant access to the assigned user
            
            if (assignedUser.Full_Time__c == true) {
                Id directManagerUserId = (initialAccount.AccountType__c == 'Dr Lead')
                    ? assignedUser.PM_Manager__c
                    : assignedUser.AM_Manager__c;
                
                if (directManagerUserId != null) {
                    granteeIds.add(directManagerUserId); // Add the direct manager user
                    if (userToManagerGroupIdMap.containsKey(directManagerUserId)) {
                        granteeIds.add(userToManagerGroupIdMap.get(directManagerUserId)); // Add the manager's group
                    }
                }
            } else {
                // Logic for non-full-time users: share with their manager group
                if (userToManagerGroupIdMap.containsKey(assignedUser.Id)) {
                    granteeIds.add(userToManagerGroupIdMap.get(assignedUser.Id));
                }
            }
            
            // Step 4b: Get the full list of accounts in this specific user's hierarchy
            Set<Id> accountsToShareForThisUser = new Set<Id>();
            Account currentAccount = initialAccount;
            for (Integer i = 0; i < 5; i++) {
                if (currentAccount != null && accountsInHierarchies.containsKey(currentAccount.Id)) {
                    accountsToShareForThisUser.add(currentAccount.Id);
                    currentAccount = currentAccount.ParentId != null ? accountsInHierarchies.get(currentAccount.ParentId) : null;
                } else {
                    break;
                }
            }
            
            
            // Step 4c: Create the cross-product of shares (all grantees get access to all accounts in the hierarchy)
            for (Id accountIdToShare : accountsToShareForThisUser) {
                for (Id granteeId : granteeIds) {
                    sharesToInsert.add(createShare(accountIdToShare, granteeId));
                }
            }
        }
        
        // 5. Insert all share records in a single DML operation
        if (!sharesToInsert.isEmpty()) {
            Database.SaveResult[] saveResults = Database.insert(sharesToInsert, false);
            // Optional: Add error logging here as you had in your original code
            for(Database.SaveResult sr : saveResults) {
                if (!sr.isSuccess()) {
                    for(Database.Error err : sr.getErrors()) {
                        // ...existing code...
                    }
                }
            }
        }
    }*/
    
    /**
     * @description Given a list of Assigned_User__c records, grants access to accounts
     * based on the assigned user's role and their managers.
     * @param newList The list of Assigned_User__c records to process.
     */
    public static void giveAccess(List<Assigned_User__c> newList) {
        System.debug('giveAccess START - record count: ' + (newList == null ? 0 : newList.size()));

        if (newList == null || newList.isEmpty()) {
            return;
        }

        // Trigger-context guard: when invoked from an after-update trigger, skip
        // AUs whose share-relevant fields did not change. LREngine rollup updates
        // (revenue/target totals) otherwise re-run the full AccountShare
        // cross-product on every cascade and blow the 10k DML row limit on large
        // /Visit/Create transactions. Non-trigger callers (e.g. batch jobs) are
        // unaffected because Trigger.oldMap is null outside trigger context.
        if (Trigger.isExecuting && Trigger.isUpdate && Trigger.oldMap != null) {
            List<Assigned_User__c> filtered = new List<Assigned_User__c>();
            for (Assigned_User__c au : newList) {
                Assigned_User__c old = (Assigned_User__c) Trigger.oldMap.get(au.Id);
                if (old == null) continue;
                if (au.User__c != old.User__c
                    || au.Account__c != old.Account__c
                    || au.Type__c != old.Type__c
                    || au.Status__c != old.Status__c) {
                    filtered.add(au);
                }
            }
            System.debug('giveAccess - share-relevant changes: ' + filtered.size() + ' / ' + newList.size());
            if (filtered.isEmpty()) {
                return;
            }
            newList = filtered;
        }

        Set<Id> userIds = new Set<Id>();
        Set<Id> accountIds = new Set<Id>();
        for (Assigned_User__c au : newList) {
            userIds.add(au.User__c);
            accountIds.add(au.Account__c);
            if (au.Account__r.ParentId != null) {
                accountIds.add(au.Account__r.ParentId);
            }
        }

        if (userIds.isEmpty() || accountIds.isEmpty()) {
            return;
        }
        
        // 1. Query all relevant accounts
        Map<Id, Account> accountMap = new Map<Id, Account>([
            SELECT Id, Name, AccountType__c, ParentId
            FROM Account
            WHERE Id IN :accountIds
        ]);
        
        // 2. Iteratively load all users in the manager chain (up to 5 levels).
        //    Each pass discovers the next level of PM/AM managers so we can apply
        //    the same Full_Time / Dr Lead check at every hop without extra SOQL in loops.
        Map<Id, User> allUsersMap = fetchManagerChainUsers(userIds);
        // Build active user set to avoid sharing to inactive users
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : allUsersMap.values()) {
            if (u.IsActive == true) activeUserIds.add(u.Id);
        }
        System.debug('activeUserIds = ' + activeUserIds);
        // 3. Query Manager Groups for every user discovered in the chain
        //    (includes assigned users themselves for the non-full-time case)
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
        
        // 4. Prepare all share records
        List<AccountShare> sharesToInsert = new List<AccountShare>();
        
        for (Assigned_User__c au : newList) {
            User assignedUser = allUsersMap.get(au.User__c);
            Account assignedAccount = accountMap.get(au.Account__c);
            
            if (assignedUser == null || assignedAccount == null) {
                continue;
            }
            
            // Step 4a: Build the grantee set.
            // The assigned user always gets direct access, plus all manager groups up the chain.
            Set<Id> granteeIds = new Set<Id>();
            collectManagerGroupGrantees(assignedUser.Id, assignedAccount.AccountType__c, allUsersMap, userToManagerGroupIdMap, granteeIds);
            
            // Step 4b: Determine which accounts to share.
            // 'Client Releationship Head' gets the assigned account AND its parent.
            // All other roles get only the assigned account.
            Set<Id> accountsToShareForThisUser = new Set<Id>();
            if (au.Type__c == 'Head Client Relationship') {
                accountsToShareForThisUser.add(assignedAccount.Id);
                if (assignedAccount.ParentId != null) {
                    accountsToShareForThisUser.add(assignedAccount.ParentId);
                }
            } else {
                accountsToShareForThisUser.add(assignedAccount.Id);
            }
            
            // Step 4c: Cross-product of accounts × grantees
            // Filter grantees: only active users and groups
            Set<Id> filteredGrantees = new Set<Id>();
            for (Id gId : granteeIds) {
                String prefix = String.valueOf(gId).substring(0,3);
                if (prefix == '005') { // User
                    if (activeUserIds.contains(gId)) filteredGrantees.add(gId);
                } else if (prefix == '00G') { // Group
                    filteredGrantees.add(gId);
                }
            }
            System.debug('filteredGrantees = ' + filteredGrantees + ' for Assigned_User__c Id ' + au.Id);
            if (filteredGrantees.isEmpty()) continue;
            
            for (Id accountIdToShare : accountsToShareForThisUser) {
                for (Id granteeId : filteredGrantees) {
                    sharesToInsert.add(createShare(accountIdToShare, granteeId));
                }
            }
        }
        
        // 5. Insert all share records in a single DML operation
        if (!sharesToInsert.isEmpty()) {
            Database.SaveResult[] saveResults = Database.insert(sharesToInsert, false);
            for (Database.SaveResult sr : saveResults) {
                if (!sr.isSuccess()) {
                    for (Database.Error err : sr.getErrors()) {
                        System.debug('Error inserting share: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    
    
    
    /**
     * @description Walks the manager chain starting from the given user and adds the
     * Manager Group of each manager to the granteeIds set.
     *
     * At every level up to 5 levels:
     *   - Full-time user  → pick PM_Manager (Dr Lead account) or AM_Manager (others),
     *                        add that manager's Manager Group, then climb to that manager.
     *   - Non-full-time   → add this user's direct manager and his own Manager Group.
     *
     * @param startUserId         The user to start climbing from.
     * @param accountType         The AccountType__c of the account being shared.
     * @param allUsersMap         Map of all pre-fetched users in the chain.
     * @param userToManagerGroupIdMap  Map of userId → Manager Group Id.
     * @param granteeIds          The set to accumulate grantee Ids into.
     */
    public static void collectManagerGroupGrantees(
        Id startUserId,
    String accountType,
    Map<Id, User> allUsersMap,
    Map<Id, Id> userToManagerGroupIdMap,
    Set<Id> granteeIds
    ) {
        Id currentUserId = startUserId;
        granteeIds.add(startUserId);
        
        for (Integer i = 0; i < 5; i++) {
            User currentUser = allUsersMap.get(currentUserId);
            if (currentUser == null) break;
            
            if (currentUser.Full_Time__c == true) {
                // Full-time: AM or PM manager by account type; fall back to standard ManagerId.
                Id nextManagerId = (accountType == 'Dr Lead')
                    ? currentUser.PM_Manager__c
                    : currentUser.AM_Manager__c;
                if (nextManagerId == null) {
                    nextManagerId = currentUser.ManagerId;
                }
                System.debug('At user ' + currentUserId + ' with account type ' + accountType + ', next manager is ' + nextManagerId);
                if (nextManagerId == null) break;
                // add the manager group of the user
                if (userToManagerGroupIdMap.containsKey(nextManagerId)) {
                    granteeIds.add(userToManagerGroupIdMap.get(nextManagerId));
                }
                granteeIds.add(nextManagerId);
                currentUserId = nextManagerId; // Climb to the next level
            } else {
                // Non-full-time: add this user's own Manager Group.
                // Then add the direct manager user and continue climbing from them
                // so their manager groups are also captured.
                if (userToManagerGroupIdMap.containsKey(currentUser.Id)) {
                    granteeIds.add(userToManagerGroupIdMap.get(currentUser.Id));
                }
                if (currentUser.ManagerId == null) break;
                granteeIds.add(currentUser.ManagerId); // direct manager user
                currentUserId = currentUser.ManagerId; // climb to the next level
            }
        }
        System.debug('Grantees collected for user ' + startUserId + ': ' + granteeIds);
    }
    
    /**
     * Helper method to create an AccountShare record.
     * Centralizes share creation to ensure consistency.
     */
    private static AccountShare createShare(Id accountId, Id userOrGroupId) {
        return new AccountShare(
            AccountId = accountId,
        UserOrGroupId = userOrGroupId,
        AccountAccessLevel = 'Edit',
        OpportunityAccessLevel = 'Edit',
        RowCause = Schema.AccountShare.RowCause.Manual
            );
    }
    
    /**
     * Fetches the manager chain users starting from the provided userIds.
     * Returns a map of userId -> User with up to 5 levels of managers (PM/AM/ManagerId).
     */
    /**
     * @description Keeps active users and all groups from a grantee set (users/groups).
     */
    public static Set<Id> filterActiveGrantees(Set<Id> granteeIds, Set<Id> activeUserIds) {
        Set<Id> filtered = new Set<Id>();
        if (granteeIds == null || granteeIds.isEmpty()) {
            return filtered;
        }
        for (Id gId : granteeIds) {
            String prefix = String.valueOf(gId).substring(0, 3);
            if (prefix == '005') {
                if (activeUserIds != null && activeUserIds.contains(gId)) {
                    filtered.add(gId);
                }
            } else if (prefix == '00G') {
                filtered.add(gId);
            }
        }
        return filtered;
    }

    /**
     * Removes leftover manual AccountShare rows after AU / AU-Visits deactivate,
     * delete, or reassignment. Keeps shares still required by remaining active
     * assignments, and does not touch unrelated Manual shares (for example
     * director role groups) because only the assignment's user/manager grantees
     * are considered.
     */
    public static void revokeStaleManualAccountShares(
        Set<Id> accountIds,
        Set<Id> candidateUserIds
    ) {
        if (accountIds == null || accountIds.isEmpty()
            || candidateUserIds == null || candidateUserIds.isEmpty()) {
            return;
        }
        Set<Id> scopedAccountIds = new Set<Id>();
        for (Id accountId : accountIds) {
            if (accountId != null) {
                scopedAccountIds.add(accountId);
            }
        }
        Set<Id> scopedUserIds = new Set<Id>();
        for (Id userId : candidateUserIds) {
            if (userId != null) {
                scopedUserIds.add(userId);
            }
        }
        if (scopedAccountIds.isEmpty() || scopedUserIds.isEmpty()) {
            return;
        }

        for (Account acc : [
            SELECT Id, ParentId
            FROM Account
            WHERE Id IN :scopedAccountIds
        ]) {
            if (acc.ParentId != null) {
                scopedAccountIds.add(acc.ParentId);
            }
        }

        Set<Id> candidateGrantees = collectCandidateGrantees(scopedUserIds);
        if (candidateGrantees.isEmpty()) {
            return;
        }

        Map<Id, Set<Id>> entitledByAccount = entitledGranteesByAccount(scopedAccountIds);
        List<AccountShare> toDelete = new List<AccountShare>();
        for (AccountShare shareRow : [
            SELECT Id, AccountId, UserOrGroupId
            FROM AccountShare
            WHERE AccountId IN :scopedAccountIds
            AND RowCause = :Schema.AccountShare.RowCause.Manual
            AND UserOrGroupId IN :candidateGrantees
        ]) {
            Set<Id> entitled = entitledByAccount.get(shareRow.AccountId);
            if (entitled == null || !entitled.contains(shareRow.UserOrGroupId)) {
                toDelete.add(shareRow);
            }
        }
        if (!toDelete.isEmpty()) {
            Database.delete(toDelete, false);
        }
    }

    private static Set<Id> collectCandidateGrantees(Set<Id> userIds) {
        Set<Id> granteeIds = new Set<Id>();
        Map<Id, User> allUsersMap = fetchManagerChainUsers(userIds);
        Map<Id, Id> userToManagerGroupIdMap = managerGroupIdsByUser(allUsersMap.keySet());
        for (Id userId : userIds) {
            collectManagerGroupGrantees(
                userId,
                'Dr Lead',
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
            collectManagerGroupGrantees(
                userId,
                'Corporate Lead',
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
        }
        return granteeIds;
    }

    private static Map<Id, Id> managerGroupIdsByUser(Set<Id> userIds) {
        Map<Id, Id> userToManagerGroupIdMap = new Map<Id, Id>();
        if (userIds == null || userIds.isEmpty()) {
            return userToManagerGroupIdMap;
        }
        for (Group g : [
            SELECT Id, RelatedId
            FROM Group
            WHERE Type = 'Manager' AND RelatedId IN :userIds
        ]) {
            userToManagerGroupIdMap.put(g.RelatedId, g.Id);
        }
        return userToManagerGroupIdMap;
    }

    private static Map<Id, Set<Id>> entitledGranteesByAccount(Set<Id> accountIds) {
        Map<Id, Set<Id>> entitled = new Map<Id, Set<Id>>();
        if (accountIds == null || accountIds.isEmpty()) {
            return entitled;
        }

        List<Assigned_User__c> activeAssignedUsers = [
            SELECT User__c, Type__c, Account__c, Account__r.AccountType__c, Account__r.ParentId
            FROM Assigned_User__c
            WHERE (Account__c IN :accountIds OR Account__r.ParentId IN :accountIds)
            AND Status__c != 'Inactive'
            AND User__c != NULL
            AND User__r.IsActive = TRUE
        ];
        List<Assigned_User_Visits__c> activeVisitAssignments = [
            SELECT User__c, Account__c, Account__r.AccountType__c
            FROM Assigned_User_Visits__c
            WHERE Account__c IN :accountIds
            AND Status__c = 'Active'
            AND User__c != NULL
            AND User__r.IsActive = TRUE
        ];

        Set<Id> entitledUserIds = new Set<Id>();
        for (Assigned_User__c au : activeAssignedUsers) {
            entitledUserIds.add(au.User__c);
        }
        for (Assigned_User_Visits__c auv : activeVisitAssignments) {
            entitledUserIds.add(auv.User__c);
        }
        if (entitledUserIds.isEmpty()) {
            return entitled;
        }

        Map<Id, User> allUsersMap = fetchManagerChainUsers(entitledUserIds);
        Map<Id, Id> userToManagerGroupIdMap = managerGroupIdsByUser(allUsersMap.keySet());

        for (Assigned_User__c au : activeAssignedUsers) {
            Set<Id> granteeIds = new Set<Id>();
            collectManagerGroupGrantees(
                au.User__c,
                au.Account__r != null ? au.Account__r.AccountType__c : null,
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
            addEntitled(entitled, au.Account__c, granteeIds);
            if (au.Type__c == 'Head Client Relationship' && au.Account__r != null) {
                addEntitled(entitled, au.Account__r.ParentId, granteeIds);
            }
        }
        for (Assigned_User_Visits__c auv : activeVisitAssignments) {
            Set<Id> granteeIds = new Set<Id>();
            collectManagerGroupGrantees(
                auv.User__c,
                auv.Account__r != null ? auv.Account__r.AccountType__c : null,
                allUsersMap,
                userToManagerGroupIdMap,
                granteeIds
            );
            addEntitled(entitled, auv.Account__c, granteeIds);
        }
        return entitled;
    }

    private static void addEntitled(Map<Id, Set<Id>> entitled, Id accountId, Set<Id> granteeIds) {
        if (accountId == null || granteeIds == null || granteeIds.isEmpty()) {
            return;
        }
        if (!entitled.containsKey(accountId)) {
            entitled.put(accountId, new Set<Id>());
        }
        entitled.get(accountId).addAll(granteeIds);
    }

    public static Map<Id, User> fetchManagerChainUsers(Set<Id> userIds) {
        Map<Id, User> allUsersMap = new Map<Id, User>();
        if (userIds == null || userIds.isEmpty()) return allUsersMap;
        
        Set<Id> toQuery = new Set<Id>(userIds);
        for (Integer depth = 0; depth < 5 && !toQuery.isEmpty(); depth++) {
            Set<Id> nextToQuery = new Set<Id>();
            for (User u : [
                SELECT Id, IsActive, Name, Full_Time__c, ManagerId, PM_Manager__c, AM_Manager__c
                FROM User
                WHERE Id IN :toQuery
            ]) {
                allUsersMap.put(u.Id, u);
                if (u.PM_Manager__c != null && !allUsersMap.containsKey(u.PM_Manager__c))
                    nextToQuery.add(u.PM_Manager__c);
                if (u.AM_Manager__c != null && !allUsersMap.containsKey(u.AM_Manager__c))
                    nextToQuery.add(u.AM_Manager__c);
                if (u.ManagerId != null && !allUsersMap.containsKey(u.ManagerId))
                    nextToQuery.add(u.ManagerId);
            }
            toQuery = nextToQuery;
        }
        return allUsersMap;
    }
    
    /**
     * @description Deletes all existing manual Assigned_User__Share rows for the
     * supplied Assigned_User__c records so shares can be rebuilt from scratch.
     */
    public static void deleteManualAssignedUserShares(List<Assigned_User__c> assignedUsers) {
        Set<Id> assignedUserIds = new Set<Id>();
        for (Assigned_User__c au : assignedUsers) {
            assignedUserIds.add(au.Id);
        }
        if (assignedUserIds.isEmpty()) return;
        
        List<Assigned_User__Share> sharesToDelete = [
            SELECT Id
            FROM Assigned_User__Share
            WHERE ParentId IN :assignedUserIds
            AND RowCause = :Schema.Assigned_User__Share.RowCause.Manual
        ];
        
        if (!sharesToDelete.isEmpty()) {
            Database.delete(sharesToDelete, false);
        }
    }
    
    /**
     * @description Grants access on Assigned_User__c records to the same set of
     * grantees used for Account sharing (assigned user + manager chain via
     * collectManagerGroupGrantees). Access level is Read / Manual.
     * @param newList Assigned_User__c records that need to be (re)shared.
     *               Each record must carry Account__r.AccountType__c.
     */
    public static void giveAssignedUserAccess(List<Assigned_User__c> newList) {
        System.debug('giveAssignedUserAccess START - record count: ' + (newList == null ? 0 : newList.size()));

        if (newList == null || newList.isEmpty()) {
            return;
        }

        // Trigger-context guard: when invoked from an after-update trigger, skip
        // AUs whose share-relevant fields did not change. Rollup updates from
        // LREngine otherwise re-run the full Assigned_User__Share cross-product
        // on every cascade and contribute to the 10k DML row blowup. Non-trigger
        // callers (e.g. AssignedUserRecordSharingBatch) are unaffected.
        if (Trigger.isExecuting && Trigger.isUpdate && Trigger.oldMap != null) {
            List<Assigned_User__c> filtered = new List<Assigned_User__c>();
            for (Assigned_User__c au : newList) {
                Assigned_User__c old = (Assigned_User__c) Trigger.oldMap.get(au.Id);
                if (old == null) continue;
                if (au.User__c != old.User__c
                    || au.Account__c != old.Account__c
                    || au.Type__c != old.Type__c
                    || au.Status__c != old.Status__c) {
                    filtered.add(au);
                }
            }
            System.debug('giveAssignedUserAccess - share-relevant changes: ' + filtered.size() + ' / ' + newList.size());
            if (filtered.isEmpty()) {
                return;
            }
            newList = filtered;
        }

        Set<Id> userIds = new Set<Id>();
        for (Assigned_User__c au : newList) {
            if (au.User__c != null) userIds.add(au.User__c);
        }
        if (userIds.isEmpty()) return;
        
        // 1. Walk the manager chain (up to 5 levels) – use shared loader
        Map<Id, User> allUsersMap = fetchManagerChainUsers(userIds);
        // Build active user set to avoid sharing to inactive users
        Set<Id> activeUserIds = new Set<Id>();
        for (User u : allUsersMap.values()) {
            if (u.IsActive == true) activeUserIds.add(u.Id);
        }
        System.debug('activeUserIds = ' + activeUserIds);
        // 2. Manager Groups for everyone in the chain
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
        
        // 3. Build share records – one Assigned_User__Share per AU × grantee
        Map<String, Assigned_User__Share> byKey = new Map<String, Assigned_User__Share>();
        for (Assigned_User__c au : newList) {
            User assignedUser = allUsersMap.get(au.User__c);
            if (assignedUser == null) {
                continue;
            }
            String accountType = (au.Account__r != null) ? au.Account__r.AccountType__c : null;
            
            // Reuse the same grantee-collection logic as Account sharing
            Set<Id> granteeIds = new Set<Id>();
            collectManagerGroupGrantees(assignedUser.Id, accountType, allUsersMap, userToManagerGroupIdMap, granteeIds);
            
            // Filter grantees: only active users and groups
            Set<Id> filteredGrantees = new Set<Id>();
            for (Id granteeId : granteeIds) {
                String prefix = String.valueOf(granteeId).substring(0,3);
                if (prefix == '005') {
                    if (activeUserIds.contains(granteeId)) filteredGrantees.add(granteeId);
                } else if (prefix == '00G') {
                    filteredGrantees.add(granteeId);
                }
            }
            System.debug(    'filteredGrantees = ' + filteredGrantees);
            for (Id granteeId : filteredGrantees) {
                String key = au.Id + ':' + granteeId;
                if (!byKey.containsKey(key)) {
                    Assigned_User__Share s = new Assigned_User__Share();
                    s.ParentId    = au.Id;
                    s.UserOrGroupId = granteeId;
                    s.AccessLevel = 'Read';
                    s.RowCause    = Schema.Assigned_User__Share.RowCause.Manual;
                    byKey.put(key, s);
                }
            }
        }
        
        // 4. Bulk insert
        if (!byKey.isEmpty()) {
            // Convert map values to a list so we can correlate SaveResult indexes
            List<Assigned_User__Share> sharesList = new List<Assigned_User__Share>(byKey.values());
            Database.SaveResult[] results = Database.insert(sharesList, false);
            for (Integer i = 0; i < results.size(); i++) {
                Database.SaveResult sr = results[i];
                Assigned_User__Share s = sharesList[i];
                if (!sr.isSuccess()) {
                    for (Database.Error err : sr.getErrors()) {
                        System.debug('Error inserting Assigned_User__Share for ParentId ' + s.ParentId + ', UserOrGroupId ' + s.UserOrGroupId + ': ' + err.getMessage());
                    }
                }
            }
        }
    }
}