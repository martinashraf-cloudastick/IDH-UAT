# UAT Phase 2 — Visit sharing via Assigned User (account assignment)

## What changed

**Combined visit access (owner + assignment):**

| Persona | How they get visit access |
|---------|---------------------------|
| **Rep** | **Visit owner** only (`giveVisitAccess` on insert/owner change + batch) |
| **Manager** | **Visit owner’s** manager chain **and** **Assigned User** manager chain for all visits on assigned accounts |

Assignment path does **not** grant the assigned rep manual shares on colleagues’ visits on the same account (UAT feedback fix).

Entry points:

- `AssignedUsersTriggerHandler` — after insert/update on Assigned User
- `VisitTriggerHandler` — after insert; after update when Account changes
- `VisitSharingRecalculationbatch` — after owner-based rebuild
- `AccountSharingRecalculationBatch` — after account shares from AU batch
- `AssignedUserRecordSharingBatch` — AU-only batch chunk

## Deploy

**Manifest:** `manifest/uatHierarchyPhase2VisitAssignment.xml`

```bash
sf project deploy start -o uat -x manifest/uatHierarchyPhase2VisitAssignment.xml --test-level NoTestRun
```

## Post-deploy

1. Execute `scripts/apex/scheduleSharingRecalculationUat.apex` once (admin) for nightly recalc.
2. Run full sharing recalculation once (Apex Jobs or `SharingRecalculationScheduler` test in sandbox).

## Smoke test

As a manager who has account/AU access but is **not** the visit owner, open a visit on an account where their rep is actively assigned — record should be readable with manual share reason via hierarchy.