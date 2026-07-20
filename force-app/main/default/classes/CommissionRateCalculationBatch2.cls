/**
 * @description BATCH 1 of 2 — Commission Rate Calculation
 *
 *              Responsibilities:
 *                1. Aggregate each user's performance stats (revenue, targets, visits)
 *                   across their assigned accounts using a heap-safe SOQL for-loop.
 *                2. Derive per-user AM and PM commission rates + growth modifiers and
 *                   store them in a UserRatePayload DTO.
 *                3. On finish(), pass the fully-built Map<Id, UserRatePayload> to
 *                   CommissionAmountUpdateBatch for the final commission computation
 *                   and all AUTR field writes.
 *
 *              Implements Database.Stateful so that the rateMap instance variable
 *              accumulates correctly across all execute() transaction chunks.
 *              This batch performs zero DML — all AUTR updates happen in Batch 2.
 */
global with sharing class CommissionRateCalculationBatch2 implements Database.Batchable<sObject>, Database.Stateful, Schedulable {
    
    public Integer currentYear;
    public Integer currentMonth;
    
    // Caches to prevent repeated queries inside loops
    public Map<String, Commission_Settings__c> commissionSettingsByBusiness = new Map<String, Commission_Settings__c>();
    public Map<String, Decimal>               companySettingsMap            = new Map<String, Decimal>();
    
    // Stateful accumulator — survives across execute() transaction boundaries
    private Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>();
    
    // --------------------------------------------------------------------------------
    // CONSTRUCTORS & INITIALIZATION
    // --------------------------------------------------------------------------------
    
    public CommissionRateCalculationBatch2() {
        this(null, null);
    }
    
    public CommissionRateCalculationBatch2(Integer year, Integer month) {
        if (year == null || month == null) {
            Date today  = Date.today();
            currentMonth = today.month();
            currentYear  = today.year();
        } else {
            currentMonth = month;
            currentYear  = year;
        }
        loadSettings();
    }
    
    private void loadSettings() {
        // 1. Load Commission Settings with related schemes
        List<Commission_Settings__c> settingsList = [
            SELECT Id, Business__c,
                (SELECT Id, Role__c, AMCommissionRate__c, PMCommissionRate__c,
                        Commission_Rate__r.Rate__c
                 FROM Commission_Schemes__r
                 ORDER BY Commission_Rate__r.Rate__c DESC),
                (SELECT Id, Growth_Percentage__c, AMGrowthPercentage__c, PMGrowthPercentage__c,
                        Rate__c, CommissionRate__c,
                        VisitsAchieved__c, CommissionRate__r.Rate__c
                 FROM Growth_Rate_Schemes__r
                 ORDER BY CommissionRate__r.Rate__c DESC)
            FROM Commission_Settings__c
            WHERE Active__c = True
        ];
        
        for (Commission_Settings__c cs : settingsList) {
            commissionSettingsByBusiness.put(cs.Business__c, cs);
        }
        
        // 2. Load Company Settings for Visit Targets
        Map<String, CompanySettings__mdt> allSettings = CompanySettings__mdt.getAll();
        for (CompanySettings__mdt setting : allSettings.values()) {
            if (setting.percentageAchieved__c != null) {
                companySettingsMap.put(setting.UserCompany__c, setting.percentageAchieved__c / 100);
            }
        }
    }
    
    // --------------------------------------------------------------------------------
    // BATCH START — Query Users
    // --------------------------------------------------------------------------------
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        System.debug('Starting CommissionRateCalculationBatch for ' + currentMonth + '/' + currentYear);
        
        String query =
            'SELECT Id, Name, Company__c, BusinessSegment__c, ' +
            'ManagerId, Manager.Profile.Name ' +
            'FROM User ' +
            'WHERE IsActive = TRUE';
        
        return Database.getQueryLocator(query);
    }
    
    // --------------------------------------------------------------------------------
    // BATCH EXECUTE — Scope is Users
    // --------------------------------------------------------------------------------
    
    public void execute(Database.BatchableContext BC, List<User> scopeUsers) {
        // 1. Build User Map for quick access
        Map<Id, User> usersMap      = new Map<Id, User>(scopeUsers);
        Set<Id>       scopeUserIds  = usersMap.keySet();
        
        // 2. INVERTED MAPPING: Account ID → List of Users in this scope
        Map<Id, List<User>> accountToUsersMap  = new Map<Id, List<User>>();
        Set<Id>             allRelevantAccountIds = new Set<Id>();
        
        List<Assigned_User__c> assignments = [
            SELECT User__c, Account__c, Type__c
            FROM Assigned_User__c
            WHERE User__c IN :scopeUserIds
              AND Account__c != null
              AND Status__c = 'Active'
        ];
        
        Map<Id, String> userRoleMap = new Map<Id, String>();
        
        for (Assigned_User__c au : assignments) {
            if (!accountToUsersMap.containsKey(au.Account__c)) {
                accountToUsersMap.put(au.Account__c, new List<User>());
            }
            if (usersMap.containsKey(au.User__c)) {
                accountToUsersMap.get(au.Account__c).add(usersMap.get(au.User__c));
            }
            allRelevantAccountIds.add(au.Account__c);
            if (!userRoleMap.containsKey(au.User__c) && au.Type__c != null) {
                userRoleMap.put(au.User__c, au.Type__c);
            }
        }
        
        // 3. INITIALIZE STATS CONTAINERS — one empty bucket per user
        Map<Id, UserPerformanceStats> userStats = new Map<Id, UserPerformanceStats>();
        for (User u : scopeUsers) {
            userStats.put(u.Id, new UserPerformanceStats());
        }
        
        // 4. STREAM & ACCUMULATE (Heap-Safe SOQL For-Loop)
        //    Records are discarded from memory immediately after processing.
        if (!allRelevantAccountIds.isEmpty()) {
            for (AccountTargetRevenue__c atr : [
                SELECT Id, Account__c,
                       Total_Revenue_Calculated__c, MTDTotalTargetCalculated__c,
                       Total_Visits_Calculated__c, MTDTotalVisitsTargetCalculated__c,
                       AlBorg_Revenue__c, MTDAlBorgTarget__c,
                       AlBorgNumberofVisits__c, MTDAlBorgVisitsTarget__c,
                       AlBorgWalkInRevenue__c, MTDAlBorgWalkInRevenueTarget__c,
                       AlBorgWalkInVisits__c, MTDAlBorgWalkInVisitsTarget__c,
                       AlBorgCorporateRevenue__c, MTDAlBorgCorporateRevenueTarget__c,
                       AlBorgCorporateVisits__c, MTDAlBorgCorporateVisitsTarget__c,
                       AlMokhtabar_Revenue__c, MTDAlMokhtabarTarget__c,
                       AlMokhtabarNumberofvisits__c, MTDAlMokhtabarVisitsTarget__c,
                       AlMokhtabarWalkInRevenue__c, MTDAlMokhtabarWalkInRevenueTarget__c,
                       AlMokhtabarWalkInVisits__c, MTDAlMokhtabarWalkInVisitsTarget__c,
                       AlMokhtabarCorporateRevenue__c, MTDAlMokhtabarCorporateRevenueTarget__c,
                       AlMokhtabarCorporateVisits__c, MTDAlMokhtabarCorporateVisitsTarget__c,
                       AlBorgscan_Revenue__c, MTDAlBorgScanTarget__c,
                       AlBorgscanNumberofVisits__c, MTDAlBorgScanVisitsTarget__c,
                       AlBorgScanWalkInRevenue__c, MTDAlBorgScanWalkInRevenueTarget__c,
                       AlBorgScanWalkInVisits__c, MTDAlBorgScanWalkInVisitsTarget__c,
                       AlBorgScanCorporateRevenue__c, MTDAlBorgScanCorporateRevenueTarget__c,
                       AlBorgScanCorporateVisits__c, MTDAlBorgScanCorporateVisitsTarget__c,
                       Walkin_Revenue__c, MTDWalkinTarget__c,
                       Corporate_Revenue__c, MTDCorporateTargetc__c
                FROM AccountTargetRevenue__c
                WHERE Account__c IN :allRelevantAccountIds
                  AND Month__c = :currentMonth
                  AND Year__c  = :currentYear
            ]) {
                List<User> usersForThisAccount = accountToUsersMap.get(atr.Account__c);
                if (usersForThisAccount != null) {
                    for (User u : usersForThisAccount) {
                        UserPerformanceStats stats = userStats.get(u.Id);
                        if (stats != null) {
                            aggregateStats(stats, atr, u.Company__c);
                        }
                    }
                }
            }
        }
        
        // 5. BUILD RATE PAYLOADS — no AUTR DML; all AUTR writes happen in CommissionAmountUpdateBatch
        for (Id uid : userStats.keySet()) {
            if (rateMap.containsKey(uid)) continue;
            
            User                 u     = usersMap.get(uid);
            UserPerformanceStats stats = userStats.get(uid);
            
            if (u == null || u.BusinessSegment__c == null
            || !commissionSettingsByBusiness.containsKey(u.BusinessSegment__c)) {
                continue;
            }
            
            Commission_Settings__c settings = commissionSettingsByBusiness.get(u.BusinessSegment__c);
            String                 role     = userRoleMap.get(uid);
            
            rateMap.put(uid, buildUserRatePayload(u, stats, settings, role));
        }
    }
    
    // --------------------------------------------------------------------------------
    // BATCH FINISH — Chain to Batch 2
    // --------------------------------------------------------------------------------
    
    public void finish(Database.BatchableContext BC) {
        System.debug('CommissionRateCalculationBatch finished. Passing ' + rateMap.size() + ' users with AM/PM percentages to CommissionAmountUpdateBatch.');
        
        if(!Test.isRunningTest()){
            Database.executeBatch(
                new CommissionAmountUpdateBatch2(currentYear, currentMonth, rateMap, commissionSettingsByBusiness),
            200
                );
        }
    }
    
    // --------------------------------------------------------------------------------
    // PAYLOAD BUILDER
    // --------------------------------------------------------------------------------
    
    /**
     * Derives both AM and PM commission rates + growth modifiers for a user
     * and packages them into a UserRatePayload DTO.
     */
    public UserRatePayload buildUserRatePayload(
        User u, UserPerformanceStats stats,
    Commission_Settings__c settings, String role) {
        
        UserRatePayload p = new UserRatePayload();
        p.company = u.Company__c;
        
        if (u.Company__c == 'IDH') {
            // Per-company achievement ratios
            p.achAlBorg      = safeDiv(stats.revByCompany.get('Al Borg'),      stats.tgtByCompany.get('Al Borg'));
            p.achAlMokhtabar = safeDiv(stats.revByCompany.get('Al Mokhtabar'), stats.tgtByCompany.get('Al Mokhtabar'));
            p.achBorgscan    = safeDiv(stats.revByCompany.get('Borgscan'),     stats.tgtByCompany.get('Borgscan'));
            
            // Per-company visit achievement ratios
            p.visAchAlBorg      = safeDiv(stats.visByCompany.get('Al Borg'),      stats.visTgtByCompany.get('Al Borg'));
            p.visAchAlMokhtabar = safeDiv(stats.visByCompany.get('Al Mokhtabar'), stats.visTgtByCompany.get('Al Mokhtabar'));
            p.visAchBorgscan    = safeDiv(stats.visByCompany.get('Borgscan'),     stats.visTgtByCompany.get('Borgscan'));
            
            // Per-company WalkIn/Corporate achievement ratios — drive BOTH rate AND growth lookups
            // (AM = corporate channel, PM = walk-in channel). Promoted from locals to payload fields
            // so they can be persisted to AUTR by CommissionAmountUpdateBatch.stageIDHDisplayFields.
            p.achCorpAlBorg      = safeDiv(stats.corpRevByCompany.get('Al Borg'),        stats.corpTgtByCompany.get('Al Borg'));
            p.achWalkAlBorg      = safeDiv(stats.walkinRevByCompany.get('Al Borg'),      stats.walkinTgtByCompany.get('Al Borg'));
            p.achCorpAlMokhtabar = safeDiv(stats.corpRevByCompany.get('Al Mokhtabar'),   stats.corpTgtByCompany.get('Al Mokhtabar'));
            p.achWalkAlMokhtabar = safeDiv(stats.walkinRevByCompany.get('Al Mokhtabar'), stats.walkinTgtByCompany.get('Al Mokhtabar'));
            p.achCorpBorgscan    = safeDiv(stats.corpRevByCompany.get('Borgscan'),       stats.corpTgtByCompany.get('Borgscan'));
            p.achWalkBorgscan    = safeDiv(stats.walkinRevByCompany.get('Borgscan'),     stats.walkinTgtByCompany.get('Borgscan'));
            
            p.visAchCorpAlBorg      = safeDiv(stats.corpVisByCompany.get('Al Borg'),        stats.corpVisTgtByCompany.get('Al Borg'));
            p.visAchWalkAlBorg      = safeDiv(stats.walkinVisByCompany.get('Al Borg'),      stats.walkinVisTgtByCompany.get('Al Borg'));
            p.visAchCorpAlMokhtabar = safeDiv(stats.corpVisByCompany.get('Al Mokhtabar'),   stats.corpVisTgtByCompany.get('Al Mokhtabar'));
            p.visAchWalkAlMokhtabar = safeDiv(stats.walkinVisByCompany.get('Al Mokhtabar'), stats.walkinVisTgtByCompany.get('Al Mokhtabar'));
            p.visAchCorpBorgscan    = safeDiv(stats.corpVisByCompany.get('Borgscan'),       stats.corpVisTgtByCompany.get('Borgscan'));
            p.visAchWalkBorgscan    = safeDiv(stats.walkinVisByCompany.get('Borgscan'),     stats.walkinVisTgtByCompany.get('Borgscan'));
            
            Boolean corpVisAlB = checkVisit(stats.corpVisByCompany.get('Al Borg'), stats.corpVisTgtByCompany.get('Al Borg'), 'Al Borg');
            Boolean walkVisAlB = checkVisit(stats.walkinVisByCompany.get('Al Borg'), stats.walkinVisTgtByCompany.get('Al Borg'), 'Al Borg');
            Boolean corpVisAlM = checkVisit(stats.corpVisByCompany.get('Al Mokhtabar'), stats.corpVisTgtByCompany.get('Al Mokhtabar'), 'Al Mokhtabar');
            Boolean walkVisAlM = checkVisit(stats.walkinVisByCompany.get('Al Mokhtabar'), stats.walkinVisTgtByCompany.get('Al Mokhtabar'), 'Al Mokhtabar');
            Boolean corpVisBs  = checkVisit(stats.corpVisByCompany.get('Borgscan'), stats.corpVisTgtByCompany.get('Borgscan'), 'Borgscan');
            Boolean walkVisBs  = checkVisit(stats.walkinVisByCompany.get('Borgscan'), stats.walkinVisTgtByCompany.get('Borgscan'), 'Borgscan');
            
            // AM rate uses corporate achievement; PM rate uses walk-in achievement.
            // (Was previously p.achAlBorg / p.achAlMokhtabar / p.achBorgscan — combined achievement —
            //  which over-rewarded users whose total clears the tier threshold but whose channel splits do not.)
            p.amRateAlBorg      = getRate(settings.Commission_Schemes__r, p.achCorpAlBorg,      role, true);
            p.pmRateAlBorg      = getRate(settings.Commission_Schemes__r, p.achWalkAlBorg,      role, false);
            p.amRateAlMokhtabar = getRate(settings.Commission_Schemes__r, p.achCorpAlMokhtabar, role, true);
            p.pmRateAlMokhtabar = getRate(settings.Commission_Schemes__r, p.achWalkAlMokhtabar, role, false);
            p.amRateBorgscan    = getRate(settings.Commission_Schemes__r, p.achCorpBorgscan,    role, true);
            p.pmRateBorgscan    = getRate(settings.Commission_Schemes__r, p.achWalkBorgscan,    role, false);
            
            // Growth modifiers — AM uses Corporate achievement, PM uses WalkIn achievement (same payload fields)
            p.growthAMAlBorg      = getGrowth(settings.Growth_Rate_Schemes__r, p.achCorpAlBorg,      corpVisAlB, true);
            p.growthPMAlBorg      = getGrowth(settings.Growth_Rate_Schemes__r, p.achWalkAlBorg,      walkVisAlB, false);
            p.growthAMAlMokhtabar = getGrowth(settings.Growth_Rate_Schemes__r, p.achCorpAlMokhtabar, corpVisAlM, true);
            p.growthPMAlMokhtabar = getGrowth(settings.Growth_Rate_Schemes__r, p.achWalkAlMokhtabar, walkVisAlM, false);
            p.growthAMBorgscan    = getGrowth(settings.Growth_Rate_Schemes__r, p.achCorpBorgscan,    corpVisBs,  true);
            p.growthPMBorgscan    = getGrowth(settings.Growth_Rate_Schemes__r, p.achWalkBorgscan,    walkVisBs,  false);
            
            System.debug('[CommissionRate] User ' + u.Id + ' (IDH)'
                + '\n  Al Borg:      amRate=' + p.amRateAlBorg + ' (corpAch=' + p.achCorpAlBorg + ')'
                + ', pmRate=' + p.pmRateAlBorg + ' (walkAch=' + p.achWalkAlBorg + ')'
                + ', amGrowth=' + p.growthAMAlBorg + ', pmGrowth=' + p.growthPMAlBorg
                + '\n  Al Mokhtabar: amRate=' + p.amRateAlMokhtabar + ' (corpAch=' + p.achCorpAlMokhtabar + ')'
                + ', pmRate=' + p.pmRateAlMokhtabar + ' (walkAch=' + p.achWalkAlMokhtabar + ')'
                + ', amGrowth=' + p.growthAMAlMokhtabar + ', pmGrowth=' + p.growthPMAlMokhtabar
                + '\n  Borgscan:     amRate=' + p.amRateBorgscan + ' (corpAch=' + p.achCorpBorgscan + ')'
                + ', pmRate=' + p.pmRateBorgscan + ' (walkAch=' + p.achWalkBorgscan + ')'
                + ', amGrowth=' + p.growthAMBorgscan + ', pmGrowth=' + p.growthPMBorgscan);
            
        } else {
            // Compute split achievements first — they drive BOTH rate and growth lookups now.
            p.achCorpSingle = safeDiv(stats.totalCorpRevenue,   stats.totalCorpTarget);
            p.achWalkSingle = safeDiv(stats.totalWalkinRevenue, stats.totalWalkinTarget);
            
            // Skip if both channel targets are zero — nothing to compute. (Previous early-exit checked
            // stats.totalTarget which on AUTR is a different field than the channel targets and could
            // be zero even when one channel had a real target.)
            if ((stats.totalCorpTarget == null || stats.totalCorpTarget == 0)
            && (stats.totalWalkinTarget == null || stats.totalWalkinTarget == 0)) {
                return p;
            }
            
            p.achSingle    = safeDiv(stats.totalRevenue, stats.totalTarget);
            p.visAchSingle = safeDiv(stats.totalVisits,  stats.totalVisitsTarget);
            p.visAchCorpSingle = safeDiv(stats.totalCorpVisits, stats.totalCorpVisitsTarget);
            p.visAchWalkSingle = safeDiv(stats.totalWalkinVisits, stats.totalWalkinVisitsTarget);
            
            Boolean isCorpVisAchieved = checkVisit(stats.totalCorpVisits, stats.totalCorpVisitsTarget, u.Company__c);
            Boolean isWalkVisAchieved = checkVisit(stats.totalWalkinVisits, stats.totalWalkinVisitsTarget, u.Company__c);
            
            // AM rate uses corporate achievement; PM rate uses walk-in achievement.
            // (Was previously p.achSingle — combined — which over-rewarded users whose total clears
            //  the tier threshold but whose channel splits do not.)
            p.amRateSingle    = getRate(settings.Commission_Schemes__r, p.achCorpSingle, role, true);
            p.pmRateSingle    = getRate(settings.Commission_Schemes__r, p.achWalkSingle, role, false);
            
            // Growth modifiers use matching channel visit qualification: AM/corporate, PM/walk-in.
            p.growthAMSingle  = getGrowth(settings.Growth_Rate_Schemes__r, p.achCorpSingle, isCorpVisAchieved, true);
            p.growthPMSingle  = getGrowth(settings.Growth_Rate_Schemes__r, p.achWalkSingle, isWalkVisAchieved, false);
            
            System.debug('[CommissionRate] User ' + u.Id + ' (' + u.Company__c + ')'
                + '\n  amRate=' + p.amRateSingle + ' (corpAch=' + p.achCorpSingle + ')'
                + ', pmRate=' + p.pmRateSingle + ' (walkAch=' + p.achWalkSingle + ')'
                + ', amGrowth=' + p.growthAMSingle + ', pmGrowth=' + p.growthPMSingle);
        }
        
        return p;
    }
    
    // --------------------------------------------------------------------------------
    // AGGREGATION LOGIC
    // --------------------------------------------------------------------------------
    
    private void aggregateStats(UserPerformanceStats stats, AccountTargetRevenue__c atr, String company) {
        if (company == 'IDH') {
            stats.totalRevenue      += nvl(atr.Total_Revenue_Calculated__c);
            stats.totalTarget       += nvl(atr.MTDTotalTargetCalculated__c);
            stats.totalVisits       += nvl(atr.Total_Visits_Calculated__c);
            stats.totalVisitsTarget += nvl(atr.MTDTotalVisitsTargetCalculated__c);
            
            stats.revByCompany.put('Al Borg',      stats.revByCompany.get('Al Borg')      + nvl(atr.AlBorg_Revenue__c));
            stats.tgtByCompany.put('Al Borg',      stats.tgtByCompany.get('Al Borg')      + nvl(atr.MTDAlBorgTarget__c));
            stats.visByCompany.put('Al Borg',      stats.visByCompany.get('Al Borg')      + nvl(atr.AlBorgNumberofVisits__c));
            stats.visTgtByCompany.put('Al Borg',   stats.visTgtByCompany.get('Al Borg')   + nvl(atr.MTDAlBorgVisitsTarget__c));
            stats.walkinRevByCompany.put('Al Borg', stats.walkinRevByCompany.get('Al Borg') + nvl(atr.AlBorgWalkInRevenue__c));
            stats.walkinTgtByCompany.put('Al Borg', stats.walkinTgtByCompany.get('Al Borg') + nvl(atr.MTDAlBorgWalkInRevenueTarget__c));
            stats.corpRevByCompany.put('Al Borg',   stats.corpRevByCompany.get('Al Borg')   + nvl(atr.AlBorgCorporateRevenue__c));
            stats.corpTgtByCompany.put('Al Borg',   stats.corpTgtByCompany.get('Al Borg')   + nvl(atr.MTDAlBorgCorporateRevenueTarget__c));
            stats.walkinVisByCompany.put('Al Borg',    stats.walkinVisByCompany.get('Al Borg')    + nvl(atr.AlBorgWalkInVisits__c));
            stats.walkinVisTgtByCompany.put('Al Borg', stats.walkinVisTgtByCompany.get('Al Borg') + nvl(atr.MTDAlBorgWalkInVisitsTarget__c));
            stats.corpVisByCompany.put('Al Borg',      stats.corpVisByCompany.get('Al Borg')      + nvl(atr.AlBorgCorporateVisits__c));
            stats.corpVisTgtByCompany.put('Al Borg',   stats.corpVisTgtByCompany.get('Al Borg')   + nvl(atr.MTDAlBorgCorporateVisitsTarget__c));
            
            stats.revByCompany.put('Al Mokhtabar',    stats.revByCompany.get('Al Mokhtabar')    + nvl(atr.AlMokhtabar_Revenue__c));
            stats.tgtByCompany.put('Al Mokhtabar',    stats.tgtByCompany.get('Al Mokhtabar')    + nvl(atr.MTDAlMokhtabarTarget__c));
            stats.visByCompany.put('Al Mokhtabar',    stats.visByCompany.get('Al Mokhtabar')    + nvl(atr.AlMokhtabarNumberofvisits__c));
            stats.visTgtByCompany.put('Al Mokhtabar', stats.visTgtByCompany.get('Al Mokhtabar') + nvl(atr.MTDAlMokhtabarVisitsTarget__c));
            stats.walkinRevByCompany.put('Al Mokhtabar', stats.walkinRevByCompany.get('Al Mokhtabar') + nvl(atr.AlMokhtabarWalkInRevenue__c));
            stats.walkinTgtByCompany.put('Al Mokhtabar', stats.walkinTgtByCompany.get('Al Mokhtabar') + nvl(atr.MTDAlMokhtabarWalkInRevenueTarget__c));
            stats.corpRevByCompany.put('Al Mokhtabar',   stats.corpRevByCompany.get('Al Mokhtabar')   + nvl(atr.AlMokhtabarCorporateRevenue__c));
            stats.corpTgtByCompany.put('Al Mokhtabar',   stats.corpTgtByCompany.get('Al Mokhtabar')   + nvl(atr.MTDAlMokhtabarCorporateRevenueTarget__c));
            stats.walkinVisByCompany.put('Al Mokhtabar',    stats.walkinVisByCompany.get('Al Mokhtabar')    + nvl(atr.AlMokhtabarWalkInVisits__c));
            stats.walkinVisTgtByCompany.put('Al Mokhtabar', stats.walkinVisTgtByCompany.get('Al Mokhtabar') + nvl(atr.MTDAlMokhtabarWalkInVisitsTarget__c));
            stats.corpVisByCompany.put('Al Mokhtabar',      stats.corpVisByCompany.get('Al Mokhtabar')      + nvl(atr.AlMokhtabarCorporateVisits__c));
            stats.corpVisTgtByCompany.put('Al Mokhtabar',   stats.corpVisTgtByCompany.get('Al Mokhtabar')   + nvl(atr.MTDAlMokhtabarCorporateVisitsTarget__c));
            
            stats.revByCompany.put('Borgscan',    stats.revByCompany.get('Borgscan')    + nvl(atr.AlBorgscan_Revenue__c));
            stats.tgtByCompany.put('Borgscan',    stats.tgtByCompany.get('Borgscan')    + nvl(atr.MTDAlBorgScanTarget__c));
            stats.visByCompany.put('Borgscan',    stats.visByCompany.get('Borgscan')    + nvl(atr.AlBorgscanNumberofVisits__c));
            stats.visTgtByCompany.put('Borgscan', stats.visTgtByCompany.get('Borgscan') + nvl(atr.MTDAlBorgScanVisitsTarget__c));
            stats.walkinRevByCompany.put('Borgscan', stats.walkinRevByCompany.get('Borgscan') + nvl(atr.AlBorgScanWalkInRevenue__c));
            stats.walkinTgtByCompany.put('Borgscan', stats.walkinTgtByCompany.get('Borgscan') + nvl(atr.MTDAlBorgScanWalkInRevenueTarget__c));
            stats.corpRevByCompany.put('Borgscan',   stats.corpRevByCompany.get('Borgscan')   + nvl(atr.AlBorgScanCorporateRevenue__c));
            stats.corpTgtByCompany.put('Borgscan',   stats.corpTgtByCompany.get('Borgscan')   + nvl(atr.MTDAlBorgScanCorporateRevenueTarget__c));
            stats.walkinVisByCompany.put('Borgscan',    stats.walkinVisByCompany.get('Borgscan')    + nvl(atr.AlBorgScanWalkInVisits__c));
            stats.walkinVisTgtByCompany.put('Borgscan', stats.walkinVisTgtByCompany.get('Borgscan') + nvl(atr.MTDAlBorgScanWalkInVisitsTarget__c));
            stats.corpVisByCompany.put('Borgscan',      stats.corpVisByCompany.get('Borgscan')      + nvl(atr.AlBorgScanCorporateVisits__c));
            stats.corpVisTgtByCompany.put('Borgscan',   stats.corpVisTgtByCompany.get('Borgscan')   + nvl(atr.MTDAlBorgScanCorporateVisitsTarget__c));
            
        } else if (company == 'Al Borg') {
            stats.totalRevenue      += nvl(atr.AlBorg_Revenue__c);
            stats.totalTarget       += nvl(atr.MTDAlBorgTarget__c);
            stats.totalVisits       += nvl(atr.AlBorgNumberofVisits__c);
            stats.totalVisitsTarget += nvl(atr.MTDAlBorgVisitsTarget__c);
            stats.totalWalkinRevenue += nvl(atr.AlBorgWalkInRevenue__c);
            stats.totalWalkinTarget  += nvl(atr.MTDAlBorgWalkInRevenueTarget__c);
            stats.totalCorpRevenue   += nvl(atr.AlBorgCorporateRevenue__c);
            stats.totalCorpTarget    += nvl(atr.MTDAlBorgCorporateRevenueTarget__c);
            stats.totalWalkinVisits       += nvl(atr.AlBorgWalkInVisits__c);
            stats.totalWalkinVisitsTarget += nvl(atr.MTDAlBorgWalkInVisitsTarget__c);
            stats.totalCorpVisits         += nvl(atr.AlBorgCorporateVisits__c);
            stats.totalCorpVisitsTarget   += nvl(atr.MTDAlBorgCorporateVisitsTarget__c);
            
        } else if (company == 'Al Mokhtabar') {
            stats.totalRevenue      += nvl(atr.AlMokhtabar_Revenue__c);
            stats.totalTarget       += nvl(atr.MTDAlMokhtabarTarget__c);
            stats.totalVisits       += nvl(atr.AlMokhtabarNumberofvisits__c);
            stats.totalVisitsTarget += nvl(atr.MTDAlMokhtabarVisitsTarget__c);
            stats.totalWalkinRevenue += nvl(atr.AlMokhtabarWalkInRevenue__c);
            stats.totalWalkinTarget  += nvl(atr.MTDAlMokhtabarWalkInRevenueTarget__c);
            stats.totalCorpRevenue   += nvl(atr.AlMokhtabarCorporateRevenue__c);
            stats.totalCorpTarget    += nvl(atr.MTDAlMokhtabarCorporateRevenueTarget__c);
            stats.totalWalkinVisits       += nvl(atr.AlMokhtabarWalkInVisits__c);
            stats.totalWalkinVisitsTarget += nvl(atr.MTDAlMokhtabarWalkInVisitsTarget__c);
            stats.totalCorpVisits         += nvl(atr.AlMokhtabarCorporateVisits__c);
            stats.totalCorpVisitsTarget   += nvl(atr.MTDAlMokhtabarCorporateVisitsTarget__c);
            
        } else if (company == 'Borgscan') {
            stats.totalRevenue      += nvl(atr.AlBorgscan_Revenue__c);
            stats.totalTarget       += nvl(atr.MTDAlBorgScanTarget__c);
            stats.totalVisits       += nvl(atr.AlBorgscanNumberofVisits__c);
            stats.totalVisitsTarget += nvl(atr.MTDAlBorgScanVisitsTarget__c);
            stats.totalWalkinRevenue += nvl(atr.AlBorgScanWalkInRevenue__c);
            stats.totalWalkinTarget  += nvl(atr.MTDAlBorgScanWalkInRevenueTarget__c);
            stats.totalCorpRevenue   += nvl(atr.AlBorgScanCorporateRevenue__c);
            stats.totalCorpTarget    += nvl(atr.MTDAlBorgScanCorporateRevenueTarget__c);
            stats.totalWalkinVisits       += nvl(atr.AlBorgScanWalkInVisits__c);
            stats.totalWalkinVisitsTarget += nvl(atr.MTDAlBorgScanWalkInVisitsTarget__c);
            stats.totalCorpVisits         += nvl(atr.AlBorgScanCorporateVisits__c);
            stats.totalCorpVisitsTarget   += nvl(atr.MTDAlBorgScanCorporateVisitsTarget__c);
        }
    }
    
    // --------------------------------------------------------------------------------
    // RATE SELECTION — Identical Threshold Logic, AM vs PM Controlled by isAM Flag
    // --------------------------------------------------------------------------------
    
    /**
     * @param isAM  true  → reads AMCommissionPercentage__c (non-Dr Lead accounts)
     *              false → reads PMCommissionPercentage__c (Dr Lead accounts)
     *
     * The threshold-matching algorithm is identical to the original getRate() in
     * CommissionMonthlyCalculationBatch — only the percentage field differs.
     */
    private Decimal getRate(List<Commission_Scheme__c> schemes, Decimal ach, String role, Boolean isAM) {
        if (schemes == null) return 0;
        
        Decimal highestQualifyingThreshold = -1;
        Decimal finalCommissionRate        = 0;
        
        for (Commission_Scheme__c s : schemes) {
            if (s.Role__c == role && s.Commission_Rate__r != null && s.Commission_Rate__r.Rate__c != null) {
                
                Decimal threshold = s.Commission_Rate__r.Rate__c / 100;
                
                if (threshold <= ach && threshold > highestQualifyingThreshold) {
                    highestQualifyingThreshold = threshold;
                    finalCommissionRate = isAM ? s.AMCommissionRate__c : s.PMCommissionRate__c;
                }
            }
        }
        
        System.debug('getRate — isAM: ' + isAM + ', threshold: ' + highestQualifyingThreshold + ', rate: ' + finalCommissionRate);
        return finalCommissionRate == null ? 0 : finalCommissionRate / 100;
    }
    
    /**
     * @param isAM  true  → reads AMGrowthPercentage__c (Corporate growth)
     *              false → reads PMGrowthPercentage__c (WalkIn growth)
     */
    private Decimal getGrowth(List<Growth_Rate_Scheme__c> schemes, Decimal ach, Boolean visAch, Boolean isAM) {
        if (schemes == null) return 0;
        
        Decimal highestQualifyingThreshold = -1;
        Decimal finalGrowthRate            = 0;
        
        for (Growth_Rate_Scheme__c s : schemes) {
            if (s.CommissionRate__r == null || s.CommissionRate__r.Rate__c == null) continue;
            
            Decimal threshold = s.CommissionRate__r.Rate__c / 100;
            Boolean match     = false;
            
            if      (s.VisitsAchieved__c == 'N/A')                        match = true;
            else if (visAch == true  && s.VisitsAchieved__c == 'Yes')     match = true;
            else if (visAch == false && s.VisitsAchieved__c == 'No')      match = true;
            
            if (match && threshold <= ach && threshold > highestQualifyingThreshold) {
                highestQualifyingThreshold = threshold;
                finalGrowthRate = isAM ? s.AMGrowthPercentage__c : s.PMGrowthPercentage__c;
            }
        }
        
        System.debug('getGrowth — isAM: ' + isAM + ', threshold: ' + highestQualifyingThreshold + ', growth: ' + finalGrowthRate);
        return finalGrowthRate == null ? 0 : finalGrowthRate / 100;
    }
    
    // --------------------------------------------------------------------------------
    // HELPERS & UTILITIES
    // --------------------------------------------------------------------------------
    
    public class UserPerformanceStats {
        public Decimal totalRevenue = 0; public Decimal totalTarget = 0;
        public Decimal totalVisits  = 0; public Decimal totalVisitsTarget = 0;
        public Decimal totalWalkinRevenue = 0; public Decimal totalWalkinTarget = 0;
        public Decimal totalCorpRevenue   = 0; public Decimal totalCorpTarget   = 0;
        public Decimal totalWalkinVisits = 0; public Decimal totalWalkinVisitsTarget = 0;
        public Decimal totalCorpVisits   = 0; public Decimal totalCorpVisitsTarget   = 0;
        public Map<String, Decimal> revByCompany    = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> tgtByCompany    = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> visByCompany    = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> visTgtByCompany = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> walkinRevByCompany = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> walkinTgtByCompany = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> corpRevByCompany   = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> corpTgtByCompany   = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> walkinVisByCompany    = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> walkinVisTgtByCompany = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> corpVisByCompany      = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
        public Map<String, Decimal> corpVisTgtByCompany   = new Map<String, Decimal>{'Al Borg'=>0, 'Al Mokhtabar'=>0, 'Borgscan'=>0};
    }
    
    private Boolean checkVisit(Decimal act, Decimal tgt, String comp) {
        if (tgt == null || tgt == 0 || !companySettingsMap.containsKey(comp)) return false;
        return (act / tgt) >= companySettingsMap.get(comp);
    }
    
    private Decimal safeDiv(Decimal a, Decimal b) {
        return (b == null || b == 0) ? 0 : (a == null ? 0 : a) / b;
    }
    
    private Decimal nvl(Decimal d) {
        return d == null ? 0 : d;
    }
    
    // --------------------------------------------------------------------------------
    // FINISH & SCHEDULE
    // --------------------------------------------------------------------------------
    
    global void execute(SchedulableContext sc) {
        Database.executeBatch(new CommissionRateCalculationBatch2(currentYear, currentMonth), 10);
    }
}