public class ProductTargetRevenueBatch
    implements Database.Batchable<SObject>, Database.Stateful {

    private String businessUnit;
    private String subCompany;
    private String revenueField;
    private String targetField;

    // 12 percentages (for months 1..12), must sum to 100
    private List<Decimal> distribution;

    // Map of last-year record Id -> yearly target value provided by user
    private Map<Id, Decimal> targetsByLastYearRecord;

    public ProductTargetRevenueBatch(String businessUnit,
                                     String subCompany,
                                     Map<Id, Decimal> targetsByLastYearRecord,
                                     List<Decimal> distribution) {

        this.businessUnit   = businessUnit;
        this.subCompany     = subCompany;
        this.distribution   = distribution;
        this.targetsByLastYearRecord = targetsByLastYearRecord;

        if (subCompany == 'AlBorg') {
            revenueField = 'AlBorg_Revenue__c';
            targetField  = 'AlBorgTarget__c';
        } else if (subCompany == 'AlBorgscan') {
            revenueField = 'AlBorgscan_Revenue__c';
            targetField  = 'AlBorgscanTarget__c';
        } else if (subCompany == 'AlMokhtabar') {
            revenueField = 'AlMokhtabar_Revenue__c';
            targetField  = 'AlMokhtabarTarget__c';
        }
        else if( subCompany == 'Walkin') {
            revenueField = 'Walkin_Revenue__c';
            targetField  = 'WalkinTarget__c';
        }
        else if( subCompany == 'Corporate') {
            revenueField = 'Corporate_Revenue__c';
            targetField  = 'CorporateTarget__c';
        }
        else {
            throw new AuraHandledException('Invalid sub-company: ' + subCompany);
        }
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Integer lastYear = Date.today().year() - 1;

        return Database.getQueryLocator([
            SELECT Id, Name, Product__c, Product__r.Family, Year__c,
                   Revenue__c,Type__c,
                   AlBorg_Revenue__c, AlBorgTarget__c,
                   AlBorgscan_Revenue__c, AlBorgscanTarget__c,
                   AlMokhtabar_Revenue__c, AlMokhtabarTarget__c,Walkin_Revenue__c, Corporate_Revenue__c, WalkinTarget__c, CorporateTarget__c
            FROM Product_Target_Revenue__c
            WHERE Year__c = :lastYear
              AND Product__r.Family = :businessUnit
              AND Current_Year_Revenue__c = null
              AND Type__c = 'Year'
        ]);
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        List<Product_Target_Revenue__c> lastYearRows = (List<Product_Target_Revenue__c>) scope;
        if (lastYearRows.isEmpty()) return;

        Integer currentYear = Date.today().year();

        // 1) collect product ids
        Set<Id> productIds = new Set<Id>();
        for (Product_Target_Revenue__c ly : lastYearRows) {
            if (ly.Product__c != null) {
                productIds.add(ly.Product__c);
            }
        }
        if (productIds.isEmpty()) return;

        // 2) query current-year headers (Month__c = null or just header flag; using Current_Year_Revenue__c = null as your pattern)
        Map<Id, Product_Target_Revenue__c> headerByProduct = new Map<Id, Product_Target_Revenue__c>();
        for (Product_Target_Revenue__c h : [
            SELECT Id, Product__c, Year__c, Month__c,Type__c,
                   AlBorgTarget__c, AlBorgscanTarget__c, AlMokhtabarTarget__c,Walkin_Revenue__c, Corporate_Revenue__c, WalkinTarget__c, CorporateTarget__c
            FROM Product_Target_Revenue__c
            WHERE Product__c IN :productIds
              AND Year__c = :currentYear
              AND Current_Year_Revenue__c = null
               AND Type__c = 'Year'
        ]) {
            headerByProduct.put(h.Product__c, h);
        }

        if (headerByProduct.isEmpty()) return;

        // 3) query current-year months for all headers
        Set<Id> headerIds = new Set<Id>();
        for (Product_Target_Revenue__c h : headerByProduct.values()) {
            headerIds.add(h.Id);
        }

        Map<Id, List<Product_Target_Revenue__c>> monthsByHeader = new Map<Id, List<Product_Target_Revenue__c>>();
        if (!headerIds.isEmpty()) {
            for (Product_Target_Revenue__c m : [
                SELECT Id, Month__c, Year__c,Type__c,
                       AlBorgTarget__c, AlBorgscanTarget__c, AlMokhtabarTarget__c,Walkin_Revenue__c, Corporate_Revenue__c, WalkinTarget__c, CorporateTarget__c,
                       Current_Year_Revenue__c
                FROM Product_Target_Revenue__c
                WHERE Current_Year_Revenue__c IN :headerIds
                  AND Year__c = :currentYear
                  AND Type__c = 'Month'
                ORDER BY Month__c
            ]) {
                List<Product_Target_Revenue__c> lst = monthsByHeader.get(m.Current_Year_Revenue__c);
                if (lst == null) {
                    lst = new List<Product_Target_Revenue__c>();
                    monthsByHeader.put(m.Current_Year_Revenue__c, lst);
                }
                lst.add(m);
            }
        }

        List<Product_Target_Revenue__c> updates = new List<Product_Target_Revenue__c>();

        for (Product_Target_Revenue__c ly : lastYearRows) {
            if (ly.Product__c == null) continue;

            // get yearly target from input map
            Decimal yearlyTarget = targetsByLastYearRecord != null ? targetsByLastYearRecord.get(ly.Id) : null;
            if (yearlyTarget == null || yearlyTarget <= 0) {
                continue;
            }

            // get revenue for chosen sub-company
            Decimal revenue;
            if (revenueField == 'AlBorg_Revenue__c') {
                revenue = ly.AlBorg_Revenue__c;
            } else if (revenueField == 'AlBorgscan_Revenue__c') {
                revenue = ly.AlBorgscan_Revenue__c;
            } else if (revenueField == 'AlMokhtabar_Revenue__c') {
                revenue = ly.AlMokhtabar_Revenue__c;
             } else if( revenueField == 'Walkin_Revenue__c') {
                revenue = ly.Walkin_Revenue__c;
                }
                else if( revenueField == 'Corporate_Revenue__c') {
                revenue = ly.Corporate_Revenue__c;
            } else {
                revenue = ly.Revenue__c;
            }
            if (revenue == null) {
                revenue = 0;
            }

            Product_Target_Revenue__c header = headerByProduct.get(ly.Product__c);
            if (header == null) continue;

            // update header target
            Product_Target_Revenue__c headerUpd = new Product_Target_Revenue__c(Id = header.Id);
            headerUpd.put(targetField, yearlyTarget);
            
            updates.add(headerUpd);

            // distribute to months
            List<Product_Target_Revenue__c> months = monthsByHeader.get(header.Id);
            if (months != null && !months.isEmpty() && distribution != null && !distribution.isEmpty()) {
                Integer idx = 0;
                for (Product_Target_Revenue__c m : months) {
                    if (idx >= distribution.size()) break;

                    Decimal pct = distribution[idx] != null ? distribution[idx] : 0;
                    Decimal monthlyTarget = yearlyTarget * (pct / 100);

                    Product_Target_Revenue__c mUpd = new Product_Target_Revenue__c(Id = m.Id);
                    mUpd.put(targetField, monthlyTarget);
                    updates.add(mUpd);

                    idx++;
                }
            }

            // optionally store factor on last-year record too (FactorIncrease__c)
            // if you have that field and want to save it:
            // updates.add(new Product_Target_Revenue__c(Id = ly.Id, FactorIncrease__c = factorIncrease));
        }

        if (!updates.isEmpty()) {
            system.debug('==========='+updates);
            update updates;
        }
    }

 public void finish(Database.BatchableContext BC) {
        // // Define the specific recipient
        // String recipientEmail = 'ayasser@cloudzlab.com';
        
        // System.debug('Batch job finished. Sending email to: ' + recipientEmail);

        // // Prepare the email
        // Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        
        // // Set the recipient (must be a list of strings)
        // mail.setToAddresses(new String[]{recipientEmail});
        
        // // Set email details
        // mail.setSubject('Product Target Planning Batch Job Completed');
        // mail.setPlainTextBody('The Product Target planning batch job has been completed successfully. All records have been processed.');
        
        // // Send the email
        // try {
        //     Messaging.sendEmail(new Messaging.SingleEmailMessage[]{mail});
        //     System.debug('Email sent successfully.');
        // } catch (Exception e) {
        //     System.debug('Failed to send email: ' + e.getMessage());
        // }
    }
}