public class AreaChoiceDTO {
    @AuraEnabled
    public String label;

    @AuraEnabled
    public String value;
    
    public AreaChoiceDTO() {}

    
       public AreaChoiceDTO(String label, String value) {
        this.label = label;
        this.value = value;
    }
}