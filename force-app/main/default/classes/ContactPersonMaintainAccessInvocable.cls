public with sharing class ContactPersonMaintainAccessInvocable {
    private static final Set<String> MAINTAIN_PROFILES = new Set<String>{
        'System Administrator',
        'Commercial Planning'
    };

    public class Response {
        @InvocableVariable(label = 'Allowed' required = true)
        public Boolean allowed;
    }

    @InvocableMethod(
        label = 'Can Maintain Contact Person Details'
        description = 'True for Commercial Planning, System Administrator, or Contact Person Details Maintain permission set.'
    )
    public static List<Response> checkAccess() {
        Response response = new Response();
        response.allowed = canMaintainContactPersonDetails();
        return new List<Response>{ response };
    }

    public static Boolean canMaintainContactPersonDetails() {
        return isAllowed();
    }

    private static Boolean isAllowed() {
        if (MAINTAIN_PROFILES.contains(currentProfileName())) {
            return true;
        }
        Integer assignments = [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
            AND PermissionSet.Name = 'Contact_Person_Details_Maintain'
        ];
        return assignments > 0;
    }

    private static String currentProfileName() {
        return [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1].Profile.Name;
    }
}