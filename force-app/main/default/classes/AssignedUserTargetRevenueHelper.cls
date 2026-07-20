public class AssignedUserTargetRevenueHelper {
    
    public static void handleAssingedUserTargetRevenueRollUp(List<AssignedUserTargetRevenue__c> newRecords,
    Map<Id, AssignedUserTargetRevenue__c> oldMap) {
        Set<Id> parentIds= new Set<Id>();
        Map<Id,List<AssignedUserTargetRevenue__c>> assingedUserMap = new  Map<Id,List<AssignedUserTargetRevenue__c>>();
        for(AssignedUserTargetRevenue__c rec : newRecords){
            if(rec.Type__c == 'Month' && rec.Assigned_User_Target_Revenue__c != null){
                Id parent = rec.Assigned_User_Target_Revenue__c ;
                if(parentIds.contains(parent)){
                    assingedUserMap.get(parent).add(rec);
                }else {
                    parentIds.add(parent);
                    assingedUserMap.put(parent,new List<AssignedUserTargetRevenue__c>{rec});
                }
            }
        }
        if(parentIds.isEmpty()){
            System.debug('Not Records Found');
            return ;
        }
        List<AssignedUserTargetRevenue__c> parentRecords =
            [SELECT Id , Assigned_User_Target_Revenue__c , Total_Revenue_Calculated__c,
        Assigned_User__c , Walkin_Revenue__c , Corporate_Revenue__c  , NumberofTests__c,NumberofVisits__c,AlMokhtabarNumberofTests__c,AlMokhtabarNumberofvisits__c,
        AlBorgNumberofVisits__c,AlBorgNumberofTests__c,AlBorgscanNumberofTests__c,AlBorgscanNumberofVisits__c,
        AlBorg_Revenue__c , AlMokhtabar_Revenue__c , AlBorgscan_Revenue__c , Year__c ,Month__c ,Type__c
        FROM AssignedUserTargetRevenue__c WHERE Id IN :parentIds And Type__c = 'Year'];
        
        
        /*
        The use of diff() and safe() may seem a bit abstract at first, but they significantly reduce repetitive code.
            
        For example:
            walkin += diff(safe(child.Walkin_Revenue__c), safe(oldChild != null ? oldChild.Walkin_Revenue__c : null));
        
        This line calculates the difference between the new and old Walkin revenue values:
            - safe() ensures null values are treated as 0 to avoid null pointer exceptions.
            - diff() subtracts the old value from the new one.
            - We first check if oldChild exists in the map before accessing its field.
            
         */
        
        for(AssignedUserTargetRevenue__c parent : parentRecords){
            List<AssignedUserTargetRevenue__c> children = assingedUserMap.get(parent.Id);
            
            if(children == null || children.isEmpty()) continue ;
            Decimal walkin = safe(parent.Walkin_Revenue__c);
            Decimal corporate = safe(parent.Corporate_Revenue__c);
            Decimal alborg = safe(parent.AlBorg_Revenue__c);
            Decimal almokhtabar = safe(parent.AlMokhtabar_Revenue__c);
            Decimal alborgscan = safe(parent.AlBorgscan_Revenue__c);
            Decimal totalRevenue = safe(parent.Total_Revenue_Calculated__c);
            Decimal numberOfTests = safe(parent.NumberofTests__c);
            Decimal numberOfVisits = safe(parent.NumberofVisits__c);
            Decimal alMokhtabarNumberOfTests = safe(parent.AlMokhtabarNumberofTests__c);
            Decimal alMokhtabarNumberOfVisits = safe(parent.AlMokhtabarNumberofvisits__c);
            Decimal alBorgNumberOfTests = safe(parent.AlBorgNumberofTests__c);
            Decimal alBorgNumberOfVisits = safe(parent.AlBorgNumberofVisits__c);
            Decimal alBorgscanNumberOfTests = safe(parent.AlBorgscanNumberofTests__c);
            Decimal alBorgscanNumberOfVisits = safe(parent.AlBorgscanNumberofVisits__c);
            
            for(AssignedUserTargetRevenue__c child : children){
                AssignedUserTargetRevenue__c oldChild = oldMap.get(child.Id);
                walkin += diff(safe(child.Walkin_Revenue__c), safe(oldChild != null ? oldChild.Walkin_Revenue__c : null));
                corporate += diff(safe(child.Corporate_Revenue__c),   safe(oldChild != null ? oldChild.Corporate_Revenue__c : null));
                alborg += diff(safe(child.AlBorg_Revenue__c),      safe(oldChild != null ? oldChild.AlBorg_Revenue__c : null));
                almokhtabar += diff(safe(child.AlMokhtabar_Revenue__c), safe(oldChild != null ? oldChild.AlMokhtabar_Revenue__c : null));
                alborgscan  += diff(safe(child.AlBorgscan_Revenue__c),  safe(oldChild != null ? oldChild.AlBorgscan_Revenue__c : null));
                numberOfTests += diff(safe(child.NumberofTests__c), safe(oldChild != null ? oldChild.NumberofTests__c : null));
                numberOfVisits += diff(safe(child.NumberofVisits__c), safe(oldChild != null ? oldChild.NumberofVisits__c : null));
                alMokhtabarNumberOfTests += diff(safe(child.AlMokhtabarNumberofTests__c), safe(oldChild != null ? oldChild.AlMokhtabarNumberofTests__c : null));
                alMokhtabarNumberOfVisits += diff(safe(child.AlMokhtabarNumberofvisits__c), safe(oldChild != null ? oldChild.AlMokhtabarNumberofvisits__c : null));
                alBorgNumberOfTests += diff(safe(child.AlBorgNumberofTests__c), safe(oldChild != null ? oldChild.AlBorgNumberofTests__c : null));
                alBorgNumberOfVisits += diff(safe(child.AlBorgNumberofVisits__c), safe(oldChild != null ? oldChild.AlBorgNumberofVisits__c : null));
                alBorgscanNumberOfTests += diff(safe(child.AlBorgscanNumberofTests__c), safe(oldChild != null ? oldChild.AlBorgscanNumberofTests__c : null));
                alBorgscanNumberOfVisits += diff(safe(child.AlBorgscanNumberofVisits__c), safe(oldChild != null ? oldChild.AlBorgscanNumberofVisits__c : null));
            }
            parent.Walkin_Revenue__c = walkin;
            parent.Corporate_Revenue__c = corporate;
            parent.AlBorg_Revenue__c = alborg;
            parent.AlMokhtabar_Revenue__c = almokhtabar;
            parent.AlBorgscan_Revenue__c  = alborgscan;
            parent.NumberofTests__c = numberOfTests ;
            parent.NumberofVisits__c = numberOfVisits ;
            parent.AlMokhtabarNumberofTests__c = alMokhtabarNumberOfTests ;
            parent.AlMokhtabarNumberofvisits__c = alMokhtabarNumberOfVisits ;
            parent.AlBorgNumberofTests__c = alBorgNumberOfTests ;
            parent.AlBorgNumberofVisits__c = alBorgNumberOfVisits ;
            parent.AlBorgscanNumberofTests__c = alBorgscanNumberOfTests ;
            parent.AlBorgscanNumberofVisits__c = alBorgscanNumberOfVisits ;
            parent.Total_Revenue_Calculated__c = walkin + corporate + alborg + almokhtabar + alborgscan ;
        }
        try {
            update parentRecords;
            System.debug('Parent year Updated ! ');
        } catch (Exception e) {
            System.debug('Error while Updaing parent year -> '+ e.getMessage());
        }
        
    }
    public static Decimal diff(Decimal newValue , Decimal oldValue){
        return newValue - oldValue ;
    }
    public static Decimal safe(Decimal value) {
        return value != null ? value : 0;
    }
}