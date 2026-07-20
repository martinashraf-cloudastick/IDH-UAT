public with sharing class MonthlyTargetAdjustmentController {
    
    private static final Integer currentYear = Date.today().year();
    private static final Integer lastYear = Date.today().year() - 1;
    
    @AuraEnabled(cacheable=true)
    public static List<MonthOption> getMonthOptions() {
        List<MonthOption> options = new List<MonthOption>();
        List<String> monthNames = new List<String>{
            'January', 'February', 'March', 'April', 'May', 'June',
            'July', 'August', 'September', 'October', 'November', 'December'
        };
        
        for (Integer i = 0; i < monthNames.size(); i++) {
            options.add(new MonthOption(monthNames[i], String.valueOf(i + 1)));
        }
        
        return options;
    }
    
    @AuraEnabled
    public static List<MonthlyTargetWrapper> getMonthlyTargets(String recordId, List<String> selectedMonths, String subCompany, String targetType, String revenueOf) {
        System.debug('getMonthlyTargets called with selectedMonths=' + selectedMonths + ', subCompany=' + subCompany + ', targetType=' + targetType);
        try {
            if (selectedMonths == null || selectedMonths.isEmpty()) {
                throw new AuraHandledException('Please select at least one month.');
            }
            
            if (String.isBlank(revenueOf)) {
                revenueOf = subCompany;
            }
            
            // Convert month strings to integers
            List<Integer> monthNumbers = new List<Integer>();
            for (String month : selectedMonths) {
                monthNumbers.add(Integer.valueOf(month));
            }
            
            // Build dynamic query based on target type and sub company
            Map<String, String> result = getTargetRevenueFieldsNames(revenueOf, targetType);
            System.debug('Determined fields: ' + result);
            String targetField = result.get('targetField');
            String revenueField = result.get('revenueField');
            if (String.isBlank(targetField) || String.isBlank(revenueField)) {
                throw new AuraHandledException('Unable to determine target field for the selected Sub Company and Target Type.');
            }
            
            // Query monthly AccountTargetRevenue records
            String ParentYearTargetField = 'Yearly_Account_Revenue__r.' + targetField;
            String currentYearMonthsQuery = 'SELECT Id, Account__c, Account__r.Name, Month__c, Parent_Year__c, ' + revenueField + ', ' + targetField + ', ' + ParentYearTargetField +
                ' FROM AccountTargetRevenue__c ' +
                ' WHERE Account__c = :recordId AND Type__c = \'Month\' AND Parent_Year__c = :currentYear AND Month__c IN :monthNumbers ORDER BY Month__c LIMIT 12';
            
            List<AccountTargetRevenue__c> currentYearMonthlyAtrs = Database.query(currentYearMonthsQuery);
            System.debug('currentYearMonthlyAtrs retrieved: ' + currentYearMonthlyAtrs.size());
            System.debug('currentYearMonthlyAtrs: ' + currentYearMonthlyAtrs);
            
            if (currentYearMonthlyAtrs.isEmpty()) {
                return null;
            }
            
            AccountTargetRevenue__c parentYear = (AccountTargetRevenue__c)currentYearMonthlyAtrs[0].getSObject('Yearly_Account_Revenue__r');
            
            if (parentYear == null) {
                throw new AuraHandledException('Parent Yearly Account Target Revenue record not found for the current year.');
            }
            
            // Get last Year records
            String lastYearQuery = 'SELECT Id, Account__c, Year__c, ' + revenueField + ', (SELECT Id, Month__c, ' + revenueField + ' FROM Account_Target_Revenues__r WHERE Type__c = \'Month\' AND Month__c IN :monthNumbers LIMIT 12) ' + 'FROM AccountTargetRevenue__c ' +
                'WHERE Account__c = :recordId AND Type__c = \'Year\' AND Year__c = :lastYear LIMIT 1';
            System.debug('Last Year Query: ' + lastYearQuery);
            List<AccountTargetRevenue__c> lastYearAtr = Database.query(lastYearQuery);
            
            Map<Integer, Decimal> lastYearMonthRevenueShare = new Map<Integer, Decimal>();
            if (lastYearAtr != null && !lastYearAtr.isEmpty()) {
                for (AccountTargetRevenue__c yearRecord : lastYearAtr) {
                    if (yearRecord.Account_Target_Revenues__r != null) {
                        Decimal totalLastYearValue = (Decimal)yearRecord.get(revenueField);
                        for (AccountTargetRevenue__c monthRecord : yearRecord.Account_Target_Revenues__r) {
                            if (monthRecord.Month__c != null) {
                                Decimal lastYearValue = (Decimal)monthRecord.get(revenueField);
                                if (totalLastYearValue != null && totalLastYearValue != 0 && lastYearValue != null) {
                                    lastYearMonthRevenueShare.put(monthRecord.Month__c.intValue(), (lastYearValue / totalLastYearValue) * 100);
                                } else {
                                    lastYearMonthRevenueShare.put(monthRecord.Month__c.intValue(), 0);
                                }
                            }
                        }
                    }
                }
            }
            System.debug('Last Year Month Revenue Share: ' + lastYearMonthRevenueShare);
            // Wrap results
            List<MonthlyTargetWrapper> wrappers = new List<MonthlyTargetWrapper>();
            for (AccountTargetRevenue__c atr : currentYearMonthlyAtrs) {
                MonthlyTargetWrapper wrapper = new MonthlyTargetWrapper();
                wrapper.recordId = atr.Id;
                wrapper.accountId = atr.Account__c;
                wrapper.accountName = (atr.Account__r != null) ? atr.Account__r.Name : '';
                wrapper.monthNumber = (atr.Month__c != null) ? atr.Month__c.intValue() : 0;
                wrapper.year = (atr.Parent_Year__c != null) ? atr.Parent_Year__c.intValue() : 0;
                wrapper.currentYearTarget = (Decimal)parentYear.get(targetField);
                wrapper.currentTarget = (Decimal)atr.get(targetField);
                wrapper.revenue = (Decimal)atr.get(revenueField);
                System.debug('Wrapper revenue for month ' + wrapper.monthNumber + ': ' + wrapper.revenue);
                wrapper.targetField = targetField;
                wrapper.factorIncrease = 100.0;
                wrapper.newTarget = wrapper.currentTarget;
                wrapper.lastYearTargetShare = (wrapper.monthNumber != 0 && lastYearMonthRevenueShare.containsKey(wrapper.monthNumber))
                    ? lastYearMonthRevenueShare.get(wrapper.monthNumber) : 0;
                wrappers.add(wrapper);
                System.debug('Added wrapper: ' + wrapper);
            }
            
            // --- Holiday counting (delegates to HolidayRecurrenceUtility for correct recurrence handling) ---
            // Single SOQL: all recurring holidays + non-recurring inside the current year window.
            Date startOfYear = Date.newInstance(currentYear, 1, 1);
            Date endOfYear = Date.newInstance(currentYear, 12, 31);
            List<Holiday> holidays = [
                SELECT Id, ActivityDate, IsRecurrence, RecurrenceStartDate, RecurrenceEndDateOnly,
                       RecurrenceType, RecurrenceInterval, RecurrenceDayOfWeekMask,
                       RecurrenceDayOfMonth, RecurrenceMonthOfYear, RecurrenceInstance
                FROM Holiday
                WHERE IsRecurrence = true
                   OR (ActivityDate >= :startOfYear AND ActivityDate <= :endOfYear)
            ];

            // Bucket the expanded dates by (year, month) for fast wrapper assignment
            Map<String, Integer> countsByYearMonth = new Map<String, Integer>();
            for (Integer m = 1; m <= 12; m++) {
                Date mStart = Date.newInstance(currentYear, m, 1);
                Date mEnd = Date.newInstance(currentYear, m, Date.daysInMonth(currentYear, m));
                Set<Date> dates = HolidayRecurrenceUtility.expandHolidayDates(holidays, mStart, mEnd);
                countsByYearMonth.put(currentYear + '-' + m, dates.size());
            }

            for (MonthlyTargetWrapper w : wrappers) {
                String key = w.year + '-' + w.monthNumber;
                w.numHolidays = countsByYearMonth.containsKey(key) ? countsByYearMonth.get(key) : 0;
            }
            
            return wrappers;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching monthly targets: ' + e.getMessage());
        }
    }
    
    @AuraEnabled
    public static void updateMonthlyTargets(List<MonthlyTargetWrapper> targets) {
        System.debug('updateMonthlyTargets called with targets: ' + targets);
        try {
            List<AccountTargetRevenue__c> recordsToUpdate = new List<AccountTargetRevenue__c>();
            for (MonthlyTargetWrapper wrapper : targets) {
                if (String.isNotBlank(wrapper.recordId) && String.isNotBlank(wrapper.targetField) && wrapper.newTarget != null) {
                    AccountTargetRevenue__c atr = new AccountTargetRevenue__c(Id = wrapper.recordId);
                    atr.put(wrapper.targetField, wrapper.newTarget);
                    recordsToUpdate.add(atr);
                }
            }
            
            if (!recordsToUpdate.isEmpty()) {
                Database.SaveResult[] results = Database.update(recordsToUpdate, false);
                // Check for errors
                for (Integer i = 0; i < results.size(); i++) {
                    if (!results[i].isSuccess()) {
                        String errorMsg = 'Failed to update record ' + recordsToUpdate[i].Id + ': ';
                        for (Database.Error err : results[i].getErrors()) {
                            errorMsg += err.getMessage() + ' ';
                        }
                        System.debug('errorMsg: ' + errorMsg);
                        throw new AuraHandledException(errorMsg);
                    }
                }
            }
            
        } catch (Exception e) {
            System.debug('Exception in updateMonthlyTargets: ' + e);
            throw new AuraHandledException('Error updating monthly targets: ' + e.getMessage());
        }
    }
    
    @AuraEnabled
    public static Decimal getAverageRevenue(String accountId, List<Integer> months, String revenueOf, String targetType) {
        try {
            if (months == null || months.isEmpty()) {
                throw new AuraHandledException('Please select at least one month.');
            }
            
            // Get the revenue field
            Map<String, String> result = getTargetRevenueFieldsNames(revenueOf, targetType);
            String revenueField = result.get('revenueField');
            if (String.isBlank(revenueField)) {
                throw new AuraHandledException('Unable to determine revenue field.');
            }
            
            // Query last year monthly records
            String query = 'SELECT ' + revenueField + ' FROM AccountTargetRevenue__c ' +
                'WHERE Account__c = :accountId AND Type__c = \'Month\' AND Year__c = :lastYear AND Month__c IN :months';
            
            List<AccountTargetRevenue__c> records = Database.query(query);
            
            if (records.isEmpty()) {
                return 0;
            }
            
            Decimal total = 0;
            for (AccountTargetRevenue__c rec : records) {
                total += (Decimal)rec.get(revenueField);
            }
            
            return total / records.size();
            
        } catch (Exception e) {
            throw new AuraHandledException('Error calculating average revenue: ' + e.getMessage());
        }
    }
    
    public static Map<String, String> getTargetRevenueFieldsNames(String revenueOf, String targetType) {
        String targetField;
        String revenueField;
        if (targetType == 'Revenue') {
            if (revenueOf == 'Al Borg') {
                targetField = 'Al_borg_Planned_Target__c';
                revenueField = 'AlBorg_Revenue__c';
            } else if (revenueOf == 'Borgscan') {
                targetField = 'Al_Borgscan_Planned_Target__c';
                revenueField = 'AlBorgscan_Revenue__c';
            } else if (revenueOf == 'Al Mokhtabar') {
                targetField = 'Al_Mokhtabar_Planned_Target__c';
                revenueField = 'AlMokhtabar_Revenue__c';
            } else if (revenueOf == 'Corporate') {
                targetField = 'Corporate_Planned_Target__c';
                revenueField = 'Corporate_Revenue__c';
            } else if (revenueOf == 'Walkin') {
                targetField = 'Walkin_Planned_Target__c';
                revenueField = 'Walkin_Revenue__c';
            }
        } else if (targetType == 'Tests') {
            if (revenueOf == 'Al Borg') {
                targetField = 'AlBorg_Tests_Planned_Target__c';
                revenueField = 'AlBorgNumberofTests__c';
            } else if (revenueOf == 'Borgscan') {
                targetField = 'AlBorgscan_Tests_Planned_Target__c';
                revenueField = 'AlBorgscanNumberofTests__c';
            } else if (revenueOf == 'Al Mokhtabar') {
                targetField = 'AlMokhtabar_Tests_Planned_Target__c';
                revenueField = 'AlMokhtabarNumberofTests__c';
            }
        } else if (targetType == 'Visits') {
            if (revenueOf == 'Al Borg') {
                targetField = 'AlBorg_Visits_Planned_Target__c';
                revenueField = 'AlBorgNumberofVisits__c';
            } else if (revenueOf == 'Borgscan') {
                targetField = 'AlBorgscan_Visits_Planned_Target__c';
                revenueField = 'AlBorgscanNumberofVisits__c';
            } else if (revenueOf == 'Al Mokhtabar') {
                targetField = 'AlMokhtabar_Visits_Planned_Target__c';
                revenueField = 'AlMokhtabarNumberofvisits__c';
            }
        }
        
        Map<String, String> result = new Map<String, String>();
        result.put('targetField', targetField);
        result.put('revenueField', revenueField);
        return result;
    }
    
    // Wrapper classes
    public class MonthOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
        
        public MonthOption(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
    
    public class MonthlyTargetWrapper {
        @AuraEnabled public String recordId { get; set; }
        @AuraEnabled public String accountId { get; set; }
        @AuraEnabled public String accountName { get; set; }
        @AuraEnabled public Integer monthNumber { get; set; }
        @AuraEnabled public Integer year { get; set; }
        @AuraEnabled public Decimal currentTarget { get; set; }
        @AuraEnabled public Decimal revenue { get; set; }
        @AuraEnabled public Decimal factorIncrease { get; set; }
        @AuraEnabled public Decimal newTarget { get; set; }
        @AuraEnabled public Integer numHolidays { get; set; }
        @AuraEnabled public String targetField { get; set; }
        @AuraEnabled public Decimal lastYearTargetShare { get; set; }
        @AuraEnabled public Decimal currentYearTarget { get; set; }
        
        public MonthlyTargetWrapper() {
            // No-arg constructor
        }
        public MonthlyTargetWrapper(
            String recordId,
        String accountId,
        String accountName,
        Integer monthNumber,
        Integer year,
        Decimal currentTarget,
        Decimal factorIncrease,
        Decimal newTarget,
        String targetField,
        Decimal revenue,
        Decimal lastYearTargetShare,
        Decimal currentYearTarget
        ) {
            this.recordId = recordId;
            this.accountId = accountId;
            this.accountName = accountName;
            this.monthNumber = monthNumber;
            this.year = year;
            this.currentTarget = currentTarget;
            this.factorIncrease = factorIncrease;
            this.newTarget = newTarget;
            this.targetField = targetField;
            this.revenue = revenue;
            this.lastYearTargetShare = lastYearTargetShare;
            this.currentYearTarget = currentYearTarget;
        }
    }
}