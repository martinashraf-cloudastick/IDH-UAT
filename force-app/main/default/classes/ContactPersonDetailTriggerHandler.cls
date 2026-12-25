public with sharing class ContactPersonDetailTriggerHandler {
    public static final Integer MAX_CONTACTS_PER_ACCOUNT = 20;

    public static void enforceMaintainAccessOnInsert(List<Contact_Person_Detail__c> newRecords) {
        if (newRecords == null || newRecords.isEmpty() || ContactPersonMaintainAccessInvocable.canMaintainContactPersonDetails()) {
            return;
        }
        for (Contact_Person_Detail__c row : newRecords) {
            row.addError(
                'You do not have permission to add contact persons. Contact your Commercial Planning team if a change is required.'
            );
        }
    }

    public static void enforceMaxPerAccount(List<Contact_Person_Detail__c> newRecords, Map<Id, Contact_Person_Detail__c> oldById) {
        if (newRecords == null || newRecords.isEmpty()) {
            return;
        }

        Boolean isInsert = oldById == null;
        Set<Id> accountIds = new Set<Id>();
        for (Contact_Person_Detail__c row : newRecords) {
            if (row.Account__c != null) {
                accountIds.add(row.Account__c);
            }
            if (!isInsert && oldById.containsKey(row.Id) && oldById.get(row.Id).Account__c != null) {
                accountIds.add(oldById.get(row.Id).Account__c);
            }
        }

        if (accountIds.isEmpty()) {
            return;
        }

        Map<Id, Integer> persistedCounts = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT Account__c accountId, COUNT(Id) total
            FROM Contact_Person_Detail__c
            WHERE Account__c IN :accountIds
            GROUP BY Account__c
        ]) {
            persistedCounts.put((Id) ar.get('accountId'), (Integer) ar.get('total'));
        }

        Map<Id, Integer> projectedCounts = new Map<Id, Integer>();
        for (Id accountId : accountIds) {
            projectedCounts.put(accountId, persistedCounts.containsKey(accountId) ? persistedCounts.get(accountId) : 0);
        }

        for (Contact_Person_Detail__c row : newRecords) {
            if (isInsert) {
                if (row.Account__c == null) {
                    continue;
                }
                Integer projected = increment(projectedCounts, row.Account__c, 1);
                if (projected > MAX_CONTACTS_PER_ACCOUNT) {
                    row.addError(
                        'An account may have at most ' +
                        MAX_CONTACTS_PER_ACCOUNT +
                        ' contact person details.'
                    );
                }
                continue;
            }

            Contact_Person_Detail__c oldRow = oldById.get(row.Id);
            Id oldAccountId = oldRow != null ? oldRow.Account__c : null;
            Id newAccountId = row.Account__c;

            if (oldAccountId == newAccountId) {
                continue;
            }

            if (oldAccountId != null) {
                increment(projectedCounts, oldAccountId, -1);
            }
            if (newAccountId != null) {
                Integer projected = increment(projectedCounts, newAccountId, 1);
                if (projected > MAX_CONTACTS_PER_ACCOUNT) {
                    row.addError(
                        'An account may have at most ' +
                        MAX_CONTACTS_PER_ACCOUNT +
                        ' contact person details.'
                    );
                }
            }
        }
    }

    private static Integer increment(Map<Id, Integer> projectedCounts, Id accountId, Integer delta) {
        Integer current = projectedCounts.containsKey(accountId) ? projectedCounts.get(accountId) : 0;
        Integer nextValue = current + delta;
        projectedCounts.put(accountId, nextValue);
        return nextValue;
    }
}