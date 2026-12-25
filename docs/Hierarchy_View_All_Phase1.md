# View All removal — Phase 1 (field managers, hierarchy UAT)

## Deployed in this phase

| Profile | Object | Change |
|---------|--------|--------|
| **Account Manager** | `Visit__c` | `viewAllRecords` **true → false** |
| **Head Client Relationship** | `Visit__c` | `viewAllRecords` **true → false** |

Users on these profiles (e.g. AM managers in UAT) now rely on **manual hierarchy sharing** (and owned/assigned records), not org-wide visit visibility.

**Manifest:** `manifest/removeViewAllPhase1.xml`

After deploy, run **sharing recalculation** in UAT so existing visits have manual manager shares.

## Already false in repo (no change)

- **Territory_Account_Manager**, **Sales_Rep_IDH**, **Sales Manager**, **Masterdata** — `Visit__c` and commission objects already `viewAllRecords=false` where defined.
- **Account_Activity_User** — `viewAllRecords=false`.

## Intentionally unchanged (avoid breaking other functions)

| Persona / artifact | Reason |
|--------------------|--------|
| **Commercial Planning** profile | `modifyAllRecords` / `viewAllRecords` on visits, AU, targets — central planning operations |
| **Target_Permission_Set** | Org-wide account/target access for target-setting apps |
| **Visit_Plan_Manager_Review** | `AccountTargetRevenue__c` view all for MAGO / plan review |
| **LMS_Integration**, **SAP_Connection_Read_All** | Integrations |
| **Chief Operations & Sales Officer** | Executive cross-object visibility (not field AM test personas) |
| **System Administrator** | Admin by design |

Removing View All on **Account**, **AUTR**, **ATR** for these roles requires **business sign-off** (separate phase).

## Remaining for Nayer’s full six-object ask

1. **Account** — often org default + role hierarchy; tied to **Private** OWD (point 2).
2. **Commercial Planning / target roles** — workshop with business before changing.
3. Audit **UAT org** for perm sets not in git (e.g. legacy `X00…` sets).

## Smoke test after Phase 1

As **Account Manager** user (not admin):

- Open a visit shared via hierarchy → should work.
- Open a visit with **no** manual share and not owned → should **not** work (if OWD is Private).
- Create visit on assigned account → should work (create permission unchanged).