public with sharing class BatchUpdateProductAssignedUsers implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext BC) {
        System.debug('>>> START: Fetching Product_Assigned_Users__c records');
        return Database.getQueryLocator([
            SELECT Id, Product__c, User__c, Allocated_Revenue__c
            FROM Product_Assigned_Users__c
            WHERE Product__c != null
            
        ]);
    }

    public void execute(Database.BatchableContext BC, List<SObject> scope) {
        System.debug('>>> EXECUTE: Processing ' + scope.size() + ' Product_Assigned_Users__c records');

        List<Product_Assigned_Users__c> assignedUsers = (List<Product_Assigned_Users__c>) scope;

        // Fetch all product target revenues
        List<Product_Target_Revenue__c> productTargetRevenues = [
            SELECT Id, Product__c, Revenue__c
            FROM Product_Target_Revenue__c
            WHERE Product__c != null
            AND Type__c = 'Year'
            AND Year__c = :Date.today().year()
        ];
        System.debug('>>> Retrieved ' + productTargetRevenues.size() + ' Product_Target_Revenue__c records');

        // Map Product__c to Revenue__c
        Map<Id, Decimal> productTargetRevenueMap = new Map<Id, Decimal>();
        for (Product_Target_Revenue__c productTargetRevenue : productTargetRevenues) {
            productTargetRevenueMap.put(productTargetRevenue.Product__c, productTargetRevenue.Revenue__c);
        }
        System.debug('>>> productTargetRevenueMap keys: ' + productTargetRevenueMap.keySet());

        // Count number of assigned users per product
        Map<Id, Decimal> productAssignedUsersMap = new Map<Id, Decimal>();
        for (Product_Assigned_Users__c user : assignedUsers) {
            if (!productAssignedUsersMap.containsKey(user.Product__c)) {
                productAssignedUsersMap.put(user.Product__c, 1);
            } else {
                productAssignedUsersMap.put(user.Product__c, productAssignedUsersMap.get(user.Product__c) + 1);
            }
        }
        System.debug('>>> productAssignedUsersMap: ' + productAssignedUsersMap);

        // Allocate revenue to each user
        for (Product_Assigned_Users__c user : assignedUsers) {
            Id productId = user.Product__c;
            Decimal revenue = productTargetRevenueMap.get(productId);
            Decimal userCount = productAssignedUsersMap.get(productId);

            if (revenue != null && userCount != null && userCount != 0) {
                Decimal allocated = revenue / userCount;
                user.Allocated_Revenue__c = allocated;
                System.debug('>>> User ID: ' + user.Id + ', Product ID: ' + productId + ', Revenue: ' + revenue + ', Users: ' + userCount + ', Allocated: ' + allocated);
            } else {
                System.debug('!!! Missing data for user ID: ' + user.Id + ', cannot allocate revenue');
            }
        }

        // Update records
        try {
            update assignedUsers;
            System.debug('>>> Updated ' + assignedUsers.size() + ' Product_Assigned_Users__c records successfully');
        } catch (DmlException ex) {
            System.debug('!!! DML Exception: ' + ex.getMessage());
        }
    }

    public void finish(Database.BatchableContext BC) {
        System.debug('>>> FINISH: BatchUpdateProductAssignedUsers job completed');
        AllocateAccountRevenueBatch b = new AllocateAccountRevenueBatch(); 
        
        Id batchId = Database.executeBatch(b, 200);
    }
}