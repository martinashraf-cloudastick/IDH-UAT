# Customer Performance Report — Production Deploy

Narrow deploy per technical doc (Nov 23, 2026). UAT source: org alias `uat` (`dev@cld.com`). Production: `IDHProd`.

## Package

```
manifest/customerPerformanceProd.xml
```

**12 components:** five Apex classes (including `CustomerPerformanceServiceTest`), `customerPerformanceReport` LWC, `Customer_Performance` tab, custom permission, permission set, custom label, `Director_Category_Mapping__c` (if missing), `Account.BorgScan_Listed__c`.

## Deploy command

```bash
sf project deploy start -o IDHProd \
  --manifest manifest/customerPerformanceProd.xml \
  --test-level RunSpecifiedTests \
  --tests CustomerPerformanceServiceTest \
  --wait 30 \
  --concise
```

## Pre-deploy (verified)

| Check | Production |
|-------|------------|
| Full-access profile names in label | Chief Operations & Sales Officer, Commercial Director, Commercial Planning, System Administrator |
| Director roles | Corporate_sales_Director, Partner_Corporate_Director, Insurance_Corporate_Director |
| `CustomerPerformance*` Apex | None (greenfield) |

## Production deploy (completed)

- **Org:** `IDHProd` (`johnnaguib8@gmail.com`)
- **Deploy ID:** `0AfNM003PIr92s40YA`
- **Tests:** `CustomerPerformanceServiceTest` — 14/14 passed (`RunSpecifiedTests`)

## Test class notes (UAT → Prod)

`CustomerPerformanceServiceTest` was adjusted for Production org rules:

- Mixed DML: setup users/roles in `System.runAs` after `Trigger_Enabler__c` updates.
- No manual `AccountShare` (prod minimum access levels are stricter than UAT).
- Restricted-user scenario uses picklist values `Private Insurance` and `B2B`.
- `CustomerPerformanceVisibility.scopeOverride` isolates the restricted-user test from wider Account OWD in Production.

## Post-deploy (manual)

1. Confirm ATR company fields (Al Mokhtabar, Al Borg, Al Borg Scan walk-in/corporate actual and target) exist in Production.
2. Assign **Customer_Performance_Report** permission set to: full-access profiles, Territory Managers, Account Managers, Head Client Relationship, Sales Managers, Sales Directors, Chief Corporate Sales Officer.
3. Ensure each Sales Director user has the correct director **role** (in UAT only 2/7 had one).
4. Import **66 rows** into `Director_Category_Mapping__c` from `DirectorsRolesMappingCategory_v3.xlsx` (leave Normal Patient unmapped).
5. Add **Customer Performance** tab to the Sales app navigation if needed.
6. Smoke test: full-access user (all accounts), Sales Director (categories + “Your accounts only”), Company filter (visits/reps include IDH).