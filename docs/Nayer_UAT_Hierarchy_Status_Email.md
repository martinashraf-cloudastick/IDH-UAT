# Email draft — reply to Nayer (morning note + UAT status)

**Subject:** Re: Production readiness — UAT profiles/Private confirmed, ready for sharing recalculation

---

Hi Nayer,

Thank you for checking UAT this morning. Your note that the **main objects are not marked View All Records** on the field profiles you listed, and that those objects are now **Private**, is exactly the right prerequisite before we rely on **hierarchy manual sharing** instead of org-wide access. Below is confirmation on **what to do before/at recalculation**, **what we have already deployed**, and the **remaining production items** from our earlier thread.

---

### Your morning check — we agree you can proceed

You reviewed:

Territory Manager, Account Manager, Head Client Relationship, Sales Director, Sales Manager, Chief Operations & Sales Officer, Chief Corporate Sales Officer, Masterdata, Pricing.

For the **six hierarchy objects** (Account, Account Activity, Visit, Assigned User, AUTR, ATR), if **View All** is off for those profiles (as you confirmed) and **Private** sharing is in place, **yes — you should run a full sharing recalculation** so existing records receive manual shares from our engine (not only new inserts/updates).

---

### Before you run sharing recalculation (short checklist)

**1. Confirm Apex is current in UAT (already deployed on our side)**

- User hierarchy / manual sharing logic (accounts, assigned users, visits, account activities).
- **Visit visibility via account assignment** — when an account has an active Assigned User, the assigned rep and their manager chain receive manual access to **all visits on that account**, in addition to visit-owner sharing.
- **Nightly job** `IDH Sharing Recalculation Nightly` is scheduled in UAT (01:00 org time) for ongoing drift.

**2. Do not run two full recalculations at the same time**

- Check **Setup → Apex Jobs** — if Visit / Account / Assigned User / Account Activity sharing batches are already **Queued** or **Processing**, wait until they finish.

**3. Run once as an administrator**

- An admin can execute the same four batches as the scheduler (we use this script in UAT): start **Visit**, **Account (via Assigned User)**, **Assigned User record**, and **Account Activity** sharing recalculation batches in one admin session, then monitor Apex Jobs until all complete (volume-dependent; may take some time).

**4. Optional but recommended: permission sets**

- Profile checks you did are the main test personas. **Permission sets** assigned to the same users (e.g. planning, target, legacy sets) can still grant View All even when the profile does not. If a user still sees “everything,” check **permission set assignments** on that user before assuming the engine failed.

**5. How to test after jobs complete**

- **Managers** (e.g. Marise): log in and **open** the account and visit they should see — they will **not** see Sharing / Sharing hierarchy (normal Salesforce; admin verifies manual shares).
- **Admins**: Sharing hierarchy → **View** next to a user to confirm **manual** sharing.

**6. Account Target Revenue**

- In our metadata, ATR OWD is still broader than Private in some environments; if UAT is already Private per your change, recalculation covers **account / visit / AU / activity** logic we built. **ATR-specific hierarchy sharing** is not in the current engine unless scoped with Carole — AUTR remains **controlled by parent (Assigned User)**.

---

### Already completed in UAT (from our deployment track)

| Topic | Status |
|-------|--------|
| Hierarchy sharing (Account, AU, Visit, Activity) | Live |
| **Visits via Assigned User / account assignment** | **Deployed** |
| View All off Visit (Account Manager / HCR) in source | Deployed earlier |
| Nightly **SharingRecalculationScheduler** | Scheduled |

Your morning profile audit suggests **View All / Private** for your field personas is in good shape for the recalculation test you planned.

---

### What remains before Production (unchanged)

1. **View All** on any **permission sets** or personas not in your list (Commercial Planning, integrations, MAGO/target review) — agree exclusions with business.
2. **Account / ATR Private** in Production — impact review with admin team and **Carole** (ATR).
3. **Production deploy** + schedule nightly recalculation + **one-time recalculation** after go-live.
4. Optional: **User** hierarchy-only bulk changes — rely on nightly/manual recalculation unless we add a User trigger.

---

### What we need from you after recalculation

- Confirmation that managers and assigned reps can open expected **accounts** and **related visits** without View All masking results.
- Any user who still sees unrelated records → send username; we check **permission sets** first.
- Go-ahead and timing for Production once UAT sign-off is satisfactory.

Happy to join a short call while the batches run or to review one account/visit example on Sharing hierarchy together.

Best regards,  
Maheen  
CLD / IDH team