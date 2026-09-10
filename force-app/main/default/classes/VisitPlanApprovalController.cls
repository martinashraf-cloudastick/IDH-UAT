public with sharing class VisitPlanApprovalController {

  @AuraEnabled(cacheable=true)
  public static List<VisitPlanApprovalService.PlanSummary> getPendingPlans() {
    try {
      return VisitPlanApprovalService.getPendingPlansForManager(UserInfo.getUserId());
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static VisitPlanApprovalService.PlanDetail getPlanDetail(Id planId) {
    try {
      return VisitPlanApprovalService.getPlanDetail(planId);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static void updatePlanItems(
    Id planId,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    try {
      VisitPlanApprovalService.updatePlanItems(planId, lines);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static void approvePlan(Id planId) {
    try {
      VisitPlanApprovalService.approvePlan(planId);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static void rejectPlan(Id planId, String rejectionReason) {
    try {
      VisitPlanApprovalService.rejectPlan(planId, rejectionReason);
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }
}
