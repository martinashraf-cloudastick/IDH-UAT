public with sharing class TaskHelperClass {

    private static final Boolean DEBUG_ON = true;


    public static void validateSingleTaskPerVisit(List<Task> newTasks) {
        if (newTasks == null || newTasks.isEmpty()) return;
        if (DEBUG_ON) System.debug('TASK|validateSingleTaskPerVisit start size=' + newTasks.size());

        Map<Id, List<Task>> visitIdToNewTasks = new Map<Id, List<Task>>();
        Set<Id> visitIds = new Set<Id>();

        for (Task t : newTasks) {
            if (t.WhatId != null && t.WhatId.getSObjectType() == Visit__c.SObjectType) {
                visitIds.add(t.WhatId);

                if (!visitIdToNewTasks.containsKey(t.WhatId)) {
                    visitIdToNewTasks.put(t.WhatId, new List<Task>());
                }
                visitIdToNewTasks.get(t.WhatId).add(t);
            }
        }

        if (visitIds.isEmpty()) {
            if (DEBUG_ON) System.debug('TASK|no Visit-related tasks found.');
            return;
        }
        if (DEBUG_ON) System.debug('TASK|candidate VisitIds=' + visitIds);

        for (Id vId : visitIdToNewTasks.keySet()) {
            List<Task> bunch = visitIdToNewTasks.get(vId);
            if (bunch.size() > 1) {
                if (DEBUG_ON) System.debug('TASK|intra-batch duplicate for Visit ' + vId + ', count=' + bunch.size());
                for (Task t : bunch) {
                    t.addError('This visit already has a task. Only one task per visit is allowed.');
                }
            }
        }

        List<AggregateResult> agg = [
            SELECT WhatId
            FROM Task
            WHERE WhatId IN :visitIds
            GROUP BY WhatId
        ];
        Set<Id> visitsWithExistingOpenTask = new Set<Id>();
        for (AggregateResult ar : agg) {
            visitsWithExistingOpenTask.add((Id) ar.get('WhatId'));
        }
        if (DEBUG_ON) System.debug('TASK|visitsWithExistingOpenTask=' + visitsWithExistingOpenTask);

        for (Task t : newTasks) {
            if (t.WhatId != null
                && t.WhatId.getSObjectType() == Visit__c.SObjectType
                && visitsWithExistingOpenTask.contains(t.WhatId)) {
                if (DEBUG_ON) System.debug('TASK|blocking Task on Visit ' + t.WhatId + ' due to existing open Task');
                t.addError('This visit already has a check-in');
            }
        }

    }
}