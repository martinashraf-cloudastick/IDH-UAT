public class GetSubCompanyChoicesForFlow {

    @InvocableMethod(label='Get Sub-Company Choices for Flow')
    public static List<SubCompanyOutput> getChoices() {
        List<SubCompanyChoice> choices = new List<SubCompanyChoice>();

        Schema.DescribeFieldResult fieldResult = Account.fields.Sub_Company__c.getDescribe();
        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            SubCompanyChoice choice = new SubCompanyChoice();
            choice.label = entry.getLabel();
            choice.value = entry.getValue();
            choices.add(choice);
        }

        SubCompanyOutput output = new SubCompanyOutput();
        output.choices = choices;
        
        List<SubCompanyOutput> result = new List<SubCompanyOutput>();
        result.add(output);
        
        return result;
        
    }

    public class SubCompanyOutput {
        @InvocableVariable(label='Choices')
        public List<SubCompanyChoice> choices;
    }
}