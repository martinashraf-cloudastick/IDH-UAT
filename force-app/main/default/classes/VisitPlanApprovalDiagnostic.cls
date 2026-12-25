public without sharing class VisitPlanApprovalDiagnostic {
  public static String diagnoseApproval(Id planId) {
    if (planId == null) {
      return 'planId required';
    }
    Savepoint sp = Database.setSavepoint();
    try {
      VisitPlanApprovalService.approvePlan(planId);
      Database.rollback(sp);
      return 'APPROVE_OK (rolled back test run)';
    } catch (Exception e) {
      Database.rollback(sp);
      return formatException(e);
    }
  }

  public static String diagnosePlanDetail(Id planId) {
    if (planId == null) {
      return 'planId required';
    }
    try {
      VisitPlanApprovalService.getPlanDetail(planId, null, null);
      return 'DETAIL_OK';
    } catch (Exception e) {
      return formatException(e);
    }
  }

  private static String formatException(Exception e) {
    String msg = e.getTypeName() + ': ' + e.getMessage();
    if (e instanceof DmlException) {
      DmlException dml = (DmlException) e;
      if (dml.getNumDml() > 0) {
        msg += ' | DML: ' + dml.getDmlMessage(0);
      }
    }
    return msg;
  }
}
