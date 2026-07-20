/**
 * Salary load/save and CSV import for Admin Console monthly salaries.
 */
public without sharing class EmployeeTimeCardSalaryService {

    public static final String SALARY_PERMISSION = 'Manage_Monthly_Salaries';
    public static final String COPY_MODE_OVERWRITE = 'OVERWRITE';
    public static final String COPY_MODE_FILL_BLANKS = 'FILL_BLANKS';
    private static final Integer MIN_YEAR = 2020;
    private static final Integer MAX_YEAR = 2035;

    public class SalaryRow {
        @AuraEnabled public String timeCardId { get; set; }
        @AuraEnabled public String employeeId { get; set; }
        @AuraEnabled public String employeeName { get; set; }
        @AuraEnabled public String company { get; set; }
        @AuraEnabled public String segment { get; set; }
        @AuraEnabled public Decimal salary { get; set; }
        @AuraEnabled public Boolean locked { get; set; }
        @AuraEnabled public Date monthStart { get; set; }
    }

    public class SalaryUpdate {
        @AuraEnabled public String timeCardId { get; set; }
        @AuraEnabled public Decimal salary { get; set; }
    }

    public class SaveSalaryResult {
        @AuraEnabled public Integer updatedCount { get; set; }
        @AuraEnabled public String batchJobId { get; set; }
        @AuraEnabled public String message { get; set; }
    }

    public class PreviewCsvResponse {
        @AuraEnabled public Integer totalRows { get; set; }
        @AuraEnabled public Integer errorRowsCount { get; set; }
        @AuraEnabled public List<String> validationErrors { get; set; }
        @AuraEnabled public Integer validRowsCount { get; set; }
    }

    public class ProcessCsvResponse {
        @AuraEnabled public Boolean isSuccess { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public String batchJobId { get; set; }
    }

    public class CopyPreviewRow {
        @AuraEnabled public String employeeId { get; set; }
        @AuraEnabled public String employeeName { get; set; }
        @AuraEnabled public String targetTimeCardId { get; set; }
        @AuraEnabled public Decimal sourceSalary { get; set; }
        @AuraEnabled public Decimal targetSalary { get; set; }
        @AuraEnabled public Decimal newSalary { get; set; }
        @AuraEnabled public Boolean willUpdate { get; set; }
        @AuraEnabled public String status { get; set; }
    }

    public class CopyPreviewResponse {
        @AuraEnabled public Integer totalSource { get; set; }
        @AuraEnabled public Integer willUpdateCount { get; set; }
        @AuraEnabled public Integer skipCount { get; set; }
        @AuraEnabled public List<CopyPreviewRow> previewRows { get; set; }
        @AuraEnabled public List<String> warnings { get; set; }
    }

    public class CopySalariesResult {
        @AuraEnabled public Integer updatedCount { get; set; }
        @AuraEnabled public String batchJobId { get; set; }
        @AuraEnabled public String message { get; set; }
    }

    public static void assertSalaryPermission() {
        if (!FeatureManagement.checkPermission(SALARY_PERMISSION)) {
            throw new AuraHandledException('You are not authorized to manage monthly salaries.');
        }
    }

    public static void validateYearMonth(Integer year, Integer month) {
        if (year == null || month == null) {
            throw new AuraHandledException('Year and month are required.');
        }
        if (month < 1 || month > 12) {
            throw new AuraHandledException('Month must be between 1 and 12.');
        }
        if (year < MIN_YEAR || year > MAX_YEAR) {
            throw new AuraHandledException('Year must be between ' + MIN_YEAR + ' and ' + MAX_YEAR + '.');
        }
    }

    public static MonthRange monthRange(Integer year, Integer month) {
        Date monthStart = Date.newInstance(year, month, 1);
        Date monthEnd = monthStart.addMonths(1).addDays(-1);
        MonthRange range = new MonthRange();
        range.monthStart = monthStart;
        range.monthEnd = monthEnd;
        return range;
    }

    public class MonthRange {
        public Date monthStart;
        public Date monthEnd;
    }

    public static List<SalaryRow> loadMonthlySalaries(Integer year, Integer month) {
        assertSalaryPermission();
        validateYearMonth(year, month);
        MonthRange range = monthRange(year, month);

        List<SalaryRow> rows = new List<SalaryRow>();
        for (Employee_Time_Card__c card : [
            SELECT
                Id,
                Employee__c,
                Employee__r.Name,
                Employee__r.Company__c,
                Employee__r.BusinessSegment__c,
                Salary_This_Month__c,
                Do_Not_Calculate_Targets__c,
                Time_Card_Month_Start_Date__c
            FROM Employee_Time_Card__c
            WHERE
                Employee__c != NULL
                AND Time_Card_Month_Start_Date__c >= :range.monthStart
                AND Time_Card_Month_Start_Date__c <= :range.monthEnd
            ORDER BY Employee__r.Name ASC
            LIMIT 5000
        ]) {
            SalaryRow row = new SalaryRow();
            row.timeCardId = card.Id;
            row.employeeId = card.Employee__c;
            row.employeeName = card.Employee__r.Name;
            row.company = card.Employee__r.Company__c;
            row.segment = card.Employee__r.BusinessSegment__c;
            row.salary = card.Salary_This_Month__c;
            row.locked = card.Do_Not_Calculate_Targets__c == true;
            row.monthStart = card.Time_Card_Month_Start_Date__c;
            rows.add(row);
        }
        return rows;
    }

    public static SaveSalaryResult saveSalaryUpdates(List<SalaryUpdate> updates) {
        assertSalaryPermission();
        if (updates == null || updates.isEmpty()) {
            throw new AuraHandledException('No salary updates provided.');
        }

        Set<Id> timeCardIds = new Set<Id>();
        Map<Id, Decimal> salaryByCard = new Map<Id, Decimal>();
        for (SalaryUpdate upd : updates) {
            if (upd == null || String.isBlank(upd.timeCardId)) {
                continue;
            }
            Id cardId = (Id) upd.timeCardId;
            timeCardIds.add(cardId);
            salaryByCard.put(cardId, upd.salary);
        }
        if (timeCardIds.isEmpty()) {
            throw new AuraHandledException('No valid time card ids in updates.');
        }

        Map<Id, Employee_Time_Card__c> existing = new Map<Id, Employee_Time_Card__c>([
            SELECT Id, Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE Id IN :timeCardIds
        ]);

        List<Employee_Time_Card__c> toUpdate = new List<Employee_Time_Card__c>();
        for (Id cardId : timeCardIds) {
            Employee_Time_Card__c card = existing.get(cardId);
            if (card == null) {
                throw new AuraHandledException('Time card not found: ' + cardId);
            }
            if (card.Do_Not_Calculate_Targets__c == true) {
                throw new AuraHandledException('Cannot edit salary on a locked time card.');
            }
            Employee_Time_Card__c salaryUpdate = new Employee_Time_Card__c(
                Id = cardId,
                Salary_This_Month__c = salaryByCard.get(cardId),
                Target_Calculation_Pending__c = true,
                Target_Calculation_Error__c = null
            );
            ETCTargetAggCheckpointService.applyClearToRecord(salaryUpdate);
            toUpdate.add(salaryUpdate);
        }

        update toUpdate;
        return enqueueRecalcResult(toUpdate.size(), new List<Id>(timeCardIds));
    }

    @AuraEnabled
    public static PreviewCsvResponse previewSalaryCsv(Integer year, Integer month, List<Object> rowsData) {
        assertSalaryPermission();
        validateYearMonth(year, month);
        List<String> errors = validateCsvRows(year, month, rowsData, false);
        Integer total = rowsData == null ? 0 : rowsData.size();
        PreviewCsvResponse response = new PreviewCsvResponse();
        response.totalRows = total;
        response.validationErrors = errors;
        response.errorRowsCount = errors.isEmpty() ? 0 : total;
        response.validRowsCount = errors.isEmpty() ? total : 0;
        return response;
    }

    public static CopyPreviewResponse previewCopySalaries(
        Integer sourceYear,
        Integer sourceMonth,
        Integer targetYear,
        Integer targetMonth,
        String copyMode
    ) {
        assertSalaryPermission();
        CopyPlan plan = buildCopyPlan(sourceYear, sourceMonth, targetYear, targetMonth, copyMode);
        CopyPreviewResponse response = new CopyPreviewResponse();
        response.totalSource = plan.previewRows.size();
        response.willUpdateCount = plan.willUpdateCount;
        response.skipCount = plan.skipCount;
        response.previewRows = plan.previewRows;
        response.warnings = plan.warnings;
        return response;
    }

    public static CopySalariesResult processCopySalaries(
        Integer sourceYear,
        Integer sourceMonth,
        Integer targetYear,
        Integer targetMonth,
        String copyMode
    ) {
        assertSalaryPermission();
        CopyPlan plan = buildCopyPlan(sourceYear, sourceMonth, targetYear, targetMonth, copyMode);
        if (plan.updates.isEmpty()) {
            throw new AuraHandledException('No salaries eligible to copy for the selected months and mode.');
        }

        update plan.updates;
        List<Id> updatedIds = new List<Id>();
        for (Employee_Time_Card__c card : plan.updates) {
            updatedIds.add(card.Id);
        }
        SaveSalaryResult recalc = enqueueRecalcResult(plan.updates.size(), updatedIds);

        CopySalariesResult result = new CopySalariesResult();
        result.updatedCount = recalc.updatedCount;
        result.batchJobId = recalc.batchJobId;
        result.message = recalc.message;
        return result;
    }

    @AuraEnabled
    public static ProcessCsvResponse processSalaryCsv(Integer year, Integer month, List<Object> rowsData) {
        assertSalaryPermission();
        validateYearMonth(year, month);
        if (rowsData == null || rowsData.isEmpty()) {
            throw new AuraHandledException('Missing CSV data');
        }

        List<String> errors = validateCsvRows(year, month, rowsData, true);
        if (!errors.isEmpty()) {
            ProcessCsvResponse fail = new ProcessCsvResponse();
            fail.isSuccess = false;
            fail.message = 'Fix validation errors before importing.';
            return fail;
        }

        MonthRange range = monthRange(year, month);
        List<Map<String, String>> normalized = normalizeCsvRows(rowsData);
        Set<String> employeeIds = new Set<String>();
        for (Map<String, String> row : normalized) {
            if (row.containsKey('employeeId')) {
                employeeIds.add(row.get('employeeId'));
            }
        }

        Map<String, Employee_Time_Card__c> cardByEmployee = new Map<String, Employee_Time_Card__c>();
        for (Employee_Time_Card__c card : [
            SELECT Id, Employee__c, Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE
                Employee__c IN :employeeIds
                AND Time_Card_Month_Start_Date__c >= :range.monthStart
                AND Time_Card_Month_Start_Date__c <= :range.monthEnd
        ]) {
            cardByEmployee.put(String.valueOf(card.Employee__c), card);
        }

        List<Employee_Time_Card__c> toUpdate = new List<Employee_Time_Card__c>();
        List<Id> updatedIds = new List<Id>();
        for (Map<String, String> row : normalized) {
            String empId = row.get('employeeId');
            Employee_Time_Card__c card = cardByEmployee.get(empId);
            if (card == null) {
                continue;
            }
            Decimal salary = Decimal.valueOf(row.get('salary'));
            Employee_Time_Card__c salaryUpdate = new Employee_Time_Card__c(
                Id = card.Id,
                Salary_This_Month__c = salary,
                Target_Calculation_Pending__c = true,
                Target_Calculation_Error__c = null
            );
            ETCTargetAggCheckpointService.applyClearToRecord(salaryUpdate);
            toUpdate.add(salaryUpdate);
            updatedIds.add(card.Id);
        }

        if (toUpdate.isEmpty()) {
            throw new AuraHandledException('No valid records to update.');
        }

        update toUpdate;
        SaveSalaryResult recalc = enqueueRecalcResult(toUpdate.size(), updatedIds);

        ProcessCsvResponse response = new ProcessCsvResponse();
        response.isSuccess = true;
        response.message = recalc.message;
        response.batchJobId = recalc.batchJobId;
        return response;
    }

    private class CopyPlan {
        public List<CopyPreviewRow> previewRows = new List<CopyPreviewRow>();
        public List<Employee_Time_Card__c> updates = new List<Employee_Time_Card__c>();
        public List<String> warnings = new List<String>();
        public Integer willUpdateCount = 0;
        public Integer skipCount = 0;
    }

    private static CopyPlan buildCopyPlan(
        Integer sourceYear,
        Integer sourceMonth,
        Integer targetYear,
        Integer targetMonth,
        String copyMode
    ) {
        validateYearMonth(sourceYear, sourceMonth);
        validateYearMonth(targetYear, targetMonth);
        validateCopyMode(copyMode);

        MonthRange sourceRange = monthRange(sourceYear, sourceMonth);
        MonthRange targetRange = monthRange(targetYear, targetMonth);
        if (sourceRange.monthStart == targetRange.monthStart) {
            throw new AuraHandledException('Source and target month must be different.');
        }

        List<Employee_Time_Card__c> sourceCards = [
            SELECT
                Employee__c,
                Employee__r.Name,
                Salary_This_Month__c
            FROM Employee_Time_Card__c
            WHERE
                Employee__c != NULL
                AND Time_Card_Month_Start_Date__c >= :sourceRange.monthStart
                AND Time_Card_Month_Start_Date__c <= :sourceRange.monthEnd
            ORDER BY Employee__r.Name ASC
            LIMIT 5000
        ];

        Set<Id> employeeIds = new Set<Id>();
        for (Employee_Time_Card__c sourceCard : sourceCards) {
            employeeIds.add(sourceCard.Employee__c);
        }

        Map<Id, Employee_Time_Card__c> targetByEmployee = new Map<Id, Employee_Time_Card__c>();
        if (!employeeIds.isEmpty()) {
            for (Employee_Time_Card__c targetCard : [
                SELECT Id, Employee__c, Salary_This_Month__c, Do_Not_Calculate_Targets__c
                FROM Employee_Time_Card__c
                WHERE
                    Employee__c IN :employeeIds
                    AND Time_Card_Month_Start_Date__c >= :targetRange.monthStart
                    AND Time_Card_Month_Start_Date__c <= :targetRange.monthEnd
            ]) {
                targetByEmployee.put(targetCard.Employee__c, targetCard);
            }
        }

        CopyPlan plan = new CopyPlan();
        for (Employee_Time_Card__c sourceCard : sourceCards) {
            CopyPreviewRow row = new CopyPreviewRow();
            row.employeeId = sourceCard.Employee__c;
            row.employeeName = sourceCard.Employee__r.Name;
            row.sourceSalary = sourceCard.Salary_This_Month__c;

            Employee_Time_Card__c targetCard = targetByEmployee.get(sourceCard.Employee__c);
            if (targetCard == null) {
                row.status = 'Skipped no target card';
                plan.skipCount++;
                plan.warnings.add(sourceCard.Employee__r.Name + ': no time card in target month.');
                plan.previewRows.add(row);
                continue;
            }

            row.targetTimeCardId = targetCard.Id;
            row.targetSalary = targetCard.Salary_This_Month__c;

            if (targetCard.Do_Not_Calculate_Targets__c == true) {
                row.status = 'Skipped locked';
                plan.skipCount++;
                plan.warnings.add(sourceCard.Employee__r.Name + ': target time card is locked.');
                plan.previewRows.add(row);
                continue;
            }

            if (sourceCard.Salary_This_Month__c == null) {
                row.status = 'Skipped blank source';
                plan.skipCount++;
                plan.previewRows.add(row);
                continue;
            }

            if (
                copyMode == COPY_MODE_FILL_BLANKS
                && targetCard.Salary_This_Month__c != null
            ) {
                row.status = 'Skipped already set';
                plan.skipCount++;
                plan.previewRows.add(row);
                continue;
            }

            row.newSalary = sourceCard.Salary_This_Month__c;
            row.willUpdate = true;
            row.status = 'Will update';
            plan.willUpdateCount++;
            plan.previewRows.add(row);

            Employee_Time_Card__c salaryUpdate = new Employee_Time_Card__c(
                Id = targetCard.Id,
                Salary_This_Month__c = sourceCard.Salary_This_Month__c,
                Target_Calculation_Pending__c = true,
                Target_Calculation_Error__c = null
            );
            ETCTargetAggCheckpointService.applyClearToRecord(salaryUpdate);
            plan.updates.add(salaryUpdate);
        }

        return plan;
    }

    private static void validateCopyMode(String copyMode) {
        if (
            copyMode != COPY_MODE_OVERWRITE
            && copyMode != COPY_MODE_FILL_BLANKS
        ) {
            throw new AuraHandledException('Copy mode must be OVERWRITE or FILL_BLANKS.');
        }
    }

    private static SaveSalaryResult enqueueRecalcResult(Integer count, List<Id> timeCardIds) {
        Id jobId = Database.executeBatch(new EmployeeTimeCardTargetCalcBatch(timeCardIds), 50);
        SaveSalaryResult result = new SaveSalaryResult();
        result.updatedCount = count;
        result.batchJobId = String.valueOf(jobId);
        result.message = count + ' salary record(s) updated. Target recalculation job queued.';
        return result;
    }

    private static List<String> validateCsvRows(
        Integer year,
        Integer month,
        List<Object> rowsData,
        Boolean strictProcess
    ) {
        List<String> errors = new List<String>();
        if (rowsData == null || rowsData.isEmpty()) {
            errors.add('CSV file is empty.');
            return errors;
        }

        MonthRange range = monthRange(year, month);
        List<Map<String, String>> normalized = normalizeCsvRows(rowsData);
        Set<String> employeeIds = new Set<String>();
        Set<String> seenEmployees = new Set<String>();

        for (Integer i = 0; i < normalized.size(); i++) {
            Integer rowNum = i + 2;
            Map<String, String> row = normalized[i];
            String empId = row.get('employeeId');
            String salaryStr = row.get('salary');

            if (String.isBlank(empId)) {
                errors.add('Row ' + rowNum + ': EmployeeId is required.');
                continue;
            }
            if (seenEmployees.contains(empId)) {
                errors.add('Row ' + rowNum + ': Duplicate EmployeeId ' + empId + '.');
                continue;
            }
            seenEmployees.add(empId);
            employeeIds.add(empId);

            if (String.isBlank(salaryStr)) {
                errors.add('Row ' + rowNum + ': Salary is required.');
                continue;
            }
            try {
                Decimal.valueOf(salaryStr);
            } catch (Exception e) {
                errors.add('Row ' + rowNum + ': Salary must be a number.');
            }
        }

        if (employeeIds.isEmpty()) {
            return errors;
        }

        Map<String, Employee_Time_Card__c> cardByEmployee = new Map<String, Employee_Time_Card__c>();
        for (Employee_Time_Card__c card : [
            SELECT Id, Employee__c, Do_Not_Calculate_Targets__c
            FROM Employee_Time_Card__c
            WHERE
                Employee__c IN :employeeIds
                AND Time_Card_Month_Start_Date__c >= :range.monthStart
                AND Time_Card_Month_Start_Date__c <= :range.monthEnd
        ]) {
            cardByEmployee.put(String.valueOf(card.Employee__c), card);
        }

        Set<String> validUserIds = new Set<String>();
        for (User u : [SELECT Id FROM User WHERE Id IN :employeeIds]) {
            validUserIds.add(String.valueOf(u.Id));
        }

        for (Integer i = 0; i < normalized.size(); i++) {
            Integer rowNum = i + 2;
            Map<String, String> row = normalized[i];
            String empId = row.get('employeeId');
            if (String.isBlank(empId)) {
                continue;
            }
            if (!validUserIds.contains(empId)) {
                errors.add('Row ' + rowNum + ': Unknown EmployeeId ' + empId + '.');
                continue;
            }
            Employee_Time_Card__c card = cardByEmployee.get(empId);
            if (card == null) {
                errors.add('Row ' + rowNum + ': No time card for employee in selected month.');
                continue;
            }
            if (card.Do_Not_Calculate_Targets__c == true) {
                errors.add('Row ' + rowNum + ': Time card is locked for commissions.');
            }
        }

        if (strictProcess && !errors.isEmpty()) {
            return errors;
        }
        return errors;
    }

    @TestVisible
    private static List<Map<String, String>> normalizeCsvRows(List<Object> rowsData) {
        List<Map<String, String>> normalized = new List<Map<String, String>>();
        for (Object rowObj : rowsData) {
            Map<String, Object> jsRow;
            if (rowObj instanceof Map<String, Object>) {
                jsRow = (Map<String, Object>) rowObj;
            } else {
                jsRow = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(rowObj));
            }
            Map<String, String> apexRow = new Map<String, String>();
            for (String key : jsRow.keySet()) {
                Object val = jsRow.get(key);
                if (val == null) {
                    continue;
                }
                String normalizedKey = key.replace(' ', '').toLowerCase();
                if (normalizedKey == 'employeeid') {
                    apexRow.put('employeeId', String.valueOf(val).trim());
                } else if (normalizedKey == 'salary') {
                    apexRow.put('salary', String.valueOf(val).trim());
                }
            }
            normalized.add(apexRow);
        }
        return normalized;
    }
}