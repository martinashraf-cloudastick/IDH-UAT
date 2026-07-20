/**
 * @description Reads Batch_Job_Setting__mdt for CK batch jobs.
 *              One CMDT record per batch (Developer Name = Apex class name).
 */
public with sharing class CK_BatchJobSettingService {

    public static final String WALK_IN_ACHIEVED_RATE_BATCH = 'CK_WalkInAchievedRateBatch';
    private static final Integer DEFAULT_BATCH_SIZE = 200;

    @TestVisible
    private static AssignedUserScope testScopeOverride;

    public static AssignedUserScope resolveAssignedUserScope(String settingDeveloperName) {
        if (Test.isRunningTest() && testScopeOverride != null) {
            return testScopeOverride;
        }

        Batch_Job_Setting__mdt cfg = Batch_Job_Setting__mdt.getInstance(settingDeveloperName);
        return buildScope(
            cfg != null,
            cfg == null || cfg.Active__c != false,
            cfg == null || cfg.Process_All_Records__c != false,
            cfg != null ? cfg.Scope_Record_Id__c : null,
            settingDeveloperName
        );
    }

    @TestVisible
    static AssignedUserScope buildScope(
        Boolean settingFound,
        Boolean active,
        Boolean processAll,
        String scopeRecordId,
        String settingDeveloperName
    ) {
        AssignedUserScope scope = new AssignedUserScope();
        scope.settingFound = settingFound;
        scope.active       = active;
        scope.processAll   = processAll;

        if (!scope.active) {
            scope.runnable = false;
            return scope;
        }

        if (scope.processAll) {
            scope.runnable = true;
            return scope;
        }

        if (String.isNotBlank(scopeRecordId)) {
            scope.userId = (Id) scopeRecordId.trim();
            scope.runnable       = true;
        } else {
            scope.runnable = false;
            System.debug(
                LoggingLevel.ERROR,
                'CK_BatchJobSettingService: Process_All_Records__c is false but Scope_Record_Id__c is blank on ' +
                settingDeveloperName + '.'
            );
        }
        return scope;
    }

    public static Integer getBatchSize(String settingDeveloperName) {
        Batch_Job_Setting__mdt cfg = Batch_Job_Setting__mdt.getInstance(settingDeveloperName);
        if (cfg != null && cfg.Batch_Size__c != null && cfg.Batch_Size__c > 0) {
            return Integer.valueOf(cfg.Batch_Size__c);
        }
        return DEFAULT_BATCH_SIZE;
    }

    @TestVisible
    static void setTestScope(AssignedUserScope scope) {
        testScopeOverride = scope;
    }

    @TestVisible
    static void clearTestScope() {
        testScopeOverride = null;
    }

    public class AssignedUserScope {
        public Boolean settingFound;
        public Boolean active;
        public Boolean runnable;
        public Boolean processAll;
        public Id userId;
    }
}