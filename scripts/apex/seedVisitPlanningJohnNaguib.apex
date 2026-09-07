Id johnId = [SELECT Id FROM User WHERE Username = 'johnnaguib8@gmail.com.devm' LIMIT 1].Id;
Id managerId = [SELECT Id FROM User WHERE Username = 'mostafa.fekry@almokhtabar.com.devm' LIMIT 1].Id;

update new User(
  Id = johnId,
  Company__c = 'Al Mokhtabar',
  ManagerId = managerId
);

List<Map<String, String>> seeds = new List<Map<String, String>>{
  new Map<String, String>{
    'extId' => 'VPN_TEST_001',
    'name' => 'Test Planning Account',
    'type' => 'Dr Lead',
    'region' => 'Cairo',
    'area' => 'Maadi'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_002',
    'name' => 'Mohamed Aly Private Clinic - Hurghada',
    'type' => 'Dr Lead',
    'region' => 'Red Sea',
    'area' => 'Hurghada'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_003',
    'name' => 'Al Salam Medical Center - Giza',
    'type' => 'Dr Lead',
    'region' => 'Giza',
    'area' => 'Dokki'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_004',
    'name' => '19011 Pharmacy - Sadat City',
    'type' => 'Dr Lead',
    'region' => 'Menofia',
    'area' => 'Sadat'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_005',
    'name' => 'Dr. Noha Hassan Clinic - Nasr City',
    'type' => 'Dr Lead',
    'region' => 'Cairo',
    'area' => 'Nasr City'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_006',
    'name' => 'Cleopatra Hospital - Heliopolis',
    'type' => 'Dr Lead',
    'region' => 'Cairo',
    'area' => 'Heliopolis'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_007',
    'name' => 'El Borg Labs Branch - Alexandria',
    'type' => 'Dr Lead',
    'region' => 'Alexandria',
    'area' => 'Smouha'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_008',
    'name' => 'Family Care Clinic - 6th October',
    'type' => 'Dr Lead',
    'region' => 'Giza',
    'area' => '6th October'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_009',
    'name' => 'Royal Scan Center - New Cairo',
    'type' => 'Dr Lead',
    'region' => 'Cairo',
    'area' => 'New Cairo'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_010',
    'name' => 'Green Pharmacy - Zamalek',
    'type' => 'Dr Lead',
    'region' => 'Cairo',
    'area' => 'Zamalek'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_011',
    'name' => 'Dr. Karim Fertility Center - Mohandessin',
    'type' => 'Dr Lead',
    'region' => 'Giza',
    'area' => 'Mohandessin'
  },
  new Map<String, String>{
    'extId' => 'VPN_TEST_012',
    'name' => 'Delta Medical Hub - Mansoura',
    'type' => 'Dr Lead',
    'region' => 'Dakahlia',
    'area' => 'Mansoura'
  }
};

Set<String> extIds = new Set<String>();
for (Map<String, String> seed : seeds) {
  extIds.add(seed.get('extId'));
}

Map<String, Account> accountsByExtId = new Map<String, Account>();
for (Account existing : [
  SELECT Id, External_Id__c
  FROM Account
  WHERE External_Id__c IN :extIds
]) {
  accountsByExtId.put(existing.External_Id__c, existing);
}

List<Account> accountsToInsert = new List<Account>();
for (Map<String, String> seed : seeds) {
  if (accountsByExtId.containsKey(seed.get('extId'))) {
    continue;
  }
  accountsToInsert.add(
    new Account(
      Name = seed.get('name'),
      AccountType__c = seed.get('type'),
      External_Id__c = seed.get('extId')
    )
  );
}
if (!accountsToInsert.isEmpty()) {
  insert accountsToInsert;
  for (Account acc : accountsToInsert) {
    accountsByExtId.put(acc.External_Id__c, acc);
  }
}

Map<Id, Assigned_User__c> auByAccountId = new Map<Id, Assigned_User__c>();
for (Assigned_User__c au : [
  SELECT Id, Account__c, Status__c, Company__c
  FROM Assigned_User__c
  WHERE User__c = :johnId AND Account__c IN :accountsByExtId.values()
]) {
  auByAccountId.put(au.Account__c, au);
}

List<Assigned_User__c> auToInsert = new List<Assigned_User__c>();
List<Assigned_User__c> auToUpdate = new List<Assigned_User__c>();
for (Account acc : accountsByExtId.values()) {
  if (auByAccountId.containsKey(acc.Id)) {
    Assigned_User__c au = auByAccountId.get(acc.Id);
    au.Status__c = 'Active';
    au.Company__c = 'Al Mokhtabar';
    auToUpdate.add(au);
  } else {
    auToInsert.add(
      new Assigned_User__c(
        User__c = johnId,
        Account__c = acc.Id,
        Status__c = 'Active',
        Company__c = 'Al Mokhtabar'
      )
    );
  }
}
if (!auToInsert.isEmpty()) {
  insert auToInsert;
}
if (!auToUpdate.isEmpty()) {
  update auToUpdate;
  AssignedUserVisitsSyncService.syncFromAssignedUsers(auToUpdate);
}

Integer auvCount = [SELECT COUNT() FROM Assigned_User_Visits__c WHERE User__c = :johnId];
System.debug('Seed complete. John AUV count: ' + auvCount);
