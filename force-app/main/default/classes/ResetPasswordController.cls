public class ResetPasswordController {
    @InvocableMethod(label='Reset User Password and Send Email' description='Send a reset password email to a user.' category = 'User')
    public static List<User> sendPasswordsResetEmail(List<Id> userIds) {
        Boolean isAdmin = false;
        for(PermissionSetAssignment psa: [SELECT PermissionSet.PermissionsModifyAllData from PermissionSetAssignment Where AssigneeId =:UserInfo.getUserId()]){
            isAdmin = true;
        }
        
        List<User> users = [SELECT Id FROM User WHERE Id IN :userIds];
        Boolean sendUserEmail = true;
        if(!users.isEmpty()&& isAdmin){
            for(User user : users){
                System.ResetPasswordResult resetPWResult = System.resetPassword(user.Id, sendUserEmail);
            }
        }
        return users;
    }
}