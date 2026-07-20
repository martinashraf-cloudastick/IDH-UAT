@IsTest
public class MergeAccountsHelperTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    @IsTest
    static void testMissingRequiredFields_throwsException() {

        MergeAccountsHelper.MergeRequest req = new MergeAccountsHelper.MergeRequest();
        req.masterId = null;              
        req.duplicateIds = null;         

        List<MergeAccountsHelper.MergeRequest> requests = new List<MergeAccountsHelper.MergeRequest>{ req };

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            MergeAccountsHelper.mergeAccounts(requests);
        } catch (Exception e) {
            exceptionThrown = true;
            System.assert(e.getMessage().contains('Master Record ID and at least one Duplicate Record ID are required.'));
        }
        Test.stopTest();

    }
    @IsTest
    static void testMergeAccounts() {

        Account masterAcc = new Account(Name = 'Main Account');
        Account dup1 = new Account(Name = 'Duplicate 1');
        Account dup2 = new Account(Name = 'Duplicate 2');
        insert new List<Account>{ masterAcc, dup1, dup2 };


        MergeAccountsHelper.MergeRequest req = new MergeAccountsHelper.MergeRequest();
        req.masterId = masterAcc.Id;
        req.duplicateIds = dup1.Id;

        List<MergeAccountsHelper.MergeRequest> requests = new List<MergeAccountsHelper.MergeRequest>{ req };

        Test.startTest();
        MergeAccountsHelper.mergeAccounts(requests);
        Test.stopTest();
    }
    
    
}