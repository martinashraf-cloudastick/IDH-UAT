@IsTest(SeeAllData=false)
private class GiftsRoiReportRevenueFieldsTest {
  @IsTest
  static void resolveFieldApi_mapsCompanyAndType() {
    Assert.areEqual(
      'Walkin_Revenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi(null, GiftsRoiReportRevenueFields.TYPE_WALK_IN)
    );
    Assert.areEqual(
      'Corporate_Revenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi('', GiftsRoiReportRevenueFields.TYPE_CORPORATE)
    );
    Assert.areEqual(
      'Total_Revenue_Calculated__c',
      GiftsRoiReportRevenueFields.resolveFieldApi(null, GiftsRoiReportRevenueFields.TYPE_ALL)
    );
    Assert.areEqual(
      'Walkin_Revenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi('IDH', GiftsRoiReportRevenueFields.TYPE_WALK_IN)
    );
    Assert.areEqual(
      'AlMokhtabarWalkInRevenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi(
        'Al Mokhtabar',
        GiftsRoiReportRevenueFields.TYPE_WALK_IN
      )
    );
    Assert.areEqual(
      'AlMokhtabarCorporateRevenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi(
        'Al Mokhtabar',
        GiftsRoiReportRevenueFields.TYPE_CORPORATE
      )
    );
    Assert.areEqual(
      'AlMokhtabar_Revenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi('Al Mokhtabar', GiftsRoiReportRevenueFields.TYPE_ALL)
    );
    Assert.areEqual(
      'AlBorgscan_Revenue__c',
      GiftsRoiReportRevenueFields.resolveFieldApi('Al Borg Scan', GiftsRoiReportRevenueFields.TYPE_ALL)
    );
  }
}