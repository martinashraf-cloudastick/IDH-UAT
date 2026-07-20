public class AccountHelperClass {
    // Get Region values
    public Static List<String> getRegionsValuesIntoList(){
        List<String> RegionsValuesList= new List<String>();
        Schema.DescribeFieldResult fieldResult = Account.Region__c.getDescribe();
        List<Schema.PicklistEntry> ple = fieldResult.getPicklistValues();
        for( Schema.PicklistEntry pickListVal : ple){
            RegionsValuesList.add(pickListVal.getLabel());
        }
        return RegionsValuesList;
        
    }
    // Get Sub-Company values
    public Static List<String> getSubCompanyValuesIntoList(){
        List<String> SubCompanyValuesList= new List<String>();
        Schema.DescribeFieldResult fieldResult = Account.Sub_Company__c.getDescribe();
        List<Schema.PicklistEntry> ple = fieldResult.getPicklistValues();
        for( Schema.PicklistEntry pickListVal : ple){
            SubCompanyValuesList.add(pickListVal.getLabel());
        }
        return SubCompanyValuesList;
    }
    
    public static void createChildAccounts(List<Account> newList) {
        List<Account> regionAccountsToInsert = new List<Account>();
        List<Account> subcompanyAccountsToInsert = new List<Account>();
        
        List<String> regions = AccountHelperClass.getRegionsValuesIntoList();
        List<String> subCompanies = AccountHelperClass.getSubCompanyValuesIntoList();
        
        Map<String, Account> regionAccounts = new Map<String, Account>();
        
        // Loop through corporate accounts
        for (Account corpAcc : newList) {
            if (corpAcc.AccountType__c == 'Corporate Lead') {
                
                // Create regional accounts
                for (String region : regions) {
                    Account regionAcc = new Account(
                        Name = corpAcc.Name + ' - ' + region,
                    ParentId = corpAcc.Id,
                    Region__c = region
                        );
                    
                    regionAccountsToInsert.add(regionAcc);
                }
                
            }
        }
        
        if(regionAccountsToInsert.size() > 0){
            Insert regionAccountsToInsert;
            
            for(Account acc : regionAccountsToInsert){
                regionAccounts.put(acc.Id, acc);
            }
            
            // Create Sub-Company Accounts under each region
            Map<String, Account> subCompanyAccounts = new Map<String, Account>();
            System.debug('key set : ' + regionAccounts.keySet());
            
            for (String key : regionAccounts.keySet()) {
                for (String subCompany : subCompanies) {
                    Account subCompanyAcc = new Account(
                        Name = regionAccounts.get(key).Name + ' - ' + subCompany,
                    ParentId = regionAccounts.get(key).Id //regionAcc.Id
                        );
                    subcompanyAccountsToInsert.add(subCompanyAcc);
                    //subCompanyAccounts.put(subCompanyAcc.Sub_Company__c, subCompanyAcc);
                }
            }
            
            System.debug('subcompanyAccountsToInsert : ' + subcompanyAccountsToInsert);
            Insert subcompanyAccountsToInsert;
        }
        
    }
    
    
    /*  public static void AssignUserstoCorpAccounts(List<Account> newAccounts) {
        
        Set<String> activeRegions = new Set<String>();
        for (Active_Region__mdt meta : [
            SELECT MasterLabel, Active__c
            FROM Active_Region__mdt
            WHERE Active__c = true
        ]) {
            activeRegions.add(meta.MasterLabel);
        }
        
        // Step 1: Collect all relevant territory names from Area or Region
        Set<String> territoryNames = new Set<String>();
        for (Account acc : newAccounts) {
            if (acc.AccountType__c == 'Corporate Lead') {
                if (acc.Area__c != null) {
                    territoryNames.add(acc.Area__c);
                } else if (acc.Region__c != null && activeRegions.contains(acc.Region__c)) {
                    territoryNames.add(acc.Region__c);
                }
            }
        }
        
        // Step 2: Fetch matching Territory2 records
        Map<String, Territory2> nameToTerritory = new Map<String, Territory2>();
        Set<Id> territoryIds = new Set<Id>();
        for (Territory2 t : [
            SELECT Id, Name, ForecastUserId
            FROM Territory2
            WHERE Name IN :territoryNames
        ]) {
            nameToTerritory.put(t.Name, t);
            territoryIds.add(t.Id);
        }
        
        // Step 3: Fetch UserTerritory2Associations for matched territories
        Map<Id, List<Id>> territoryToSalesReps = new Map<Id, List<Id>>();
        Set<Id> allUserIds = new Set<Id>();
        for (UserTerritory2Association uta : [
            SELECT UserId, Territory2Id, RoleInTerritory2
            FROM UserTerritory2Association
            WHERE Territory2Id IN :territoryIds
        ]) {
            if (!territoryToSalesReps.containsKey(uta.Territory2Id)) {
                territoryToSalesReps.put(uta.Territory2Id, new List<Id>());
            }
            territoryToSalesReps.get(uta.Territory2Id).add(uta.UserId);
            allUserIds.add(uta.UserId);
        }
        
        // Step 4: Add ForecastUserIds (Regional Managers)
        for (Territory2 t : nameToTerritory.values()) {
            if (t.ForecastUserId != null) {
                allUserIds.add(t.ForecastUserId);
            }
        }
        
        // Step 5: Query user names
        Map<Id, User> userIdToUser = new Map<Id, User>(
            [SELECT Id, Name FROM User WHERE Id IN :allUserIds]
            );
        
        List<UserTerritory2Association> UsersInterritories = [
            SELECT UserId, Territory2Id, RoleInTerritory2
            FROM UserTerritory2Association
            WHERE UserId IN :userIdToUser.keySet()
        ];
        
        List<ObjectTerritory2Association> associationsToCreate = new List<ObjectTerritory2Association>();
        List<Assigned_User__c> assignedUsersToCreate = new List<Assigned_User__c>();
        
        // Step 6: Loop through each Account and assign users
        for (Account acc : newAccounts) {
            if (acc.AccountType__c != 'Corporate Lead') continue;
            
            String territoryKey;
            if (acc.Area__c != null && nameToTerritory.containsKey(acc.Area__c)) {
                territoryKey = acc.Area__c;
            } else if (acc.Region__c != null && nameToTerritory.containsKey(acc.Region__c) && activeRegions.contains(acc.Region__c)) {
                territoryKey = acc.Region__c;
            } else {
                continue; // No valid territory found
            }
            
            Territory2 matchingTerritory = nameToTerritory.get(territoryKey);
            
            // Link Account to Territory2 via OT2A
            ObjectTerritory2Association ota = new ObjectTerritory2Association(
                ObjectId = acc.Id,
            Territory2Id = matchingTerritory.Id,
            AssociationCause = 'Territory2Manual'
                );
            associationsToCreate.add(ota);
            
            // Assign Sales Reps & Regional Managers
            for (UserTerritory2Association uta : UsersInterritories) {
                if (uta.Territory2Id != matchingTerritory.Id) continue;
                
                if (uta.RoleInTerritory2 == 'Sales Rep') {
                    assignedUsersToCreate.add(new Assigned_User__c(
                        User__c = uta.UserId,
                    Account__c = acc.Id,
                    Type__c = 'Sales Rep'
                        
                    ));
                } else if (uta.RoleInTerritory2 == 'Regional Manager') {
                    assignedUsersToCreate.add(new Assigned_User__c(
                        User__c = uta.UserId,
                    Account__c = acc.Id,
                    Type__c = 'Regional Manager'
                        ));
                }
            }
        }
        
        // Step 7: Insert OT2As and Assigned_User__c records
        if (!associationsToCreate.isEmpty()) {
            insert associationsToCreate;
        }
        
        if (!assignedUsersToCreate.isEmpty()) {
            insert assignedUsersToCreate;
        }
    }*/
    
    
    
    public static void handleAfterUpdate(List<Account> newAccounts, Map<Id, Account> oldMap) {
        List<Assigned_User__c> assignedUsersToCreate = new List<Assigned_User__c>();
        Set<Id> allUserIds = new Set<Id>();
        
        // Collect User Ids
        for (Account acc : newAccounts) {
            Account oldAcc = oldMap.get(acc.Id);
            if (acc.Key_Account_Manager__c != null &&
            (oldAcc == null || acc.Key_Account_Manager__c != oldAcc.Key_Account_Manager__c)) {
                allUserIds.add(acc.Key_Account_Manager__c);
            }
            
            if (acc.Handling_User__c != null &&
            (oldAcc == null || acc.Handling_User__c != oldAcc.Handling_User__c)) {
                allUserIds.add(acc.Handling_User__c);
            }
        }
        
        // Query user names
        Map<Id, User> userIdToUser = new Map<Id, User>(
            [SELECT Id, Name FROM User WHERE Id IN :allUserIds]
            );
        
        // create the assigned users
        for (Account acc : newAccounts) {
            Account oldAcc = oldMap.get(acc.Id);
            
            if (acc.Key_Account_Manager__c != null &&
            (oldAcc == null || acc.Key_Account_Manager__c != oldAcc.Key_Account_Manager__c)) {
                assignedUsersToCreate.add(new Assigned_User__c(
                    User__c = acc.Key_Account_Manager__c,
                Account__c = acc.Id,
                Type__c = 'Key Account Manager'
                    ));
            }
            
            if (acc.Handling_User__c != null &&
            (oldAcc == null || acc.Handling_User__c != oldAcc.Handling_User__c)) {
                assignedUsersToCreate.add(new Assigned_User__c(
                    User__c = acc.Handling_User__c,
                Account__c = acc.Id,
                Type__c = 'Handling User'
                    ));
            }
        }
        
        if (!assignedUsersToCreate.isEmpty()) {
            insert assignedUsersToCreate;
        }
    }
    
    public static void LMS_SendAccounts(List<Account> newAccounts,Map<Id, Account> oldMap) {
        List<Id> activeAccounts = new List<Id>();
        for(Account acc : newAccounts){
            if(oldMap.get(acc.id)!= null && (acc.Status__c == '-1' && oldMap.get(acc.id).Status__c != acc.Status__c && acc.AccountType__c == 'Dr Lead')){
                activeAccounts.add(acc.Id);
            }
        }
        if(activeAccounts.size()>0){
            LMS_SendAccountsFuture(activeAccounts);
        }
    }
    @future(callout=true)
    public static void LMS_SendAccountsFuture(List<Id> newAccounts) {
        List<Account> accounts = new List<Account>([SELECT Id,ID__c, Category__c,AccountType__c,Email__c,Contracted_Mobile__c,Phone,createdById ,Name,Company_key__c FROM Account WHERE Id IN :newAccounts]);
        LMS_SendAccountAPI.sendAccounts(accounts);
    }
    
    // === Company-specific target field mappings (used by applyCompanyTargetFields) ===
    
    // Maps company picklist value → field name prefix for granular target fields
    private static final Map<String, String> COMPANY_PREFIX = new Map<String, String>{
        'Al Borg'      => 'AlBorg',
        'Al Mokhtabar' => 'AlMokhtabar',
        'Borgscan'     => 'AlBorgScan'
    };
    
    // Maps Target_Details__c.RevenueType__c value → field name middle part
    private static final Map<String, String> REVTYPE_PART = new Map<String, String>{
        'Walkin'    => 'WalkIn',
        'Corporate' => 'Corporate'
    };
    
    // Maps Target_Details__c.TargetType__c value → granular field suffix
    private static final Map<String, String> TARGETTYPE_SUFFIX = new Map<String, String>{
        'Revenue' => 'RevenueTarget__c',
        'Tests'   => 'TestsTarget__c',
        'Visits'  => 'VisitsTarget__c'
    };
    
    // Maps company → TargetType → per-company total field API name (WalkIn + Corporate combined)
    private static final Map<String, Map<String, String>> COMPANY_TOTAL_FIELDS =
    new Map<String, Map<String, String>>{
        'Al Borg' => new Map<String, String>{
            'Revenue' => 'AlborgTarget__c',
            'Visits'  => 'AlBorg_Number_of_Visits_Target__c',
            'Tests'   => 'AlBorg_Number_of_Tests_Target__c'
        },
        'Al Mokhtabar' => new Map<String, String>{
            'Revenue' => 'AlMokhtabarTarget__c',
            'Visits'  => 'AlMokhtabar_Number_of_visits_Target__c',
            'Tests'   => 'AlMokhtabar_Number_of_Tests_Target__c'
        },
        'Borgscan' => new Map<String, String>{
            'Revenue' => 'AlBorgscanTarget__c',
            'Visits'  => 'AlBorgscan_Number_of_Visits_Target__c',
            'Tests'   => 'AlBorgscan_Number_of_Tests_Target__c'
        }
    };
    
    /**
     * Returns the monthly portion of a yearly target amount for the given month index.
     * Months 1–11 receive floor(yearly/12); month 12 absorbs the rounding remainder.
     */
    private static Decimal getMonthAmount(Decimal yearlyAmount, Integer month) {
        Decimal base = (yearlyAmount / 12).setScale(2, RoundingMode.FLOOR);
        return (month < 12) ? base : yearlyAmount - (base * 11);
    }
    
    /**
     * Populates sub-company-specific target fields on an ATR record.
     *
     * For Year records  : pass monthIndex = null  → uses the full yearly amount per field.
     * For Month records : pass monthIndex = 1..12 → applies monthly distribution per field.
     *
     * Fields set per eligible company:
     *   Granular        — e.g. AlBorgWalkInRevenueTarget__c, AlBorgCorporateTestsTarget__c
     *   Per-company totals — e.g. AlborgTarget__c, AlBorg_Number_of_Visits_Target__c
     *   Target__c       — grand total revenue across all companies (WalkIn + Corporate)
     */
    private static void applyCompanyTargetFields(
        AccountTargetRevenue__c rec,
    List<String> companies,
    String cls,
    String accType,
    String category,
    Map<String, Decimal> targetKeyToAmount,
    Integer monthIndex
    ) {
        System.debug('applyCompanyTargetFields START - companies: ' + companies + ', monthIndex: ' + monthIndex);
        
        List<String> revTypes    = new List<String>{ 'Walkin', 'Corporate' };
        List<String> targetTypes = new List<String>{ 'Revenue', 'Tests', 'Visits' };
        Decimal grandTotalRevenue = 0;
        
        for (String rawCo : companies) {
            String co     = rawCo.trim();
            String prefix = COMPANY_PREFIX.get(co);
            if (prefix == null) {
                System.debug('applyCompanyTargetFields - Unknown company, skipping: ' + co);
                continue;
            }
            Map<String, String> totalFieldMap = COMPANY_TOTAL_FIELDS.get(co);
            
            for (String tt : targetTypes) {
                Decimal companyTtTotal = 0;
                
                for (String rt : revTypes) {
                    // Lookup key: uses Category when present, empty string when null (matches 5-part key for Dr Leads)
                    String catPart = (category != null) ? category : '';
                    String lookupKey = co + '|' + cls + '|' + accType + '|' + catPart + '|' + rt + '|' + tt;
                    Decimal yearlyAmt = targetKeyToAmount.containsKey(lookupKey)
                        ? targetKeyToAmount.get(lookupKey)
                        : 0;
                    
                    // Compute field value: full yearly amount (Year record) or monthly slice (Month record)
                    Decimal fieldValue = (monthIndex == null)
                        ? yearlyAmt
                        : getMonthAmount(yearlyAmt, monthIndex);
                    
                    // Set granular field: e.g. AlBorgWalkInRevenueTarget__c
                    String granularField = prefix + REVTYPE_PART.get(rt) + TARGETTYPE_SUFFIX.get(tt);
                    rec.put(granularField, fieldValue);
                    System.debug('applyCompanyTargetFields - ' + granularField + ' = ' + fieldValue);
                    
                    companyTtTotal += fieldValue;
                }
                
                // Set per-company total field: e.g. AlborgTarget__c (WalkIn + Corporate)
                if (totalFieldMap != null && totalFieldMap.containsKey(tt)) {
                    rec.put(totalFieldMap.get(tt), companyTtTotal);
                    System.debug('applyCompanyTargetFields - ' + totalFieldMap.get(tt) + ' = ' + companyTtTotal);
                }
                
                if (tt == 'Revenue') {
                    grandTotalRevenue += companyTtTotal;
                }
            }
        }
        
        // Overall Target__c = grand total revenue across all companies
        rec.put('Target__c', grandTotalRevenue);
        System.debug('applyCompanyTargetFields END - Target__c = ' + grandTotalRevenue);
    }
    
    /**
     * Creates initial AccountTargetRevenue__c records (1 Year + 12 Month records) upon Account creation.
     *
     * Non-Branch Standard Accounts:
     *   - Condition A (AccountType__c != 'Dr Lead'): uses Sub_Company__c as the single company.
     *   - Condition B (AccountType__c == 'Dr Lead'): iterates over List_of_IDH_companies__c (multi-select).
     *   - Populates granular Revenue/Tests/Visits target fields per company and revenue type.
     *   - Populates per-company total fields (e.g. AlborgTarget__c).
     *   - Target__c = grand total revenue across all applicable companies.
     *
     * Branch Accounts: All records initialized to 0.
     * Month 12 absorbs the rounding remainder per field to ensure exact yearly sums.
     */
    public static void createInitialTargetRevenues(List<Account> newAccounts) {
        System.debug('createInitialTargetRevenues START - record count: ' + newAccounts.size());
        
        // Step 1: Query for Branch RecordType
        Set<Id> branchRecordTypeIds = new Set<Id>();
        for (RecordType rt : [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND DeveloperName = 'Branch']) {
            branchRecordTypeIds.add(rt.Id);
        }
        System.debug('createInitialTargetRevenues - branchRecordTypeIds: ' + branchRecordTypeIds);
        
        // Step 2: Separate Branch from Standard accounts; collect query dimension sets
        List<Account> standardAccounts = new List<Account>();
        List<Account> branchAccounts   = new List<Account>();
        Set<String> subCompanies = new Set<String>();
        Set<String> classes      = new Set<String>();
        Set<String> accountTypes = new Set<String>();
        Set<String> categories   = new Set<String>();
        
        for (Account acc : newAccounts) {
            Boolean isBranch = branchRecordTypeIds.contains(acc.RecordTypeId);
            if (isBranch) {
                branchAccounts.add(acc);
            } else {
                standardAccounts.add(acc);
                // Condition B: Dr Lead — companies from multi-select picklist
                if (acc.AccountType__c == 'Dr Lead') {
                    if (acc.List_of_IDH_companies__c != null) {
                        for (String co : acc.List_of_IDH_companies__c.split(';')) {
                            subCompanies.add(co.trim());
                        }
                    }
                } else {
                    // Condition A: Non-Dr — single Sub_Company__c
                    if (acc.Sub_Company__c != null) subCompanies.add(acc.Sub_Company__c);
                }
                if (acc.Class__c       != null) classes.add(acc.Class__c);
                if (acc.AccountType__c != null) accountTypes.add(acc.AccountType__c);
                if (acc.Category__c    != null) categories.add(acc.Category__c);
            }
        }
        System.debug('createInitialTargetRevenues - standardAccounts: ' + standardAccounts.size() + ', branchAccounts: ' + branchAccounts.size());
        
        // Step 3: Query Target_Details__c for ALL revenue and target types; build 6-part key map
        // Key: Company|Class|AccountType|Category|RevenueType|TargetType
        Map<String, Decimal> targetKeyToAmount = new Map<String, Decimal>();
        
        if (!standardAccounts.isEmpty()) {
            List<Target_Details__c> targetDetails = [
                SELECT SubCompany__c, Class__c, AccountType__c, Category__c,
                       RevenueType__c, TargetType__c, Average_Target__c
                FROM Target_Details__c
                WHERE SubCompany__c  IN :subCompanies
                  AND Class__c       IN :classes
                  AND AccountType__c IN :accountTypes
            ];
            
            for (Target_Details__c td : targetDetails) {
                Decimal amt = td.Average_Target__c != null ? td.Average_Target__c : 0;
                
                // 6-part key (for accounts WITH Category — exact match)
                String key6 = td.SubCompany__c + '|' + td.Class__c + '|' + td.AccountType__c + '|'
                    + td.Category__c + '|' + td.RevenueType__c + '|' + td.TargetType__c;
                Decimal current6 = targetKeyToAmount.containsKey(key6) ? targetKeyToAmount.get(key6) : 0;
                targetKeyToAmount.put(key6, current6 + amt);
                
                // 5-part key (for Dr Leads WITHOUT Category — sum across categories)
                String key5 = td.SubCompany__c + '|' + td.Class__c + '|' + td.AccountType__c + '|'
                    + '' + '|' + td.RevenueType__c + '|' + td.TargetType__c;
                Decimal current5 = targetKeyToAmount.containsKey(key5) ? targetKeyToAmount.get(key5) : 0;
                targetKeyToAmount.put(key5, current5 + amt);
            }
            System.debug('createInitialTargetRevenues - targetKeyToAmount size: ' + targetKeyToAmount.size());
        }
        
        // Step 4: Build and insert all Year records (standard + branch) in 1 DML
        List<AccountTargetRevenue__c> yearRecordsToInsert = new List<AccountTargetRevenue__c>();
        Integer currentYear     = System.today().year();
        String  currentYearName = String.valueOf(currentYear);
        
        Map<Integer, String> monthNames = new Map<Integer, String>{
            1  => 'January',  2  => 'February', 3  => 'March',
            4  => 'April',    5  => 'May',       6  => 'June',
            7  => 'July',     8  => 'August',    9  => 'September',
            10 => 'October',  11 => 'November',  12 => 'December'
        };
        
        // Standard accounts — populate granular target fields via helper
        for (Account acc : standardAccounts) {
            // Resolve applicable companies
            List<String> companies;
            if (acc.AccountType__c == 'Dr Lead') {
                companies = acc.List_of_IDH_companies__c != null
                    ? acc.List_of_IDH_companies__c.split(';')
                    : new List<String>();
            } else {
                companies = acc.Sub_Company__c != null
                ? new List<String>{ acc.Sub_Company__c }
                : new List<String>();
            }
            System.debug('createInitialTargetRevenues - Account ' + acc.Id + ' companies: ' + companies);
            
            AccountTargetRevenue__c yearRec = new AccountTargetRevenue__c(
                Name                 = currentYearName,
            Account__c           = acc.Id,
            Type__c              = 'Year',
            Year__c              = currentYear,
            Is_Branch_Revenue__c = false
                );
            applyCompanyTargetFields(
                yearRec, companies, acc.Class__c, acc.AccountType__c, acc.Category__c,
            targetKeyToAmount, null
                );
            yearRecordsToInsert.add(yearRec);
        }
        
        // Branch accounts — all targets 0
        for (Account acc : branchAccounts) {
            yearRecordsToInsert.add(new AccountTargetRevenue__c(
                Name                 = currentYearName,
            Account__c           = acc.Id,
            Type__c              = 'Year',
            Year__c              = currentYear,
            Target__c            = 0,
            Is_Branch_Revenue__c = true
                ));
        }
        
        // Insert all Year records
        if (!yearRecordsToInsert.isEmpty()) {
            try {
                insert yearRecordsToInsert;
                System.debug('createInitialTargetRevenues - Inserted ' + yearRecordsToInsert.size() + ' Year records');
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'createInitialTargetRevenues ERROR on Year insert: ' + e.getMessage() + ' | ' + e.getStackTraceString());
                return;
            }
        }
        
        // Step 5: Map Account ID → Year record for linking Month records
        Map<Id, AccountTargetRevenue__c> accountIdToYearRecord = new Map<Id, AccountTargetRevenue__c>();
        for (AccountTargetRevenue__c yearRec : yearRecordsToInsert) {
            accountIdToYearRecord.put(yearRec.Account__c, yearRec);
        }
        
        // Step 6: Build all Month records (standard + branch)
        List<AccountTargetRevenue__c> monthRecordsToInsert = new List<AccountTargetRevenue__c>();
        
        // Standard accounts: distribute each field's yearly amount across 12 months
        for (Account acc : standardAccounts) {
            List<String> companies;
            if (acc.AccountType__c == 'Dr Lead') {
                companies = acc.List_of_IDH_companies__c != null
                    ? acc.List_of_IDH_companies__c.split(';')
                    : new List<String>();
            } else {
                companies = acc.Sub_Company__c != null
                ? new List<String>{ acc.Sub_Company__c }
                : new List<String>();
            }
            
            AccountTargetRevenue__c yearRecord = accountIdToYearRecord.get(acc.Id);
            
            for (Integer month = 1; month <= 12; month++) {
                AccountTargetRevenue__c monthRec = new AccountTargetRevenue__c(
                    Name                      = monthNames.get(month),
                Account__c                = acc.Id,
                Type__c                   = 'Month',
                Year__c                   = currentYear,
                Month__c                  = month,
                Is_Branch_Revenue__c      = false,
                Yearly_Account_Revenue__c = yearRecord != null ? yearRecord.Id : null
                    );
                applyCompanyTargetFields(
                    monthRec, companies, acc.Class__c, acc.AccountType__c, acc.Category__c,
                targetKeyToAmount, month
                    );
                monthRecordsToInsert.add(monthRec);
            }
        }
        
        // Branch accounts: 12 zero-value month records
        for (Account acc : branchAccounts) {
            AccountTargetRevenue__c yearRecord = accountIdToYearRecord.get(acc.Id);
            for (Integer month = 1; month <= 12; month++) {
                monthRecordsToInsert.add(new AccountTargetRevenue__c(
                    Name                      = monthNames.get(month),
                Account__c                = acc.Id,
                Type__c                   = 'Month',
                Year__c                   = currentYear,
                Month__c                  = month,
                Target__c                 = 0,
                Is_Branch_Revenue__c      = true,
                Yearly_Account_Revenue__c = yearRecord != null ? yearRecord.Id : null
                    ));
            }
        }
        
        // Step 7: Insert all Month records
        if (!monthRecordsToInsert.isEmpty()) {
            try {
                insert monthRecordsToInsert;
                System.debug('createInitialTargetRevenues END - Inserted ' + monthRecordsToInsert.size() + ' Month records');
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'createInitialTargetRevenues ERROR on Month insert: ' + e.getMessage() + ' | ' + e.getStackTraceString());
            }
        }
    }
    
}