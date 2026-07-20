public class SubCompanyChoice {
    
    @AuraEnabled
    public String label;
    @AuraEnabled
    public String value;
    
    public SubCompanyChoice(){}
    
    public SubCompanyChoice(String label, String value){
        this.label = label; 
        this.value = value;
    }
}