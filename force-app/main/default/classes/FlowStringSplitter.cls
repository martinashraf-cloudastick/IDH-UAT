public class FlowStringSplitter {
    
    @InvocableMethod(label='Split Semicolon String')
    public static List<List<String>> split(List<String> inputs) {
        List<String> results = new List<String>();

        for (String input : inputs) {
            if (String.isNotBlank(input)) {
                for (String val : input.split(';')) {
                    results.add(val.trim());
                }
            }
        }

        // Wrap the results inside another list
        return new List<List<String>> { results };
    }
}