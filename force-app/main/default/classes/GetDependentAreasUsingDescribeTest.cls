@isTest
private class GetDependentAreasUsingDescribeTest {
    
    
    @IsTest
    static void testGetAreas() {
        List<GetDependentAreasUsingDescribe.RegionInput> inputs = new List<GetDependentAreasUsingDescribe.RegionInput>();
        GetDependentAreasUsingDescribe.RegionInput input = new GetDependentAreasUsingDescribe.RegionInput();
        input.region = 'Cairo';
        inputs.add(input);
        
        Test.startTest();
        List<GetDependentAreasUsingDescribe.AreaOutput> results = GetDependentAreasUsingDescribe.getAreas(inputs);
        Test.stopTest();
        
    }
    @isTest
    static void testConstructor() {
        AreaChoiceDTO dto = new AreaChoiceDTO('Test Label', 'Test Value');
        System.assertEquals('Test Label', dto.label);
        System.assertEquals('Test Value', dto.value);
    }
    
    
    
}