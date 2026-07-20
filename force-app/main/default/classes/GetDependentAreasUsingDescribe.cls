public class GetDependentAreasUsingDescribe {

    @InvocableMethod(label='Get Dependent Area Values Using Describe Serialization')
    public static List<AreaOutput> getAreas(List<RegionInput> inputs) {
        List<AreaOutput> results = new List<AreaOutput>();

        if (inputs == null || inputs.isEmpty()) {
            return results;
        }

        String selectedRegion = inputs[0].region;

        Map<String, List<String>> dependencyMap = HL_FieldDescribeUtil.getDependentOptionsImpl(
            Account.Area__c,
            Account.Region__c
        );

        List<AreaChoiceDTO> choices = new List<AreaChoiceDTO>();

        if (dependencyMap.containsKey(selectedRegion)) {
            for (String area : dependencyMap.get(selectedRegion)) {
                AreaChoiceDTO choice = new AreaChoiceDTO();
                choice.label = area;
                choice.value = area;
                choices.add(choice);
            }
        }

        AreaOutput out = new AreaOutput();
        out.choices = choices;
        results.add(out);

        return results;
    }

    public class RegionInput {
        @InvocableVariable(label='Region')
        public String region;
    }

    public class AreaOutput {
        @InvocableVariable(label='Choices')
        public List<AreaChoiceDTO> choices;
    }
}