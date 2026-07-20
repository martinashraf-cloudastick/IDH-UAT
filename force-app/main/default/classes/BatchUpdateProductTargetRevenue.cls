/**
 * @description BatchUpdateProductTargetRevenue processes opportunity line items that have not been allocated
 * and updates the corresponding Product Target Revenue records. It creates missing product target revenue
 * records for both yearly and monthly periods if they don't exist, and allocates revenue from opportunity
 * line items to the appropriate product target revenue records.
 * 
 * The batch job handles both corporate and walk-in revenue tracking, updating both monthly records
 * and their parent yearly records to maintain consistent revenue totals.
 * 
 * @author George Ayman
 */
public class BatchUpdateProductTargetRevenue implements Database.Batchable<SObject> {

    public class BatchFilterException extends Exception {}

    private Integer targetYear;
    private Integer targetMonth;

    /**
     * Default constructor - processes all unallocated OpportunityLineItems.
     */
    public BatchUpdateProductTargetRevenue() {}

    /**
     * Optional override filter - restricts scope to OpportunityLineItems whose parent
     * Opportunity.VisitDate__c falls within the supplied year/month.
     * @param year  4-digit year (required)
     * @param month Month 1-12 (required)
     */
    public BatchUpdateProductTargetRevenue(Integer year, Integer month) {
        System.debug('BatchUpdateProductTargetRevenue override filter - year: ' + year + ', month: ' + month);
        if (year == null) {
            throw new BatchFilterException('Year is required.');
        }
        if (month == null || month < 1 || month > 12) {
            throw new BatchFilterException('Month must be between 1 and 12.');
        }
        this.targetYear  = year;
        this.targetMonth = month;
    }

    public Database.QueryLocator start(Database.BatchableContext BC) {
        System.debug('>>> START method triggered - targetYear: ' + targetYear + ', targetMonth: ' + targetMonth);

        String soql =
            'SELECT Id, Product2Id, UnitPrice, final_Value__c, OpportunityId, ' +
            '       Opportunity.VisitDate__c, Opportunity.Company__c, ' +
            '       Opportunity.Revenue_Type__c, Opportunity.companyId__c, Allocation_Status__c, ' +
            '       Product2.Product_Type__c ' +
            'FROM OpportunityLineItem ' +
            'WHERE Allocation_Status__c = \'Not Allocated\'';

        Date startDate;
        Date endDate;
        if (targetYear != null && targetMonth != null) {
            startDate = Date.newInstance(targetYear, targetMonth, 1);
            endDate   = startDate.addMonths(1);
            soql += ' AND Opportunity.VisitDate__c >= :startDate AND Opportunity.VisitDate__c < :endDate';
        }

        System.debug('BatchUpdateProductTargetRevenue query: ' + soql);
        return Database.getQueryLocator(soql);
    }

    public void execute(Database.BatchableContext BC, List<SObject> scope) {
        System.debug('>>> EXECUTE method triggered');
        if (scope == null || scope.isEmpty()) {
            System.debug('>>> No records to process in execute method');
            return;
        }
        
        List<OpportunityLineItem> items = (List<OpportunityLineItem>)scope;
        Set<String> excludedCodes =
            AllocationExclusionService.getExcludedCodes(AllocationExclusionService.Flow.PRODUCT);
        System.debug('BatchUpdateProductTargetRevenue excluded codes: ' + excludedCodes);
        Integer skippedCount = 0;
        Set<Pair> productYear = new Set<Pair>();
        Map<Trible, List<OpportunityLineItem>> productLineItems = new Map<Trible, List<OpportunityLineItem>>();

        for (OpportunityLineItem item : items) {
            if (item == null || item.Product2Id == null || item.Opportunity == null || item.Opportunity.VisitDate__c == null) {
                System.debug('>>> Skipping line item with null required fields: ' + (item != null ? item.Id : 'null item'));
                continue;
            }
            String typeCode = (item.Product2 == null) ? null : item.Product2.Product_Type__c;
            if (typeCode != null && excludedCodes.contains(typeCode)) {
                item.Allocation_Status__c = 'Excluded';
                skippedCount++;
                continue;
            }

            try {
                Decimal year = item.Opportunity.VisitDate__c.year();
                Decimal month = item.Opportunity.VisitDate__c.month();
                Id productId = item.Product2Id;
                
                Pair pair = new Pair(productId, year);
                Trible trible = new Trible(productId, year, month);
                productYear.add(pair);

                if (!productLineItems.containsKey(trible)) {
                    productLineItems.put(trible, new List<OpportunityLineItem>());
                }
                productLineItems.get(trible).add(item);
            } catch (Exception e) {
                System.debug('>>> Error processing line item ' + item.Id + ': ' + e.getMessage());
            }
        }

        handleMissingProductTargetRevenue(productYear);
        updateProductTargetRevenue(productLineItems);
        System.debug('BatchUpdateProductTargetRevenue skipped ' + skippedCount + ' excluded line items');
        try {
            update items;
        } catch (Exception e) {
            System.debug('Error updating OpportunityLineItem records: ' + e.getMessage());
        }
       
    }

    public static void updateProductTargetRevenue(Map<Trible, List<OpportunityLineItem>> productLineItems) {
        if (productLineItems == null || productLineItems.isEmpty()) {
            System.debug('>>> No product line items to process in updateProductTargetRevenue');
            return;
        }
        
        Set<Id> productIds = new Set<Id>();
        Set<Decimal> yearIds = new Set<Decimal>();
        Set<Decimal> monthIds = new Set<Decimal>();

        for (Trible trible : productLineItems.keySet()) {
            if (trible != null) {
                if (trible.productId != null) productIds.add(trible.productId);
                if (trible.year != null) yearIds.add(trible.year);
                if (trible.month != null) monthIds.add(trible.month);
            }
        }

        Map<Id, Product_Target_Revenue__c> productTargetRevenueYear = new Map<Id, Product_Target_Revenue__c>(
            [SELECT Id, Product__c, Year__c, Month__c, Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c, 
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c
             FROM Product_Target_Revenue__c
             WHERE Product__c IN :productIds AND Year__c IN :yearIds AND Type__c = 'Year']
        );

        List<Product_Target_Revenue__c> productTargetRevenue = [
            SELECT Id, Product__c, Year__c, Month__c, Revenue__c, Current_Year_Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c, 
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c
            FROM Product_Target_Revenue__c
            WHERE Product__c IN :productIds
            AND Year__c IN :yearIds
            AND Month__c IN :monthIds
            AND Type__c = 'Month'
        ];

        List<Id> parentYearIds = new List<Id>();
        Map<Trible, Product_Target_Revenue__c> productTargetRevenueMap = new Map<Trible, Product_Target_Revenue__c>();
        for (Product_Target_Revenue__c ptr : productTargetRevenue) {
            productTargetRevenueMap.put(new Trible(ptr.Product__c, ptr.Year__c, ptr.Month__c), ptr);
            parentYearIds.add(ptr.Current_Year_Revenue__c);
        }

        Map<Id, Product_Target_Revenue__c> parentYear = new Map<Id, Product_Target_Revenue__c>(
            [SELECT Id, Product__c, Year__c, Month__c, Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c, 
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c 
             FROM Product_Target_Revenue__c 
             WHERE Id IN :parentYearIds]
        );

        List<Product_Target_Revenue__c> parentYearList = new List<Product_Target_Revenue__c>(parentYear.values());

        for (Trible t : productLineItems.keySet()) {
            if (t == null) continue;
            
            List<OpportunityLineItem> items = productLineItems.get(t);
            if (items == null || items.isEmpty()) continue;
            
            Product_Target_Revenue__c ptr = productTargetRevenueMap.get(t);
            if (ptr == null) continue;
            
            if (ptr.Current_Year_Revenue__c == null) {
                System.debug('>>> Current_Year_Revenue__c is null for Product_Target_Revenue__c: ' + ptr.Id);
                continue;
            }
            
            Product_Target_Revenue__c parentYearRecord = parentYear.get(ptr.Current_Year_Revenue__c);
            if (parentYearRecord == null) {
                System.debug('>>> Parent year record not found for Current_Year_Revenue__c: ' + ptr.Current_Year_Revenue__c);
                continue;
            }
            
            calculateRevenue(ptr, items, parentYearRecord);
        }

        try {
            update productTargetRevenue;
            update parentYearList;
        } catch (Exception e) {
            System.debug('Error updating Product Target Revenue records: ' + e.getMessage());
        }
    }

    public static void calculateRevenue(Product_Target_Revenue__c ptr, List<OpportunityLineItem> items, Product_Target_Revenue__c parentYearRecord) {
        if (ptr == null || parentYearRecord == null || items == null || items.isEmpty()) {
            System.debug('>>> Null or empty parameters in calculateRevenue method');
            return;
        }
        
        Decimal revenue = 0;
        for (OpportunityLineItem item : items) {
            if (item == null || item.final_Value__c == null) continue;
            
            item.Allocation_Status__c = 'Allocated';
            Decimal itemPrice = item.final_Value__c != null ? item.final_Value__c : 0;
            revenue += itemPrice;
            

            if (ptr.Walkin_Revenue__c == null) ptr.Walkin_Revenue__c = 0;
            if (ptr.Corporate_Revenue__c == null) ptr.Corporate_Revenue__c = 0;
            if (ptr.AlBorg_Revenue__c == null) ptr.AlBorg_Revenue__c = 0;
            if (ptr.AlMokhtabar_Revenue__c == null) ptr.AlMokhtabar_Revenue__c = 0;
            if (ptr.AlBorgscan_Revenue__c == null) ptr.AlBorgscan_Revenue__c = 0;
            
            if (parentYearRecord.Walkin_Revenue__c == null) parentYearRecord.Walkin_Revenue__c = 0;
            if (parentYearRecord.Corporate_Revenue__c == null) parentYearRecord.Corporate_Revenue__c = 0;
            if (parentYearRecord.AlBorg_Revenue__c == null) parentYearRecord.AlBorg_Revenue__c = 0;
            if (parentYearRecord.AlMokhtabar_Revenue__c == null) parentYearRecord.AlMokhtabar_Revenue__c = 0;
            if (parentYearRecord.AlBorgscan_Revenue__c == null) parentYearRecord.AlBorgscan_Revenue__c = 0;
            

            if (item.Opportunity != null) {
                if (item.Opportunity.Revenue_Type__c == 'Walk-in') {
                    ptr.Walkin_Revenue__c += itemPrice;
                    parentYearRecord.Walkin_Revenue__c += itemPrice;
                } else {
                    ptr.Corporate_Revenue__c += itemPrice;
                    parentYearRecord.Corporate_Revenue__c += itemPrice;
                }
                
                String companyId = item.Opportunity.companyId__c;
                if (companyId != null) {
                    if (companyId == '15') {
                        ptr.AlBorg_Revenue__c += itemPrice;
                        parentYearRecord.AlBorg_Revenue__c += itemPrice;
                    } else if (companyId == '10') {
                        ptr.AlMokhtabar_Revenue__c += itemPrice;
                        parentYearRecord.AlMokhtabar_Revenue__c += itemPrice;
                    } else if (companyId == '20') {
                        ptr.AlBorgscan_Revenue__c += itemPrice;
                        parentYearRecord.AlBorgscan_Revenue__c += itemPrice;
                    }
                }
            }
        }
        
        if (ptr.Revenue__c == null) ptr.Revenue__c = 0;
        if (parentYearRecord.Revenue__c == null) parentYearRecord.Revenue__c = 0;
        
        ptr.Revenue__c += revenue;
        parentYearRecord.Revenue__c += revenue;
    }

    public static void handleMissingProductTargetRevenue(Set<Pair> productYear) {
        if (productYear == null || productYear.isEmpty()) {
            System.debug('>>> No product-year pairs to process in handleMissingProductTargetRevenue');
            return;
        }
        
        Set<Id> productIds = new Set<Id>();
        Set<Decimal> yearIds = new Set<Decimal>();
        for (Pair pair : productYear) {
            if (pair != null) {
                if (pair.productId != null) productIds.add(pair.productId);
                if (pair.year != null) yearIds.add(pair.year);
            }
        }

        List<Product_Target_Revenue__c> productTargetRevenue = [
            SELECT Id, Product__c, Year__c, Revenue__c, Walkin_Revenue__c, Corporate_Revenue__c, 
                   AlBorg_Revenue__c, AlMokhtabar_Revenue__c, AlBorgscan_Revenue__c
            FROM Product_Target_Revenue__c
            WHERE Type__c = 'Year'
            AND Product__c IN :productIds
            AND Year__c IN :yearIds
        ];

        Map<Pair, Boolean> ptrExist = new Map<Pair, Boolean>();
        for (Product_Target_Revenue__c ptr : productTargetRevenue) {
            ptrExist.put(new Pair(ptr.Product__c, ptr.Year__c), true);
        }

        List<Pair> missingPtr = new List<Pair>();
        for (Pair pair : productYear) {
            if (!ptrExist.containsKey(pair)) {
                missingPtr.add(pair);
            }
        }

        List<String> monthNames = new List<String>{
            'January', 'February', 'March', 'April',
            'May', 'June', 'July', 'August', 'September',
            'October', 'November', 'December'
        };
        System.debug('>>> Creating missing Product Target Revenue records for ' + missingPtr.size() + ' product-year pairs');
        
        List<Product_Target_Revenue__c> newPtr = new List<Product_Target_Revenue__c>();
        for (Pair pair : missingPtr) {
            Product_Target_Revenue__c parentYearRecord = new Product_Target_Revenue__c(
                Name = String.valueOf(pair.year),
                Current_Year_Revenue__c = null,
                Product__c = pair.productId,
                Year__c = pair.year,
                Revenue__c = 0,
                Type__c = 'Year',
                Walkin_Revenue__c = 0,
                Corporate_Revenue__c = 0,
                AlBorg_Revenue__c = 0,
                AlMokhtabar_Revenue__c = 0,
                AlBorgscan_Revenue__c = 0
            );
            newPtr.add(parentYearRecord);

            for (Integer i = 1; i <= 12; i++) {
                newPtr.add(new Product_Target_Revenue__c(
                    Name = String.valueOf(pair.year) + ' ' + monthNames[i - 1],
                    Year__c = pair.year,
                    Type__c = 'Month',
                    Product__c = pair.productId,
                    Month__c = i,
                    Revenue__c = 0,
                    Current_Year_Revenue__c = parentYearRecord.Id, // This might be null before insertion so we need to insert parent (year) first
                    Walkin_Revenue__c = 0,
                    Corporate_Revenue__c = 0,
                    AlBorg_Revenue__c = 0,
                    AlMokhtabar_Revenue__c = 0,
                    AlBorgscan_Revenue__c = 0
                ));
            }
        }

        System.debug('>>> Attempting to insert ' + newPtr.size() + ' Product_Target_Revenue__c records');
        try {
            
            // Insert the parent year records first
            List<Product_Target_Revenue__c> yearRecords = new List<Product_Target_Revenue__c>();
            for(Product_Target_Revenue__c ptr : newPtr) {
                if(ptr.Type__c == 'Year') {
                    yearRecords.add(ptr);
                }
            }
            
            if(!yearRecords.isEmpty()) {
                System.debug('>>> Inserting ' + yearRecords.size() + ' year records first');
                insert yearRecords;
                
                // Update the Current_Year_Revenue__c field on month records
                Map<Id, Id> productToYearRecordMap = new Map<Id, Id>();
                for(Product_Target_Revenue__c yearRecord : yearRecords) {
                    productToYearRecordMap.put(yearRecord.Product__c, yearRecord.Id);
                }
                
                List<Product_Target_Revenue__c> monthRecords = new List<Product_Target_Revenue__c>();
                for(Product_Target_Revenue__c ptr : newPtr) {
                    if(ptr.Type__c == 'Month') {
                        ptr.Current_Year_Revenue__c = productToYearRecordMap.get(ptr.Product__c);
                        monthRecords.add(ptr);
                    }
                }
                
                if(!monthRecords.isEmpty()) {
                    System.debug('>>> Inserting ' + monthRecords.size() + ' month records');
                    insert monthRecords;
                }
            } else {
                System.debug('>>> No year records to insert');
                insert newPtr;
            }
        } catch (Exception e) {
            System.debug('>>> Exception: ' + e.getMessage());
            System.debug('>>> Exception line: ' + e.getLineNumber());
            System.debug('>>> Exception stack trace: ' + e.getStackTraceString());
        }
    }

    public void finish(Database.BatchableContext BC) {
        System.debug('>>> FINISH method: Batch job completed — Product target revenues updated.');
        if (targetYear != null && targetMonth != null) {
            Database.executeBatch(new AllocateAccountRevenueBatch(targetYear, targetMonth), 50);
        } else {
            Database.executeBatch(new AllocateAccountRevenueBatch(), 50);
        }
    }


     /**
         * Overriding equals() and hashCode() ensures that instances of this class
         * can be used correctly as keys in a Map. 
         * - equals() defines how two instances are considered 'equal' (same logical key).
         * - hashCode() ensures that logically equal instances produce the same hash,
         *   allowing the Map to quickly locate, insert, and retrieve entries.
         * Without these overrides, Map operations like get(), put(), and containsKey() 
         * would not work correctly when using custom objects as keys.
     */

    class Pair {
        Id productId;
        Decimal year;

        public Pair(Id productId, Decimal year) {
            this.productId = productId;
            this.year = year;
        }

        public Boolean equals(Object o) {
            if (o == null || !(o instanceof Pair)) return false;
            Pair p = (Pair)o;
            return this.productId == p.productId && this.year == p.year;
        }
        public Integer hashCode() {
            return (productId.hashCode() * 31) + year.hashCode();
        }
    }

    class Trible {
        Id productId;
        Decimal year;
        Decimal month;

        public Trible(Id productId, Decimal year, Decimal month) {
            this.productId = productId;
            this.year = year;
            this.month = month;
        }

 
        public Boolean equals(Object o) {
            if (o == null || !(o instanceof Trible)) return false;
            Trible p = (Trible)o;
            return this.productId == p.productId && this.year == p.year && this.month == p.month;
        }

        public Integer hashCode() {
            return (productId.hashCode() * 31) + year.hashCode() + month.hashCode();
        }
    }
}