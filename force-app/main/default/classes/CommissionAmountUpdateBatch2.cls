/**
 * @description BATCH 2 of 2 — Commission Amount Update
 *
 *              Responsibilities:
 *                1. Accept the Map<Id, UserRatePayload> built by CommissionRateCalculationBatch.
 *                2. For each AssignedUserTargetRevenue__c (AUTR) row, apply both AM and PM
 *                   commission percentages simultaneously:
 *                       PM Commission = WalkIn Revenue  × pmCommissionPercent × growth
 *                       AM Commission = Corporate Revenue × amCommissionPercent × growth
 *                       Total = PM Commission + AM Commission
 *                3. For IDH users the split is applied per sub-company using per-company
 *                   WalkIn/Corporate revenue fields; single-company users use the
 *                   channel-specific WalkIn/Corporate fields matching their User.Company__c
 *                   (AlBorg*, AlMokhtabar*, AlBorgScan*) — never the all-channels totals.
 *                4. Compute and write CommissionAmount__c (and per-company commission
 *                   fields for IDH users) to AUTR records.
 *                5. Persist the aggregated per-user commission totals to
 *                   User_Commission_Amount__c via persistUserCommissionTotals().
 *
 *              This class is chained automatically from CommissionRateCalculationBatch.finish().
 *              It should not be instantiated directly under normal circumstances.
 */
public with sharing class CommissionAmountUpdateBatch2 implements Database.Batchable<sObject> {
    
    private Integer                            currentYear;
    private Integer                            currentMonth;
    private Map<Id, UserRatePayload>           rateMap;
    private Map<String, Commission_Settings__c> commissionSettingsByBusiness;
    
    // --------------------------------------------------------------------------------
    // CONSTRUCTOR
    // --------------------------------------------------------------------------------
    
    public CommissionAmountUpdateBatch2(
        Integer year,
    Integer month,
    Map<Id, UserRatePayload> rateMap,
    Map<String, Commission_Settings__c> commissionSettingsByBusiness) {
        
        this.currentYear                  = year;
        this.currentMonth                 = month;
        this.rateMap                      = rateMap;
        this.commissionSettingsByBusiness = commissionSettingsByBusiness;
    }
    
    // --------------------------------------------------------------------------------
    // BATCH START — Query AUTR Records
    // --------------------------------------------------------------------------------
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        System.debug('Starting CommissionAmountUpdateBatch2 for ' + currentMonth + '/' + currentYear
            + '. Rate map contains ' + rateMap.size() + ' users.');
        
        // Note: previously filtered Total_Revenue_Calculated__c > 0. Removed so that
        // every AUTR for the month receives the current user-month aggregate stamp
        // (WalkInTargetAchievedRate__c, CorporateTargetAchievedRate__c, etc.). With the
        // filter in place, zero-revenue AUTRs were skipped and retained stale rate
        // values from prior runs while revenue-bearing AUTRs got refreshed, producing
        // two different achievement rates on the same user-month.
        String query =
            'SELECT Id, ' +
            '    Assigned_User__r.User__c, ' +
            '    Assigned_User__r.User__r.Company__c, ' +
            '    Assigned_User__r.User__r.BusinessSegment__c, ' +
            '    Assigned_User__r.Type__c, ' +
            '    AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c, ' +
            '    AlBorgWalkInRevenue__c, AlBorgCorporateRevenue__c, ' +
            '    AlMokhtabarWalkInRevenue__c, AlMokhtabarCorporateRevenue__c, ' +
            '    AlBorgScanWalkInRevenue__c, AlBorgScanCorporateRevenue__c, ' +
            '    Walkin_Revenue__c, Corporate_Revenue__c, ' +
            '    Total_Revenue_Calculated__c, CommissionAmount__c, ' +
            '    AlBorgWalkInRevenueTarget__c, AlBorgCorporateRevenueTarget__c, ' +
            '    AlMokhtabarWalkInRevenueTarget__c, AlMokhtabarCorporateRevenueTarget__c, ' +
            '    AlBorgScanWalkInRevenueTarget__c, AlBorgScanCorporateRevenueTarget__c, ' +
            '    AlBorgWalkInVisits__c, AlBorgWalkInVisitsTarget__c, ' +
            '    AlBorgCorporateVisits__c, AlBorgCorporateVisitsTarget__c, ' +
            '    AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInVisitsTarget__c, ' +
            '    AlMokhtabarCorporateVisits__c, AlMokhtabarCorporateVisitsTarget__c, ' +
            '    AlBorgScanWalkInVisits__c, AlBorgScanWalkInVisitsTarget__c, ' +
            '    AlBorgScanCorporateVisits__c, AlBorgScanCorporateVisitsTarget__c ' +
            'FROM AssignedUserTargetRevenue__c ' +
            'WHERE Month__c = :currentMonth ' +
            '  AND Year__c  = :currentYear';
        
        return Database.getQueryLocator(query);
    }
    
    // --------------------------------------------------------------------------------
    // BATCH EXECUTE — Apply AM/PM Rate and Write Commission Amounts
    // --------------------------------------------------------------------------------
    
    public void execute(Database.BatchableContext BC, List<AssignedUserTargetRevenue__c> autrRows) {
        Map<Id, UpsertData> userTotals = new Map<Id, UpsertData>();
        
        for (AssignedUserTargetRevenue__c row : autrRows) {
            Id uid = row.Assigned_User__r.User__c;
            
            // Skip rows whose user was not processed in Batch 1
            if (!rateMap.containsKey(uid)) continue;
            
            UserRatePayload payload = rateMap.get(uid);
            String          company = row.Assigned_User__r.User__r.Company__c;
            
            if (company == 'IDH') {
                applyIDHCommission(row, payload, userTotals, uid);
            } else {
                applySingleCompanyCommission(row, payload, company, userTotals, uid);
            }
        }
        
        if (!autrRows.isEmpty()) {
            Database.update(autrRows, false);
        }
        
        if (!userTotals.isEmpty()) {
            persistUserCommissionTotals(userTotals);
        }
    }
    
    // --------------------------------------------------------------------------------
    // BATCH FINISH
    // --------------------------------------------------------------------------------
    
    public void finish(Database.BatchableContext BC) {
        System.debug('CommissionAmountUpdateBatch2 finished.');
    }
    
    // --------------------------------------------------------------------------------
    // COMMISSION CALCULATION — IDH (Three Sub-Companies)
    // --------------------------------------------------------------------------------
    
    /**
     * Applies WalkIn × pmCommissionPercent and Corporate × amCommissionPercent per sub-company,
     * then sums all three sub-company totals into CommissionAmount__c.
     */
    private void applyIDHCommission(
        AssignedUserTargetRevenue__c row,
    UserRatePayload              payload,
    Map<Id, UpsertData>          totals,
    Id                           uid) {
        
        stageIDHDisplayFields(row, payload);
        stagePerAccountDisplayFields2(row);
        
        // Al Borg: WalkIn revenue × pmRate × pmGrowth, Corporate revenue × amRate × amGrowth
        Decimal borgWalkinComm  = nvl(row.AlBorgWalkInRevenue__c)      * payload.pmRateAlBorg  * payload.growthPMAlBorg;
        Decimal borgCorpComm    = nvl(row.AlBorgCorporateRevenue__c)   * payload.amRateAlBorg  * payload.growthAMAlBorg;
        row.AlBorgCommission__c = borgWalkinComm + borgCorpComm;
        row.AlBorgPMCommission__c = borgWalkinComm;
        row.AlBorgAMCommission__c = borgCorpComm;
        row.AlBorgPMCommissionRate__c = payload.pmRateAlBorg * 100;
        row.AlBorgAMCommissionRate__c = payload.amRateAlBorg * 100;
        
        // Al Mokhtabar: WalkIn revenue × pmRate × pmGrowth, Corporate revenue × amRate × amGrowth
        Decimal mokhWalkinComm       = nvl(row.AlMokhtabarWalkInRevenue__c)   * payload.pmRateAlMokhtabar * payload.growthPMAlMokhtabar;
        Decimal mokhCorpComm         = nvl(row.AlMokhtabarCorporateRevenue__c) * payload.amRateAlMokhtabar * payload.growthAMAlMokhtabar;
        row.AlMokhtabarCommission__c = mokhWalkinComm + mokhCorpComm;
        row.AlMokhtabarPMCommission__c = mokhWalkinComm;
        row.AlMokhtabarAMCommission__c = mokhCorpComm;
        row.AlMokhtabarPMCommissionRate__c = payload.pmRateAlMokhtabar * 100;
        row.AlMokhtabarAMCommissionRate__c = payload.amRateAlMokhtabar * 100;
        
        // Borgscan: WalkIn revenue × pmRate × pmGrowth, Corporate revenue × amRate × amGrowth
        Decimal bsWalkinComm       = nvl(row.AlBorgScanWalkInRevenue__c)    * payload.pmRateBorgscan * payload.growthPMBorgscan;
        Decimal bsCorpComm         = nvl(row.AlBorgScanCorporateRevenue__c) * payload.amRateBorgscan * payload.growthAMBorgscan;
        row.Borgscan_Commission__c = bsWalkinComm + bsCorpComm;
        row.BorgscanPMCommission__c = bsWalkinComm;
        row.BorgscanAMCommission__c = bsCorpComm;
        row.BorgscanPMCommissionRate__c = payload.pmRateBorgscan * 100;
        row.BorgscanAMCommissionRate__c = payload.amRateBorgscan * 100;
        
        Decimal totalComm = row.AlBorgCommission__c + row.AlMokhtabarCommission__c + row.Borgscan_Commission__c;
        
        row.CommissionAmount__c               = totalComm;
        row.CommissionAmount2__c              = totalComm;
        row.Below_Minimum_Target_Threshold__c = (totalComm == 0);
        
        System.debug('[CommissionAmount] IDH AUTR ' + row.Id
            + ': AlBorg=' + row.AlBorgCommission__c
            + ' (walkin=' + borgWalkinComm + ', corp=' + borgCorpComm + ')'
            + ', AlMokhtabar=' + row.AlMokhtabarCommission__c
            + ' (walkin=' + mokhWalkinComm + ', corp=' + mokhCorpComm + ')'
            + ', Borgscan=' + row.Borgscan_Commission__c
            + ' (walkin=' + bsWalkinComm + ', corp=' + bsCorpComm + ')'
            + ', Total=' + totalComm);
        
        addUpsertData(totals, uid, totalComm, 0, 0);
    }
    
    // --------------------------------------------------------------------------------
    // COMMISSION CALCULATION — Single Company
    // --------------------------------------------------------------------------------
    
    /**
     * Applies (channel-specific WalkIn) × pmCommissionPercent and (channel-specific Corporate)
     * × amCommissionPercent, then sums into CommissionAmount__c. The WalkIn/Corporate revenue
     * fields read from the AUTR are routed by User.Company__c — Al Borg → AlBorg*, Al Mokhtabar
     * → AlMokhtabar*, Borgscan → AlBorgScan*. An unrecognized company falls back to the
     * all-channels totals (Walkin_Revenue__c / Corporate_Revenue__c) with a WARN debug.
     */
    private void applySingleCompanyCommission(
        AssignedUserTargetRevenue__c row,
    UserRatePayload              payload,
    String                       company,
    Map<Id, UpsertData>          totals,
    Id                           uid) {
        System.debug('applySingleCompanyCommission START - autrId=' + row.Id + ', company=' + company);

        // Pick the channel-specific revenue fields for this user's company,
        // mirroring the per-sub-company pattern in applyIDHCommission.
        // The combined fields (Walkin_Revenue__c / Corporate_Revenue__c) are
        // all-channels totals and would over-pay any user whose company-specific
        // revenue is less than the AUTR's aggregate revenue.
        Decimal walkInRevenue;
        Decimal corpRevenue;

        if (company == 'Al Borg') {
            walkInRevenue = row.AlBorgWalkInRevenue__c;
            corpRevenue   = row.AlBorgCorporateRevenue__c;
        } else if (company == 'Al Mokhtabar') {
            walkInRevenue = row.AlMokhtabarWalkInRevenue__c;
            corpRevenue   = row.AlMokhtabarCorporateRevenue__c;
        } else if (company == 'Borgscan') {
            walkInRevenue = row.AlBorgScanWalkInRevenue__c;
            corpRevenue   = row.AlBorgScanCorporateRevenue__c;
        } else {
            // Defensive: unknown single-company value — fall back to the totals
            // so we degrade to previous behavior rather than silently zeroing the commission.
            System.debug(LoggingLevel.WARN, 'applySingleCompanyCommission - unrecognized company "' + company + '", falling back to all-channels totals');
            walkInRevenue = row.Walkin_Revenue__c;
            corpRevenue   = row.Corporate_Revenue__c;
        }

        System.debug('applySingleCompanyCommission - resolved revenue base: walkIn=' + walkInRevenue + ', corp=' + corpRevenue);

        // WalkIn revenue × pmRate × pmGrowth, Corporate revenue × amRate × amGrowth
        Decimal walkinComm = nvl(walkInRevenue) * payload.pmRateSingle * payload.growthPMSingle;
        Decimal corpComm   = nvl(corpRevenue)   * payload.amRateSingle * payload.growthAMSingle;
        Decimal commission = walkinComm + corpComm;
        
        row.CommissionAmount__c               = commission;
        row.CommissionAmount2__c             = commission;
        row.PMCommissionAmount__c             = walkinComm;
        row.AMCommissionAmount__c             = corpComm;
        row.PMCommissionRate__c               = payload.pmRateSingle * 100;
        row.AMCommissionRate__c               = payload.amRateSingle * 100;
        row.CommissionRate__c                 = payload.amRateSingle * 100;
        row.CommissionRate2__c                = payload.amRateSingle * 100;
        row.Growth_rate_modifier__c           = payload.growthAMSingle * 100;
        row.PMGrowthRateModifier__c           = payload.growthPMSingle * 100;
        row.TargetAchievedrate__c             = payload.achSingle * 100;
        row.VisitsAchievedRate__c             = payload.visAchSingle * 100;
        row.WalkInTargetAchievedRate__c       = payload.achWalkSingle * 100;
        row.CorporateTargetAchievedRate__c    = payload.achCorpSingle * 100;
        row.WalkInVisitAchievedRate__c        = payload.visAchWalkSingle * 100;
        row.CorporatevisitAchievedRate__c     = payload.visAchCorpSingle * 100;
        row.Below_Minimum_Target_Threshold__c = (commission == 0);
        
        System.debug('[CommissionAmount] Single-Co AUTR ' + row.Id + ' (' + company + ')'
            + ': walkin=' + walkinComm + ', corporate=' + corpComm + ', total=' + commission
            + '\n  amCommissionPercent=' + payload.amRateSingle
            + ', pmCommissionPercent=' + payload.pmRateSingle
            + ', amGrowth=' + payload.growthAMSingle + ', pmGrowth=' + payload.growthPMSingle);

        // Per-account achievement rates — computed from this AUTR row's own snapshot fields
        // so that each rep sees their account-specific rate, not a portfolio-wide average.
        Decimal rowWalkInTgt;
        Decimal rowCorpTgt;
        Decimal rowWalkInVis;
        Decimal rowWalkInVisTgt;

        if (company == 'Al Borg') {
            rowWalkInTgt    = nvl(row.AlBorgWalkInRevenueTarget__c);
            rowCorpTgt      = nvl(row.AlBorgCorporateRevenueTarget__c);
            rowWalkInVis    = nvl(row.AlBorgWalkInVisits__c);
            rowWalkInVisTgt = nvl(row.AlBorgWalkInVisitsTarget__c);
        } else if (company == 'Al Mokhtabar') {
            rowWalkInTgt    = nvl(row.AlMokhtabarWalkInRevenueTarget__c);
            rowCorpTgt      = nvl(row.AlMokhtabarCorporateRevenueTarget__c);
            rowWalkInVis    = nvl(row.AlMokhtabarWalkInVisits__c);
            rowWalkInVisTgt = nvl(row.AlMokhtabarWalkInVisitsTarget__c);
        } else if (company == 'Borgscan') {
            rowWalkInTgt    = nvl(row.AlBorgScanWalkInRevenueTarget__c);
            rowCorpTgt      = nvl(row.AlBorgScanCorporateRevenueTarget__c);
            rowWalkInVis    = nvl(row.AlBorgScanWalkInVisits__c);
            rowWalkInVisTgt = nvl(row.AlBorgScanWalkInVisitsTarget__c);
        } else {
            rowWalkInTgt = 0; rowCorpTgt = 0; rowWalkInVis = 0; rowWalkInVisTgt = 0;
        }

        Decimal rowWalkRev = nvl(walkInRevenue);
        Decimal rowCorpRev = nvl(corpRevenue);

        row.TargetAchievedrate2__c       = safeDiv(rowWalkRev + rowCorpRev, rowWalkInTgt + rowCorpTgt) * 100;
        row.WalkInTargetAchievedRate2__c = safeDiv(rowWalkRev, rowWalkInTgt) * 100;
        row.WalkInVisitAchievedRate2__c  = safeDiv(rowWalkInVis, rowWalkInVisTgt) * 100;

        stagePerAccountDisplayFields2(row);

        addUpsertData(totals, uid, commission, payload.achSingle, payload.visAchSingle);
    }
    
    // --------------------------------------------------------------------------------
    // PERSISTENCE — User_Commission_Amount__c
    // --------------------------------------------------------------------------------
    
    private void persistUserCommissionTotals(Map<Id, UpsertData> totals) {
        List<User_Commission_Amount__c> upserts  = new List<User_Commission_Amount__c>();
        Map<Id, User_Commission_Amount__c> existing = new Map<Id, User_Commission_Amount__c>();
        
        for (User_Commission_Amount__c uca : [
            SELECT Id, User__c, Amount__c
            FROM User_Commission_Amount__c
            WHERE User__c IN :totals.keySet()
              AND Month__c = :currentMonth
              AND Year__c  = :currentYear
        ]) {
            existing.put(uca.User__c, uca);
        }
        
        Map<Id, User> userNames = new Map<Id, User>(
            [SELECT Id, Name FROM User WHERE Id IN :totals.keySet()]
        );

        for (Id uid : totals.keySet()) {
            UpsertData             d   = totals.get(uid);
            User_Commission_Amount__c rec;

            if (existing.containsKey(uid)) {
                rec           = existing.get(uid);
                rec.Amount__c = d.amount;
                if (d.revRate > 0) rec.RevenueAchieved__c = d.revRate;
                if (d.visRate > 0) rec.VisitsAchieved__c  = d.visRate;
            } else {
                String userName = userNames.containsKey(uid) ? userNames.get(uid).Name : String.valueOf(uid);
                rec = new User_Commission_Amount__c(
                    User__c            = uid,
                Month__c           = currentMonth,
                Year__c            = currentYear,
                Amount__c          = d.amount,
                RevenueAchieved__c = d.revRate,
                VisitsAchieved__c  = d.visRate,
                Name               = 'UCA-' + userName + '-' + currentMonth + '-' + currentYear
                    );
            }
            upserts.add(rec);
        }
        
        if (!upserts.isEmpty()) {
            Database.upsert(upserts, false);
        }
    }
    
    // --------------------------------------------------------------------------------
    // HELPERS & UTILITIES
    // --------------------------------------------------------------------------------
    
    private void stageIDHDisplayFields(AssignedUserTargetRevenue__c row, UserRatePayload p) {
        row.AlBorgTargetAchieved__c      = p.achAlBorg          * 100;
        row.AlMokhtabarAchievedRate__c   = p.achAlMokhtabar     * 100;
        row.BorgscanTargetAchieved__c    = p.achBorgscan        * 100;
        row.AlBorgVisitAchieved__c       = p.visAchAlBorg       * 100;
        row.AlMokhtabarVisitAchieved__c  = p.visAchAlMokhtabar  * 100;
        row.BorgscanVisitAchieved__c     = p.visAchBorgscan     * 100;
        row.AlBorgWalkInTargetAchieved__c         = p.achWalkAlBorg        * 100;
        row.AlBorgCorporateTargetAchieved__c      = p.achCorpAlBorg        * 100;
        row.AlMokhtabarWalkInTargetAchieved__c    = p.achWalkAlMokhtabar   * 100;
        row.AlMokhtabarCorporateTargetAchieved__c = p.achCorpAlMokhtabar   * 100;
        row.BorgscanWalkInTargetAchieved__c       = p.achWalkBorgscan      * 100;
        row.BorgscanCorporateTargetAchieved__c    = p.achCorpBorgscan      * 100;
        row.AlBorgGrowthRate__c          = p.growthAMAlBorg     * 100;
        row.AlBorgPMGrowthRate__c        = p.growthPMAlBorg     * 100;
        row.AlMokhtabarGrowthRate__c     = p.growthAMAlMokhtabar * 100;
        row.AlMokhtabarPMGrowthRate__c   = p.growthPMAlMokhtabar * 100;
        row.BorgscanGrowthRate__c        = p.growthAMBorgscan   * 100;
        row.BorgscanPMGrowthRate__c      = p.growthPMBorgscan   * 100;
        row.alBorgCommissionRate__c      = p.amRateAlBorg       * 100;
        row.AlMokhtabarCommissionRate__c = p.amRateAlMokhtabar  * 100;
        row.BorgscanCommissionRate__c    = p.amRateBorgscan     * 100;
    }

    private void stagePerAccountDisplayFields2(AssignedUserTargetRevenue__c row) {
        // Al Borg per-account achievement
        row.AlBorgTargetAchieved2__c          = safeDiv(nvl(row.AlBorgWalkInRevenue__c) + nvl(row.AlBorgCorporateRevenue__c),
                                                         nvl(row.AlBorgWalkInRevenueTarget__c) + nvl(row.AlBorgCorporateRevenueTarget__c)) * 100;
        row.AlBorgWalkInTargetAchieved2__c    = safeDiv(nvl(row.AlBorgWalkInRevenue__c), nvl(row.AlBorgWalkInRevenueTarget__c)) * 100;
        row.AlBorgCorporateTargetAchieved2__c = safeDiv(nvl(row.AlBorgCorporateRevenue__c), nvl(row.AlBorgCorporateRevenueTarget__c)) * 100;
        row.AlBorgVisitAchieved2__c           = safeDiv(nvl(row.AlBorgWalkInVisits__c) + nvl(row.AlBorgCorporateVisits__c),
                                                         nvl(row.AlBorgWalkInVisitsTarget__c) + nvl(row.AlBorgCorporateVisitsTarget__c)) * 100;

        // Al Mokhtabar per-account achievement
        row.AlMokhtabarAchievedRate2__c             = safeDiv(nvl(row.AlMokhtabarWalkInRevenue__c) + nvl(row.AlMokhtabarCorporateRevenue__c),
                                                               nvl(row.AlMokhtabarWalkInRevenueTarget__c) + nvl(row.AlMokhtabarCorporateRevenueTarget__c)) * 100;
        row.AlMokhtabarWalkInTargetAchieved2__c     = safeDiv(nvl(row.AlMokhtabarWalkInRevenue__c), nvl(row.AlMokhtabarWalkInRevenueTarget__c)) * 100;
        row.AlMokhtabarCorporateTargetAchieved2__c  = safeDiv(nvl(row.AlMokhtabarCorporateRevenue__c), nvl(row.AlMokhtabarCorporateRevenueTarget__c)) * 100;
        row.AlMokhtabarVisitAchieved2__c            = safeDiv(nvl(row.AlMokhtabarWalkInVisits__c) + nvl(row.AlMokhtabarCorporateVisits__c),
                                                               nvl(row.AlMokhtabarWalkInVisitsTarget__c) + nvl(row.AlMokhtabarCorporateVisitsTarget__c)) * 100;

        // Borgscan per-account achievement
        row.BorgscanTargetAchieved2__c          = safeDiv(nvl(row.AlBorgScanWalkInRevenue__c) + nvl(row.AlBorgScanCorporateRevenue__c),
                                                           nvl(row.AlBorgScanWalkInRevenueTarget__c) + nvl(row.AlBorgScanCorporateRevenueTarget__c)) * 100;
        row.BorgscanWalkInTargetAchieved2__c    = safeDiv(nvl(row.AlBorgScanWalkInRevenue__c), nvl(row.AlBorgScanWalkInRevenueTarget__c)) * 100;
        row.BorgscanCorporateTargetAchieved2__c = safeDiv(nvl(row.AlBorgScanCorporateRevenue__c), nvl(row.AlBorgScanCorporateRevenueTarget__c)) * 100;
        row.BorgscanVisitAchieved2__c           = safeDiv(nvl(row.AlBorgScanWalkInVisits__c) + nvl(row.AlBorgScanCorporateVisits__c),
                                                           nvl(row.AlBorgScanWalkInVisitsTarget__c) + nvl(row.AlBorgScanCorporateVisitsTarget__c)) * 100;

        // Corporate slice of TargetAchievedrate2__c (cross-company)
        Decimal totalCorpRev = nvl(row.AlBorgCorporateRevenue__c) + nvl(row.AlMokhtabarCorporateRevenue__c) + nvl(row.AlBorgScanCorporateRevenue__c);
        Decimal totalCorpTgt = nvl(row.AlBorgCorporateRevenueTarget__c) + nvl(row.AlMokhtabarCorporateRevenueTarget__c) + nvl(row.AlBorgScanCorporateRevenueTarget__c);
        row.CorporateTargetAchievedRate2__c = safeDiv(totalCorpRev, totalCorpTgt) * 100;
    }
    
    private class UpsertData {
        Decimal amount  = 0;
        Decimal revRate = 0;
        Decimal visRate = 0;
    }
    
    private void addUpsertData(Map<Id, UpsertData> mapData, Id uid, Decimal amt, Decimal rr, Decimal vr) {
        if (!mapData.containsKey(uid)) mapData.put(uid, new UpsertData());
        UpsertData d = mapData.get(uid);
        d.amount  += amt;
        d.revRate  = rr;
        d.visRate  = vr;
    }
    
    private Decimal nvl(Decimal d) {
        return d == null ? 0 : d;
    }

    private Decimal safeDiv(Decimal numerator, Decimal denominator) {
        if (denominator == null || denominator == 0) return 0;
        return (numerator == null ? 0 : numerator) / denominator;
    }
}