// Replace with the Visit_Plan__c Id (e.g. Aya Khairy Dec 2026: a31NM00e4QQ90uqYQB).
Id planId = 'a31NM00e4QQ90uqYQB';
VisitPlanApprovalService.enqueueMissingVisitsForPlan(planId);
System.debug('Enqueued visit materialization for plan ' + planId);