/**
 * Applies target achievement percentages to Employee_Time_Card__c after AUTR totals
 * are calculated (same formulas as Employee_time_tracking_Target_Calculation flow).
 */
public without sharing class EmployeeTimeCardTargetCalculationService {

    public static final String STATUS_COMPLETE = 'Complete';
    public static final String STATUS_IN_PROGRESS = 'In Progress';
    public static final String STATUS_FAILED = 'Failed';

    @TestVisible
    private static final Integer MAX_ERROR_LENGTH = 32000;
    @TestVisible
    private static final Integer ACHIEVEMENT_PERCENT_SCALE = 0;

    public static void applyAchievementsToTimeCard(
        Id employeeTimeCardId,
        EmployeeTimeCardTargetAutrAggregator.Result totals
    ) {
        applyAchievementsToTimeCard(employeeTimeCardId, totals, null);
    }

    public static void applyAchievementsToTimeCard(
        Id employeeTimeCardId,
        EmployeeTimeCardTargetAutrAggregator.Result totals,
        CommissionSchemeLookupService.SettingsCache settingsCache
    ) {
        if (employeeTimeCardId == null || totals == null) {
            return;
        }

        List<Employee_Time_Card__c> cards = [
            SELECT Id, Employee__r.Company__c, Employee__r.BusinessSegment__c, Employee__r.Profile.Name, Salary_This_Month__c
            FROM Employee_Time_Card__c
            WHERE Id = :employeeTimeCardId
            LIMIT 1
        ];
        if (cards.isEmpty()) {
            return;
        }

        Employee_Time_Card__c card = cards[0];
        Employee_Time_Card__c updateRec = buildAchievementRecord(employeeTimeCardId, totals);
        updateRec.Salary_This_Month__c = card.Salary_This_Month__c;
        EmployeeTimeCardCommissionService.applyCommissionFields(
            updateRec,
            card.Employee__r.BusinessSegment__c,
            card.Employee__r.Profile.Name,
            card.Employee__r.Company__c,
            settingsCache
        );
        ETCScoreCommissionService.applyScoreCommissionFields(
            updateRec,
            card.Employee__r.Profile.Name,
            card.Employee__r.Company__c,
            card.Employee__r.BusinessSegment__c,
            settingsCache
        );
        update updateRec;
    }

    public static void markTargetCalculationPending(Id employeeTimeCardId) {
        if (employeeTimeCardId == null) {
            return;
        }
        Employee_Time_Card__c pending = new Employee_Time_Card__c(
            Id = employeeTimeCardId,
            Target_Calculation_Pending__c = true,
            Target_Calculation_Error__c = null,
            Target_Calculation_Status__c = STATUS_IN_PROGRESS
        );
        ETCTargetAggCheckpointService.applyClearToRecord(pending);
        update pending;
    }

    public static void markTargetCalculationFailed(Id employeeTimeCardId, String message) {
        markTargetCalculationFailed(employeeTimeCardId, message, null, null);
    }

    public static void markTargetCalculationFailed(
        Id employeeTimeCardId,
        String message,
        EmployeeTimeCardTargetAutrAggregator.Result partialTotals,
        Id lastAutrId
    ) {
        if (employeeTimeCardId == null) {
            return;
        }
        List<Employee_Time_Card__c> cards = [
            SELECT Id,
                   Target_Calculation_Log__c,
                   Target_Agg_Pass_Count__c,
                   Target_Agg_Last_AUTR_Id__c,
                   Target_Agg_Checkpoint__c
            FROM Employee_Time_Card__c
            WHERE Id = :employeeTimeCardId
            LIMIT 1
        ];
        if (cards.isEmpty()) {
            return;
        }
        Employee_Time_Card__c card = cards[0];
        String logEntry = formatFailureLogEntry(message, card, partialTotals, lastAutrId);
        Employee_Time_Card__c failed = new Employee_Time_Card__c(
            Id = employeeTimeCardId,
            Target_Calculation_Pending__c = false,
            Target_Calculation_Error__c = truncateErrorMessage(message),
            Target_Calculation_Log__c = appendLogEntry(card.Target_Calculation_Log__c, logEntry),
            Target_Calculation_Status__c = STATUS_FAILED
        );
        ETCTargetAggCheckpointService.applyClearToRecord(failed);
        update failed;
    }

    @TestVisible
    private static String truncateErrorMessage(String message) {
        if (String.isBlank(message)) {
            return 'Target calculation failed.';
        }
        return message.length() <= MAX_ERROR_LENGTH
            ? message
            : message.substring(0, MAX_ERROR_LENGTH);
    }

    @TestVisible
    private static String formatFailureLogEntry(
        String message,
        Employee_Time_Card__c card,
        EmployeeTimeCardTargetAutrAggregator.Result partialTotals,
        Id lastAutrIdOverride
    ) {
        String safeMessage = String.isBlank(message) ? 'Target calculation failed.' : message;
        Integer autrProcessed = resolveAutrProcessed(card, partialTotals);
        Integer passCount = card != null && card.Target_Agg_Pass_Count__c != null
            ? card.Target_Agg_Pass_Count__c.intValue()
            : 0;
        Id lastAutrId = lastAutrIdOverride;
        if (lastAutrId == null && card != null && String.isNotBlank(card.Target_Agg_Last_AUTR_Id__c)) {
            try {
                lastAutrId = (Id) card.Target_Agg_Last_AUTR_Id__c;
            } catch (Exception ex) {
                lastAutrId = null;
            }
        }

        String entry = '[' + System.now().format('yyyy-MM-dd HH:mm:ss', 'GMT')
            + '] FAILED: ' + safeMessage
            + ' | AUTR processed: ' + autrProcessed
            + ' | Pass count: ' + passCount;
        if (lastAutrId != null) {
            entry += ' | Last AUTR Id: ' + lastAutrId;
        }
        return entry;
    }

    @TestVisible
    private static Integer resolveAutrProcessed(
        Employee_Time_Card__c card,
        EmployeeTimeCardTargetAutrAggregator.Result partialTotals
    ) {
        if (partialTotals != null && partialTotals.autrRecordsProcessed != null) {
            return partialTotals.autrRecordsProcessed;
        }
        if (card != null && String.isNotBlank(card.Target_Agg_Checkpoint__c)) {
            EmployeeTimeCardTargetAutrAggregator.Result partial =
                ETCTargetAggCheckpointService.parseCheckpointJson(card.Target_Agg_Checkpoint__c);
            if (partial != null && partial.autrRecordsProcessed != null) {
                return partial.autrRecordsProcessed;
            }
        }
        return 0;
    }

    @TestVisible
    private static String appendLogEntry(String existingLog, String entry) {
        if (String.isBlank(entry)) {
            return existingLog;
        }
        String combined = String.isBlank(existingLog) ? entry : existingLog + '\n' + entry;
        if (combined.length() <= MAX_ERROR_LENGTH) {
            return combined;
        }
        return combined.substring(combined.length() - MAX_ERROR_LENGTH);
    }

    @TestVisible
    private static Employee_Time_Card__c buildAchievementRecord(
        Id employeeTimeCardId,
        EmployeeTimeCardTargetAutrAggregator.Result totals
    ) {
        Employee_Time_Card__c rec = new Employee_Time_Card__c(
            Id = employeeTimeCardId,
            Target_Calculation_Pending__c = false,
            Target_Calculation_Error__c = null,
            Walk_in_Revenue__c = totals.ACTWalkinRevenue,
            Walk_in_Revenue_Target__c = totals.TRGWalkinRevenue,
            Walk_in_Visits__c = totals.ACTWalkinVisits,
            Walk_in_Visits_Target__c = totals.TRGWalkInVisits,
            Al_Mokhtabar_Corp_Revenue__c = totals.ACT_AlMokhtabarCorpRev,
            Al_Mokhtabar_Corp_Revenue_Target__c = totals.TRG_AlMokhtabarCorpRev,
            Al_Borg_Corp_Revenue__c = totals.ACT_AlBorgCorpRev,
            Al_Borg_Corp_Revenue_Target__c = totals.TRG_AlBorgCorpRev,
            Al_Borg_Scan_Corp_Revenue__c = totals.ACT_AlBorgScanCorpRev,
            Al_Borg_Scan_Corp_Revenue_Target__c = totals.TRG_AlBorgScanCorpRev,
            Al_Mokhtabar_Corp_Visits__c = totals.ACT_AlMokhtabarCorpVis,
            Al_Mokhtabar_Corp_Visits_Target__c = totals.TRG_AlMokhtabarCorpVis,
            Al_Borg_Corp_Visits__c = totals.ACT_AlBorgCorpVis,
            Al_Borg_Corp_Visits_Target__c = totals.TRG_AlBorgCorpVis,
            Al_Borg_Scan_Corp_Visits__c = totals.ACT_AlBorgScanCorpVis,
            Al_Borg_Scan_Corp_Visits_Target__c = totals.TRG_AlBorgScanCorpVis,
            Al_Mokhtabar_Walk_in_Revenue__c = totals.ACT_AlMokhtabarWalkInRev,
            Al_Mokhtabar_Walk_in_Revenue_Target__c = totals.TRG_AlMokhtabarWalkInRev,
            Al_Borg_Walk_in_Revenue__c = totals.ACT_AlBorgWalkInRev,
            Al_Borg_Walk_in_Revenue_Target__c = totals.TRG_AlBorgWalkInRev,
            Al_Borg_Scan_Walk_in_Revenue__c = totals.ACT_AlBorgScanWalkInRev,
            Al_Borg_Scan_Walk_in_Revenue_Target__c = totals.TRG_AlBorgScanWalkInRev,
            Al_Mokhtabar_Walk_in_Visits__c = totals.ACT_AlMokhtabarWalkInVis,
            Al_Mokhtabar_Walk_in_Visits_Target__c = totals.TRG_AlMokhtabarWalkInVis,
            Al_Borg_Walk_in_Visits__c = totals.ACT_AlBorgWalkInVis,
            Al_Borg_Walk_in_Visits_Target__c = totals.TRG_AlBorgWalkInVis,
            Al_Borg_Scan_Walk_in_Visits__c = totals.ACT_AlBorgScanWalkInVis,
            Al_Borg_Scan_Walk_in_Visits_Target__c = totals.TRG_AlBorgScanWalkInVis,
            Walk_in_Revenue_Ach__c = achievementPercent(totals.ACTWalkinRevenue, totals.TRGWalkinRevenue),
            Walk_in_Visits_Ach__c = achievementPercent(totals.ACTWalkinVisits, totals.TRGWalkInVisits),
            Al_Mokhtabar_Walk_in_Revenue_Ach__c = achievementPercent(
                totals.ACT_AlMokhtabarWalkInRev,
                totals.TRG_AlMokhtabarWalkInRev
            ),
            Al_Borg_Walk_in_Revenue_Ach__c = achievementPercent(
                totals.ACT_AlBorgWalkInRev,
                totals.TRG_AlBorgWalkInRev
            ),
            Al_Borg_Scan_Walk_in_Revenue_Ach__c = achievementPercent(
                totals.ACT_AlBorgScanWalkInRev,
                totals.TRG_AlBorgScanWalkInRev
            ),
            Al_Mokhtabar_Walk_in_Visits_Ach__c = achievementPercent(
                totals.ACT_AlMokhtabarWalkInVis,
                totals.TRG_AlMokhtabarWalkInVis
            ),
            Al_Borg_Walk_in_Visits_Ach__c = achievementPercent(
                totals.ACT_AlBorgWalkInVis,
                totals.TRG_AlBorgWalkInVis
            ),
            Al_Borg_Scan_Walk_in_Visits_Ach__c = achievementPercent(
                totals.ACT_AlBorgScanWalkInVis,
                totals.TRG_AlBorgScanWalkInVis
            ),
            Al_Mokhtabar_Corp_Revenue_Ach__c = achievementPercent(
                totals.ACT_AlMokhtabarCorpRev,
                totals.TRG_AlMokhtabarCorpRev
            ),
            Al_Mokhtabar_Corp_Visits_Ach__c = achievementPercent(
                totals.ACT_AlMokhtabarCorpVis,
                totals.TRG_AlMokhtabarCorpVis
            ),
            Al_Borg_Corp_Revenue_Ach__c = achievementPercent(totals.ACT_AlBorgCorpRev, totals.TRG_AlBorgCorpRev),
            Al_Borg_Corp_Visits_Ach__c = achievementPercent(totals.ACT_AlBorgCorpVis, totals.TRG_AlBorgCorpVis),
            Al_Borg_Scan_Corp_Revenue_Ach__c = achievementPercent(
                totals.ACT_AlBorgScanCorpRev,
                totals.TRG_AlBorgScanCorpRev
            ),
            Al_Borg_Scan_Corp_Visits_Ach__c = achievementPercent(
                totals.ACT_AlBorgScanCorpVis,
                totals.TRG_AlBorgScanCorpVis
            ),
            Targets_Last_Updated__c = System.now(),
            Target_Agg_AUTR_Count__c = totals.autrRecordsProcessed == null
                ? 0
                : totals.autrRecordsProcessed,
            Target_Calculation_Status__c = STATUS_COMPLETE
        );
        ETCTargetAggCheckpointService.applyClearToRecord(rec);
        return rec;
    }

    public static Decimal achievementPercent(Decimal actual, Decimal target) {
        if (target == null || target == 0) {
            return 0;
        }
        if (actual == null) {
            actual = 0;
        }
        return roundAchievementPercent((actual / target) * 100);
    }

    /** Rounds stored or computed achievement % to the nearest whole number for display and tier lookups. */
    public static Decimal roundAchievementPercent(Decimal percentPoints) {
        if (percentPoints == null) {
            return 0;
        }
        return percentPoints.setScale(ACHIEVEMENT_PERCENT_SCALE, RoundingMode.HALF_UP);
    }
}