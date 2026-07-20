/**
 * @description Manual commission-rate calculator for one or more users.
 *
 *              Replaces the per-user logic of CommissionRateCalculationBatch for cases
 *              where the standard batch can't process a user — typically because the
 *              user's Active assignment count exceeds the per-transaction SOQL row
 *              limit (50,001), so the batch's `SELECT FROM Assigned_User__c WHERE
 *              User__c IN :scope` query blows up.
 *
 *              How it bypasses the limit:
 *                Pushes all aggregation to the database with a single AggregateResult
 *                query — SUM(...) over AccountTargetRevenue__c joined back to
 *                Assigned_User__c via a semi-join. The DB scans the full assignment
 *                universe (up to the 100k semi-join cap) but returns exactly one row
 *                to Apex.
 *
 *              Pipeline (per user):
 *                1. Aggregate-SOQL → totals per sub-company
 *                2. Build a UserPerformanceStats from the totals
 *                3. Reuse CommissionRateCalculationBatch.buildUserRatePayload() to derive
 *                   AM/PM commission rates + growth modifiers
 *                4. Add to a Map<Id, UserRatePayload>
 *
 *              Then chains CommissionAmountUpdateBatch with the assembled rate map.
 *              Batch 2 chunks at 200/execute so the per-AUTR write phase is unaffected
 *              by assignment volume.
 *
 *              Usage (from Anonymous Apex):
 *                  CommissionRateManualCalculator.runForUsers(
 *                      new Set<Id>{ '005a3000000XbO1AAK', '005a3000000XbAlAAK' },
 *                      2026, 3);
 *
 * @author      Tony
 */
public with sharing class CommissionRateManualCalculator {

    // --------------------------------------------------------------------------------
    // PUBLIC ENTRY POINT
    // --------------------------------------------------------------------------------

    /**
     * @description Builds a UserRatePayload for each supplied user via aggregate SOQL,
     *              then kicks off CommissionAmountUpdateBatch with the resulting rate map.
     * @param userIds Set of User Ids to process manually (typically the high-volume users
     *                excluded from CommissionRateCalculationBatch).
     * @param year    Target year (e.g. 2026).
     * @param month   Target month (1–12).
     */
    public static void runForUsers(Set<Id> userIds, Integer year, Integer month) {
        System.debug('CommissionRateManualCalculator.runForUsers START — users: '
            + userIds + ', period: ' + month + '/' + year);

        if (userIds == null || userIds.isEmpty()) {
            System.debug(LoggingLevel.WARN, 'No users supplied. Aborting.');
            return;
        }

        try {
            // 1. Reuse the batch's loadSettings() to populate the cached schemes.
            CommissionRateCalculationBatch ratesCtx = new CommissionRateCalculationBatch(year, month);

            // 2. Load the User records we need.
            Map<Id, User> users = new Map<Id, User>([
                SELECT Id, Name, Company__c, BusinessSegment__c
                FROM User
                WHERE Id IN :userIds
            ]);
            System.debug('Loaded ' + users.size() + ' user record(s).');

            // 3. Resolve role per user (Type__c — first non-null Active assignment, mirrors Batch 1).
            Map<Id, String> userRoleMap = resolveRolesPerUser(userIds);
            System.debug('Resolved roles: ' + userRoleMap);

            // 4. Build rate payloads — aggregate SOQL per user.
            Map<Id, UserRatePayload> rateMap = new Map<Id, UserRatePayload>();
            for (Id uid : userIds) {
                User u = users.get(uid);
                if (u == null) {
                    System.debug(LoggingLevel.WARN, 'User ' + uid + ' not found / inactive. Skipping.');
                    continue;
                }
                if (u.BusinessSegment__c == null
                || !ratesCtx.commissionSettingsByBusiness.containsKey(u.BusinessSegment__c)) {
                    System.debug(LoggingLevel.WARN, 'No active Commission_Settings__c for BusinessSegment '
                        + u.BusinessSegment__c + ' (user ' + uid + '). Skipping.');
                    continue;
                }

                CommissionRateCalculationBatch.UserPerformanceStats stats =
                    aggregateStatsForUser(uid, year, month, u.Company__c);

                Commission_Settings__c settings = ratesCtx.commissionSettingsByBusiness.get(u.BusinessSegment__c);
                String role = userRoleMap.get(uid);

                UserRatePayload payload = ratesCtx.buildUserRatePayload(u, stats, settings, role);
                rateMap.put(uid, payload);
                System.debug('Built payload for ' + u.Name + ' (' + uid + ').');
            }

            if (rateMap.isEmpty()) {
                System.debug(LoggingLevel.WARN, 'Rate map is empty after processing. Nothing to chain.');
                return;
            }

            // 5. Chain Batch 2 with the manual rate map.
            //    Batch 2 will scan all AUTRs for the period but skip non-included users
            //    via its existing `if (!rateMap.containsKey(uid)) continue;` guard.
            Id jobId = Database.executeBatch(
                new CommissionAmountUpdateBatch(year, month, rateMap, ratesCtx.commissionSettingsByBusiness),
                200
            );
            System.debug('Chained CommissionAmountUpdateBatch — JobId: ' + jobId
                + ', rateMap size: ' + rateMap.size());

        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'CommissionRateManualCalculator.runForUsers ERROR: '
                + e.getTypeName() + ': ' + e.getMessage()
                + '\n' + e.getStackTraceString());
            throw e;
        }
    }

    // --------------------------------------------------------------------------------
    // ROLE RESOLUTION
    // --------------------------------------------------------------------------------

    /**
     * @description Picks a single Type__c per user — mirrors Batch 1's "first non-null wins"
     *              semantics. Uses GROUP BY so the row count returned is bounded by the number
     *              of distinct (User, Type) pairs, not the assignment count.
     */
    private static Map<Id, String> resolveRolesPerUser(Set<Id> userIds) {
        System.debug('resolveRolesPerUser START — userIds: ' + userIds);
        Map<Id, String> result = new Map<Id, String>();

        for (AggregateResult ar : [
            SELECT User__c userId, Type__c roleType, COUNT(Id) cnt
            FROM Assigned_User__c
            WHERE User__c IN :userIds
              AND Status__c = 'Active'
              AND Type__c != null
            GROUP BY User__c, Type__c
            ORDER BY COUNT(Id) DESC
        ]) {
            Id uid = (Id) ar.get('userId');
            String roleType = (String) ar.get('roleType');
            // First (highest-count) role per user wins.
            if (!result.containsKey(uid)) {
                result.put(uid, roleType);
            }
        }
        return result;
    }

    // --------------------------------------------------------------------------------
    // AGGREGATE-SOQL STATS BUILDER
    // --------------------------------------------------------------------------------

    /**
     * @description Runs ONE aggregate SOQL that returns SUM(...) over every AccountTargetRevenue__c
     *              field the existing aggregateStats() touches. Database returns one row;
     *              the underlying scan size (potentially > 50k accounts) is irrelevant to Apex.
     *
     *              Mirrors the per-Company branching in CommissionRateCalculationBatch.aggregateStats():
     *                - 'IDH'           → fills both top-level totals and per-sub-company breakdowns
     *                - 'Al Borg'       → fills only Al Borg fields into top-level totals
     *                - 'Al Mokhtabar'  → fills only Al Mokhtabar fields into top-level totals
     *                - 'Borgscan'      → fills only Borgscan fields into top-level totals
     */
    private static CommissionRateCalculationBatch.UserPerformanceStats aggregateStatsForUser(
        Id userId, Integer year, Integer month, String company) {

        System.debug('aggregateStatsForUser START — user: ' + userId
            + ', period: ' + month + '/' + year + ', company: ' + company);

        AggregateResult ar = [
            SELECT
                SUM(Total_Revenue_Calculated__c)              totalRev,
                SUM(MTDTotalTargetCalculated__c)              totalTgt,
                SUM(Total_Visits_Calculated__c)               totalVis,
                SUM(MTDTotalVisitsTargetCalculated__c)        totalVisTgt,

                SUM(AlBorg_Revenue__c)                        alBorgRev,
                SUM(MTDAlBorgTarget__c)                       alBorgTgt,
                SUM(AlBorgNumberofVisits__c)                  alBorgVis,
                SUM(MTDAlBorgVisitsTarget__c)                 alBorgVisTgt,
                SUM(AlBorgWalkInRevenue__c)                   alBorgWalkRev,
                SUM(MTDAlBorgWalkInRevenueTarget__c)          alBorgWalkTgt,
                SUM(AlBorgCorporateRevenue__c)                alBorgCorpRev,
                SUM(MTDAlBorgCorporateRevenueTarget__c)       alBorgCorpTgt,

                SUM(AlMokhtabar_Revenue__c)                   alMokhRev,
                SUM(MTDAlMokhtabarTarget__c)                  alMokhTgt,
                SUM(AlMokhtabarNumberofvisits__c)             alMokhVis,
                SUM(MTDAlMokhtabarVisitsTarget__c)            alMokhVisTgt,
                SUM(AlMokhtabarWalkInRevenue__c)              alMokhWalkRev,
                SUM(MTDAlMokhtabarWalkInRevenueTarget__c)     alMokhWalkTgt,
                SUM(AlMokhtabarCorporateRevenue__c)           alMokhCorpRev,
                SUM(MTDAlMokhtabarCorporateRevenueTarget__c)  alMokhCorpTgt,

                SUM(AlBorgscan_Revenue__c)                    bscanRev,
                SUM(MTDAlBorgScanTarget__c)                   bscanTgt,
                SUM(AlBorgscanNumberofVisits__c)              bscanVis,
                SUM(MTDAlBorgScanVisitsTarget__c)             bscanVisTgt,
                SUM(AlBorgScanWalkInRevenue__c)               bscanWalkRev,
                SUM(MTDAlBorgScanWalkInRevenueTarget__c)      bscanWalkTgt,
                SUM(AlBorgScanCorporateRevenue__c)            bscanCorpRev,
                SUM(MTDAlBorgScanCorporateRevenueTarget__c)   bscanCorpTgt,

                SUM(Walkin_Revenue__c)                        walkRev,
                SUM(MTDWalkinTarget__c)                       walkTgt,
                SUM(Corporate_Revenue__c)                     corpRev,
                SUM(MTDCorporateTargetc__c)                   corpTgt,

                COUNT(Id)                                     scannedRows
            FROM AccountTargetRevenue__c
            WHERE Month__c = :month
              AND Year__c  = :year
              AND Account__c IN (
                  SELECT Account__c
                  FROM Assigned_User__c
                  WHERE User__c = :userId
                    AND Status__c = 'Active'
                    AND Account__c != null
              )
        ];

        System.debug('Aggregate scanned rows: ' + ar.get('scannedRows'));

        CommissionRateCalculationBatch.UserPerformanceStats stats =
            new CommissionRateCalculationBatch.UserPerformanceStats();

        if (company == 'IDH') {
            // Top-level totals (IDH branch in aggregateStats() uses *_Calculated totals)
            stats.totalRevenue      = nvl((Decimal) ar.get('totalRev'));
            stats.totalTarget       = nvl((Decimal) ar.get('totalTgt'));
            stats.totalVisits       = nvl((Decimal) ar.get('totalVis'));
            stats.totalVisitsTarget = nvl((Decimal) ar.get('totalVisTgt'));

            // Al Borg
            stats.revByCompany.put      ('Al Borg', nvl((Decimal) ar.get('alBorgRev')));
            stats.tgtByCompany.put      ('Al Borg', nvl((Decimal) ar.get('alBorgTgt')));
            stats.visByCompany.put      ('Al Borg', nvl((Decimal) ar.get('alBorgVis')));
            stats.visTgtByCompany.put   ('Al Borg', nvl((Decimal) ar.get('alBorgVisTgt')));
            stats.walkinRevByCompany.put('Al Borg', nvl((Decimal) ar.get('alBorgWalkRev')));
            stats.walkinTgtByCompany.put('Al Borg', nvl((Decimal) ar.get('alBorgWalkTgt')));
            stats.corpRevByCompany.put  ('Al Borg', nvl((Decimal) ar.get('alBorgCorpRev')));
            stats.corpTgtByCompany.put  ('Al Borg', nvl((Decimal) ar.get('alBorgCorpTgt')));

            // Al Mokhtabar
            stats.revByCompany.put      ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhRev')));
            stats.tgtByCompany.put      ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhTgt')));
            stats.visByCompany.put      ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhVis')));
            stats.visTgtByCompany.put   ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhVisTgt')));
            stats.walkinRevByCompany.put('Al Mokhtabar', nvl((Decimal) ar.get('alMokhWalkRev')));
            stats.walkinTgtByCompany.put('Al Mokhtabar', nvl((Decimal) ar.get('alMokhWalkTgt')));
            stats.corpRevByCompany.put  ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhCorpRev')));
            stats.corpTgtByCompany.put  ('Al Mokhtabar', nvl((Decimal) ar.get('alMokhCorpTgt')));

            // Borgscan
            stats.revByCompany.put      ('Borgscan', nvl((Decimal) ar.get('bscanRev')));
            stats.tgtByCompany.put      ('Borgscan', nvl((Decimal) ar.get('bscanTgt')));
            stats.visByCompany.put      ('Borgscan', nvl((Decimal) ar.get('bscanVis')));
            stats.visTgtByCompany.put   ('Borgscan', nvl((Decimal) ar.get('bscanVisTgt')));
            stats.walkinRevByCompany.put('Borgscan', nvl((Decimal) ar.get('bscanWalkRev')));
            stats.walkinTgtByCompany.put('Borgscan', nvl((Decimal) ar.get('bscanWalkTgt')));
            stats.corpRevByCompany.put  ('Borgscan', nvl((Decimal) ar.get('bscanCorpRev')));
            stats.corpTgtByCompany.put  ('Borgscan', nvl((Decimal) ar.get('bscanCorpTgt')));

        } else if (company == 'Al Borg') {
            stats.totalRevenue       = nvl((Decimal) ar.get('alBorgRev'));
            stats.totalTarget        = nvl((Decimal) ar.get('alBorgTgt'));
            stats.totalVisits        = nvl((Decimal) ar.get('alBorgVis'));
            stats.totalVisitsTarget  = nvl((Decimal) ar.get('alBorgVisTgt'));
            stats.totalWalkinRevenue = nvl((Decimal) ar.get('alBorgWalkRev'));
            stats.totalWalkinTarget  = nvl((Decimal) ar.get('alBorgWalkTgt'));
            stats.totalCorpRevenue   = nvl((Decimal) ar.get('alBorgCorpRev'));
            stats.totalCorpTarget    = nvl((Decimal) ar.get('alBorgCorpTgt'));

        } else if (company == 'Al Mokhtabar') {
            stats.totalRevenue       = nvl((Decimal) ar.get('alMokhRev'));
            stats.totalTarget        = nvl((Decimal) ar.get('alMokhTgt'));
            stats.totalVisits        = nvl((Decimal) ar.get('alMokhVis'));
            stats.totalVisitsTarget  = nvl((Decimal) ar.get('alMokhVisTgt'));
            stats.totalWalkinRevenue = nvl((Decimal) ar.get('alMokhWalkRev'));
            stats.totalWalkinTarget  = nvl((Decimal) ar.get('alMokhWalkTgt'));
            stats.totalCorpRevenue   = nvl((Decimal) ar.get('alMokhCorpRev'));
            stats.totalCorpTarget    = nvl((Decimal) ar.get('alMokhCorpTgt'));

        } else if (company == 'Borgscan') {
            stats.totalRevenue       = nvl((Decimal) ar.get('bscanRev'));
            stats.totalTarget        = nvl((Decimal) ar.get('bscanTgt'));
            stats.totalVisits        = nvl((Decimal) ar.get('bscanVis'));
            stats.totalVisitsTarget  = nvl((Decimal) ar.get('bscanVisTgt'));
            stats.totalWalkinRevenue = nvl((Decimal) ar.get('bscanWalkRev'));
            stats.totalWalkinTarget  = nvl((Decimal) ar.get('bscanWalkTgt'));
            stats.totalCorpRevenue   = nvl((Decimal) ar.get('bscanCorpRev'));
            stats.totalCorpTarget    = nvl((Decimal) ar.get('bscanCorpTgt'));
        }

        System.debug('aggregateStatsForUser DONE — totalRevenue: ' + stats.totalRevenue
            + ', totalTarget: ' + stats.totalTarget
            + ', totalVisits: ' + stats.totalVisits
            + ', totalVisitsTarget: ' + stats.totalVisitsTarget);

        return stats;
    }

    private static Decimal nvl(Decimal d) {
        return d == null ? 0 : d;
    }
}