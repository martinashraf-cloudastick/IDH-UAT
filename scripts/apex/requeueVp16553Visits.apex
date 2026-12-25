// Re-run async visit creation after fixing AuraHandledException in queueable path.
// VP-16553 on IDH Prod: plan id and rep (Owner) from org.
Id planId = 'a31NM00XuEq2JI4YUM';
Id repId = '005a3000000XbJpAAK';
System.enqueueJob(new VisitPlanApprovalVisitQueueable(planId, repId));
