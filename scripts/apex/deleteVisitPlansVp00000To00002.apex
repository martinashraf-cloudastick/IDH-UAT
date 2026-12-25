List<Id> planIds = new List<Id>{
    'a31NM00WI34w2yyYMA',
    'a31NM00WLDsfsw0Y2A',
    'a31NM00Wcu0gkNYYEY'
};
List<Visit_Plan_Item__c> items = [
    SELECT Id
    FROM Visit_Plan_Item__c
    WHERE Visit_Plan__c IN :planIds
];
System.debug('Deleting Visit_Plan_Item__c count: ' + items.size());
delete items;
List<Visit_Plan__c> plans = [SELECT Id, Name FROM Visit_Plan__c WHERE Id IN :planIds];
System.debug('Deleting Visit_Plan__c: ' + plans);
delete plans;
