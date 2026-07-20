@IsTest
public class FlowStringSplitterTest {

    @TestSetup
    static void makeData(){
        TestDataFactory.createCustomSettings(true);
    }
    
    @IsTest
    static void testSplitWithValidInput() {
        List<String> inputs = new List<String>{ 'apple; banana ; cherry' };
        List<List<String>> result = FlowStringSplitter.split(inputs);

        System.assertEquals(1, result.size(), 'There should be one list returned.');
        List<String> splitList = result[0];

        System.assertEquals(3, splitList.size(), 'Split list should have 3 elements.');
        System.assertEquals('apple', splitList[0]);
        System.assertEquals('banana', splitList[1]);
        System.assertEquals('cherry', splitList[2]);
    }

    @IsTest
    static void testSplitWithEmptyAndNullInputs() {
        List<String> inputs = new List<String>{ '', null, 'one;two' };
        List<List<String>> result = FlowStringSplitter.split(inputs);

        System.assertEquals(1, result.size(), 'There should be one list returned.');
        List<String> splitList = result[0];

        System.assertEquals(2, splitList.size(), 'Split list should have 2 elements from valid input.');
        System.assertEquals('one', splitList[0]);
        System.assertEquals('two', splitList[1]);
    }

    @IsTest
    static void testSplitWithNoSemicolon() {
        List<String> inputs = new List<String>{ 'singleword' };
        List<List<String>> result = FlowStringSplitter.split(inputs);

        System.assertEquals(1, result.size(), 'There should be one list returned.');
        List<String> splitList = result[0];

        System.assertEquals(1, splitList.size(), 'Split list should have 1 element.');
        System.assertEquals('singleword', splitList[0]);
    }
}