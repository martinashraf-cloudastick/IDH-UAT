public with sharing class VisitMonthlyPlanningController {

  @AuraEnabled(cacheable=true)
  public static VisitMonthlyPlanningService.PlanningDataResult getPlanningData(
    Integer planYear,
    Integer planMonth
  ) {
    try {
      return VisitMonthlyPlanningService.loadPlanningData(
        UserInfo.getUserId(),
        planYear,
        planMonth
      );
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static Id saveDraftPlan(
    Id planId,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    try {
      Visit_Plan__c plan = VisitMonthlyPlanningService.saveDraft(
        UserInfo.getUserId(),
        planId,
        lines
      );
      return plan.Id;
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled
  public static Id submitPlan(Id planId, List<VisitMonthlyPlanningService.LineInput> lines) {
    try {
      Visit_Plan__c plan = VisitMonthlyPlanningService.submitPlan(
        UserInfo.getUserId(),
        planId,
        lines
      );
      return plan.Id;
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }
}
