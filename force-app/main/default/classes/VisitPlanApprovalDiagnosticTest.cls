@IsTest
private class VisitPlanApprovalDiagnosticTest {
  @IsTest
  static void diagnose_nullPlanId() {
    System.assertEquals('planId required', VisitPlanApprovalDiagnostic.diagnoseApproval(null));
  }
}
