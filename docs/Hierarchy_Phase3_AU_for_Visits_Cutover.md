# Phase 3 — AU-for Visits permission model (UAT cutover)

## Architecture

| Object | Salesforce API | Permission role |
|--------|----------------|-----------------|
| **AU-for Commission** | `Assigned_User__c` | **Accounts** + commission + manual shares on commission AU records |
| **AU-for Visits** | `Assigned_User_Visits__c` | **Visits** (manager assignment path) + manual shares on visit-roster AU records |
| **Visits** | `Visit__c` | Owner path (rep + managers) **plus** manager path from **AU-for Visits** |

Commission AU triggers **do not** recalculate visit assignment shares. Visit roster changes drive visit permissions.

## What was not changed (avoid breakage)

- Commission batches, revenue, target allocation, CSV upload, **Copy AU Visits → Commission** LWC
- Optional `Sync_Commission_AU_To_Visits_AU__c` on commission AU trigger (unchanged)
- Geofence bypass still reads commission AU `Type__c`

## UAT cutover steps

1. **Deploy** `manifest/uatHierarchyPhase3AuForVisits.xml` (NoTestRun if agreed).
2. **Trigger enabler** — create `Trigger_Enabler__c` named `Assigned_User_Visits__c` with After Insert/Update enabled (or rely on trigger defaults).
3. **Run** `scripts/apex/uatCutoverAuForVisits.apex` (sync links + AUV sharing batch).
4. When jobs finish, **run** `scripts/apex/runSharingRecalculationUat.apex` (full five sharing batches).
5. **Schedule** `scripts/apex/scheduleAuRelationshipRefreshUat.apex` (02:30) in addition to existing sharing nightly job.

## Smoke tests

| # | Test | Expected |
|---|------|----------|
| 1 | Rep opens **own** visit on assigned account | Yes (owner) |
| 2 | Rep opens **colleague’s** visit on same account | No |
| 3 | Manager opens team visit on account where rep is on **AU-for Visits** | Yes |
| 4 | Manager opens visit on account with **no** active AU-for Visits for their team | Only if visit-owner hierarchy applies |
| 5 | Account access for manager | Unchanged (commission AU) |
| 6 | Commission AU insert/update | Account + AU share only; visit roster updates if sync setting on |
| 7 | AU-for Visits insert/update | AUV record share + visit manager shares for that account |
| 8 | Visit monthly planning | Still uses `Assigned_User_Visits__c` (unchanged) |

## Deploy checklist

- [ ] Apex + trigger deployed to UAT
- [ ] Cutover apex executed
- [ ] Full sharing recalculation completed
- [ ] Relationship refresh schedule active
- [ ] Smoke tests 1–8 passed with field users (not admin)
- [ ] Commission / planning regression spot-check