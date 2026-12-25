@IsTest(SeeAllData=false)
private class GiftsRoiReportAccessTest {
  @IsTest
  static void hasFullAccess_forSystemAdministrator() {
    Assert.isTrue(GiftsRoiReportAccess.hasFullAccess());
  }
}