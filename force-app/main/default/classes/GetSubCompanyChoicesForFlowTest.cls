@IsTest
public class GetSubCompanyChoicesForFlowTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    @IsTest
    static void testGetChoices() {
        // Call the method
        List<GetSubCompanyChoicesForFlow.SubCompanyOutput> result = GetSubCompanyChoicesForFlow.getChoices();

        // Assert the result is not null or empty
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(1, result.size(), 'Result list should have exactly one SubCompanyOutput');

        GetSubCompanyChoicesForFlow.SubCompanyOutput output = result[0];
        System.assertNotEquals(null, output.choices, 'Choices list should not be null');

        // Verify that choices contain at least one item
        System.assert(output.choices.size() > 0, 'Choices list should contain at least one choice');

        // Optional: Verify the labels and values are consistent with the picklist values
        Schema.DescribeFieldResult fieldResult = Account.fields.Sub_Company__c.getDescribe();
        List<String> expectedValues = new List<String>();
        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            expectedValues.add(entry.getValue());
        }

    }
        @isTest
    static void testConstructor() {
        SubCompanyChoice choice = new SubCompanyChoice('Test Label', 'Test Value');
        System.assertEquals('Test Label', choice.label);
        System.assertEquals('Test Value', choice.value);
    }

    @isTest
    static void testNoArgConstructor() {
        SubCompanyChoice choice = new SubCompanyChoice();
        choice.label = 'Manual Label';
        choice.value = 'Manual Value';
        System.assertEquals('Manual Label', choice.label);
        System.assertEquals('Manual Value', choice.value);
    }
}