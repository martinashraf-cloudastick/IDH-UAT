public with sharing class VisitMonthlyPlanningController {

  @AuraEnabled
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
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static Id saveDraftPlan(
    Id planId,
    Integer planYear,
    Integer planMonth,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    try {
      Visit_Plan__c plan = VisitMonthlyPlanningService.saveDraft(
        UserInfo.getUserId(),
        planId,
        planYear,
        planMonth,
        lines
      );
      return plan.Id;
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @AuraEnabled
  public static Id submitPlan(
    Id planId,
    Integer planYear,
    Integer planMonth,
    List<VisitMonthlyPlanningService.LineInput> lines
  ) {
    try {
      Visit_Plan__c plan = VisitMonthlyPlanningService.submitPlan(
        UserInfo.getUserId(),
        planId,
        planYear,
        planMonth,
        lines
      );
      return plan.Id;
    } catch (AuraHandledException e) {
      throw e;
    } catch (Exception e) {
      throw new AuraHandledException(resolveAuraErrorMessage(e));
    }
  }

  @TestVisible
  private static String resolveAuraErrorMessage(Exception e) {
    if (e == null) {
      return 'Unknown error';
    }
    if (String.isNotBlank(e.getMessage())) {
      return e.getMessage();
    }
    return e.getTypeName();
  }
}
