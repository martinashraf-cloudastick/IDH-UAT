Id repId = '005a3000000koCUAAY'; // Nayer Salib
DateTime novStart = DateTime.newInstanceGmt(2026, 11, 1, 0, 0, 0);
DateTime novEnd = DateTime.newInstanceGmt(2026, 11, 30, 23, 59, 59);
List<Visit__c> visits = [
    SELECT Id, Name, Account__c, Visit_Date__c
    FROM Visit__c
    WHERE
        Assigned_To__c = :repId
        AND Visit_Type__c = 'Planned (Automatically)'
        AND Visit_Date__c >= :novStart
        AND Visit_Date__c <= :novEnd
];
System.debug('Deleting Visit__c count: ' + visits.size());
delete visits;
