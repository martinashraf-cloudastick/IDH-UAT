/**
 * @description Rebuilds director Category shares.
 *  - No-arg constructor: full rebuild across every Account (scheduled nightly).
 *  - Categories constructor: only Accounts in those Categories (after a mapping change).
 *  - Account Ids constructor: only those Accounts (after a large Category update).
 * The Account pass covers the Account and every Account-related object. Full and
 * Category runs then chain a second pass over Leads, which carry their own Category.
 */
public without sharing class DirectorCategorySharingBatch implements Database.Batchable<SObject> {

    public static final Integer SCOPE_SIZE = 50;
    public static final String ROOT_ACCOUNT = 'Account';
    public static final String ROOT_LEAD = 'Lead';

    private String rootObject = ROOT_ACCOUNT;
    private Set<String> categories;
    private Set<Id> accountIds;
    private Set<String> extraRoles = new Set<String>();

    public DirectorCategorySharingBatch() {
    }

    public DirectorCategorySharingBatch(Set<String> categories, Set<String> extraRoles) {
        this.categories = categories == null ? new Set<String>() : categories;
        if (extraRoles != null) {
            this.extraRoles = extraRoles;
        }
    }

    public DirectorCategorySharingBatch(Set<Id> accountIds) {
        this.accountIds = accountIds == null ? new Set<Id>() : accountIds;
    }

    @TestVisible
    private DirectorCategorySharingBatch leadPass() {
        DirectorCategorySharingBatch next = new DirectorCategorySharingBatch();
        next.rootObject = ROOT_LEAD;
        next.categories = categories;
        next.extraRoles = extraRoles;
        return next;
    }

    /** @return the job Id, or null when a batch cannot be started from the current context. */
    public static Id runForCategories(Set<String> categories, Set<String> extraRoles) {
        if (categories == null || categories.isEmpty() || System.isBatch() || System.isFuture()) {
            return null;
        }
        return Database.executeBatch(new DirectorCategorySharingBatch(categories, extraRoles), SCOPE_SIZE);
    }

    public static Id runAll() {
        return Database.executeBatch(new DirectorCategorySharingBatch(), SCOPE_SIZE);
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        if (rootObject == ROOT_LEAD) {
            if (categories != null) {
                return Database.getQueryLocator([SELECT Id FROM Lead WHERE IsConverted = false AND Category__c IN :categories]);
            }
            return Database.getQueryLocator([SELECT Id FROM Lead WHERE IsConverted = false]);
        }
        if (accountIds != null) {
            return Database.getQueryLocator([SELECT Id FROM Account WHERE Id IN :accountIds]);
        }
        if (categories != null) {
            return Database.getQueryLocator([SELECT Id FROM Account WHERE Category__c IN :categories]);
        }
        return Database.getQueryLocator([SELECT Id FROM Account]);
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        DirectorCategorySharingService.extraDirectorRoles.addAll(extraRoles);
        DirectorCategorySharingService.resetCache();
        Set<Id> ids = new Map<Id, SObject>(scope).keySet();
        if (rootObject == ROOT_LEAD) {
            DirectorCategorySharingService.syncRecords('Lead', ids);
        } else {
            DirectorCategorySharingService.syncForAccounts(ids);
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('DirectorCategorySharingBatch (' + rootObject + ') finished. JobId=' + bc.getJobId());
        if (rootObject == ROOT_ACCOUNT && accountIds == null && !Test.isRunningTest()) {
            Database.executeBatch(leadPass(), SCOPE_SIZE);
        }
    }
}