/**
 * UAT: seed Mokhtabar month ATR for MAGO (plan month M uses ATR months M-1 vs M-2).
 * Covers Aug–Oct 2026 plans via Jun–Sep ATR for Mohamed Sliem demo accounts.
 *
 * Run: sf apex run --target-org uat --file scripts/apex/seedMagoRevenueUatMohamedSliem.apex
 */
Id repUserId = [
    SELECT Id
    FROM User
    WHERE Username = 'mohamed.sliem@idhcorp.com.uat'
    LIMIT 1
]
.Id;

Integer revenueYear = 2026;
Integer accountLimit = 25;

try {
    ValidationBypass__c bypass = ValidationBypass__c.getOrgDefaults();
    if (bypass == null) {
        bypass = new ValidationBypass__c();
    }
    bypass.Bypass__c = true;
    upsert bypass;
} catch (Exception e) {
    System.debug('ValidationBypass not set: ' + e.getMessage());
}

List<Assigned_User__c> assignments = [
    SELECT Account__c, Account__r.AccountType__c
    FROM Assigned_User__c
    WHERE User__c = :repUserId AND Status__c = 'Active' AND Account__c != NULL
    ORDER BY Account__r.Name
    LIMIT :accountLimit
];

Set<Id> accountIds = new Set<Id>();
for (Assigned_User__c au : assignments) {
    accountIds.add(au.Account__c);
}

Map<String, Map<Integer, AccountTargetRevenue__c>> atrByAccountMonth = new Map<String, Map<Integer, AccountTargetRevenue__c>>();
for (AccountTargetRevenue__c atr : [
    SELECT
        Id,
        Account__c,
        Month__c,
        AlMokhtabarCorporateRevenue__c,
        AlMokhtabarWalkInRevenue__c,
        AlMokhtabar_Revenue__c
    FROM AccountTargetRevenue__c
    WHERE
        Account__c IN :accountIds
        AND Type__c = 'Month'
        AND Year__c = :revenueYear
        AND Month__c IN (6, 7, 8, 9)
]) {
    String accountKey = String.valueOf(atr.Account__c);
    if (!atrByAccountMonth.containsKey(accountKey)) {
        atrByAccountMonth.put(accountKey, new Map<Integer, AccountTargetRevenue__c>());
    }
    atrByAccountMonth.get(accountKey).put((Integer) atr.Month__c, atr);
}

List<AccountTargetRevenue__c> toUpdate = new List<AccountTargetRevenue__c>();
Integer index = 0;
for (Assigned_User__c au : assignments) {
    String accountKey = String.valueOf(au.Account__c);
    Map<Integer, AccountTargetRevenue__c> byMonth = atrByAccountMonth.get(accountKey);
    if (byMonth == null) {
        index++;
        continue;
    }

    Boolean walkIn = VisitPlanMagoService.isWalkInAccountType(au.Account__r.AccountType__c);
    Decimal junAmount = 6500 + (index * 300);
    Decimal julAmount = junAmount * (1.07 + (Math.mod(index, 3) * 0.01));
    Decimal augAmount = julAmount * (1.08 + (Math.mod(index, 4) * 0.02));
    Decimal sepAmount = augAmount * (1.06 + (Math.mod(index, 3) * 0.02));

    Map<Integer, Decimal> amountByMonth = new Map<Integer, Decimal>{
        6 => junAmount.setScale(2),
        7 => julAmount.setScale(2),
        8 => augAmount.setScale(2),
        9 => sepAmount.setScale(2)
    };

    for (Integer monthNum : amountByMonth.keySet()) {
        AccountTargetRevenue__c row = byMonth.get(monthNum);
        if (row == null) {
            continue;
        }
        Decimal amount = amountByMonth.get(monthNum);
        if (walkIn) {
            row.AlMokhtabarWalkInRevenue__c = amount;
        } else {
            row.AlMokhtabarCorporateRevenue__c = amount;
        }
        row.AlMokhtabar_Revenue__c = amount;
        toUpdate.add(row);
    }
    index++;
}

if (!toUpdate.isEmpty()) {
    update toUpdate;
}

System.debug(
    'Seeded Jun–Sep MAGO revenue for ' +
        assignments.size() +
        ' accounts (' +
        toUpdate.size() +
        ' ATR rows).'
);
