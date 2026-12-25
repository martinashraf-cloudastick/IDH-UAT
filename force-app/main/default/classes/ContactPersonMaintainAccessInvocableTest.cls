@IsTest
private class ContactPersonMaintainAccessInvocableTest {
    @IsTest
    static void returnsAllowedForRunningUser() {
        Test.startTest();
        List<ContactPersonMaintainAccessInvocable.Response> results =
            ContactPersonMaintainAccessInvocable.checkAccess();
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertNotEquals(null, results[0].allowed);
    }
}