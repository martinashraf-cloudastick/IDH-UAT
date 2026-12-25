public with sharing class VisitPlanApprovalController {

  @AuraEnabled(cacheable=true)
  public static List<VisitPlanApprovalService.PlanSummary> getPendingPlans() {
    try {
      return VisitPlanApprovalService.getPendingPlansForManager(UserInfo.getUserId());
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static VisitPlanApprovalService.PlanDetail getPlanDetail(
    Id planId,
    Integer viewYear,
    Integer viewMonth
  ) {
    try {
      return VisitPlanApprovalService.getPlanDetail(planId, viewYear, viewMonth);
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static void updatePlanItems(
    Id planId,
    Integer viewYear,
    Integer viewMonth,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    try {
      VisitPlanApprovalService.updatePlanItems(planId, viewYear, viewMonth, lines);
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static VisitPlanApprovalService.ApprovePlanResult approvePlan(Id planId) {
    try {
      return VisitPlanApprovalService.approvePlan(planId);
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static void rejectPlan(Id planId, String rejectionReason) {
    try {
      VisitPlanApprovalService.rejectPlan(planId, rejectionReason);
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @TestVisible
  private static String resolveAuraErrorMessage(Exception e) {
    if (e == null) {
      return 'Unknown error';
    }
    if (e instanceof AuraHandledException) {
      AuraHandledException handled = (AuraHandledException) e;
      if (String.isNotBlank(handled.getMessage())) {
        return handled.getMessage();
      }
    }
    if (e instanceof DmlException) {
      DmlException dml = (DmlException) e;
      if (dml.getNumDml() > 0 && String.isNotBlank(dml.getDmlMessage(0))) {
        return dml.getDmlMessage(0);
      }
    }
    if (String.isNotBlank(e.getMessage())) {
      return e.getMessage();
    }
    if (e instanceof LimitException) {
      return 'Too many records to process in one step.';
    }
    return e.getTypeName();
  }
}
