/**
 * Commercial / admin profiles for Gifts ROI see all gift records (no owner-company scoping).
 */
public with sharing class GiftsRoiReportAccess {
  public static Boolean hasFullAccess() {
    User me = [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId()];
    if (me.Profile == null || String.isBlank(me.Profile.Name)) {
      return false;
    }
    return CustomerPerformanceVisibility.fullAccessProfiles()
      .contains(me.Profile.Name.trim().toLowerCase());
  }
}