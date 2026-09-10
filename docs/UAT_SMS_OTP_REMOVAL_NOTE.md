# IDH UAT — SMS / OTP Check-In Removal (Temporary)

**Date:** 2026-09-09  
**Org:** IDH UAT (`uat` / `dev@cld.com`)  
**Reason:** Production deployment is in progress. SMS OTP check-in is **not production-ready** and must not be exposed to UAT users during this window.

**Important:** **Geofencing remains enabled.** Only the SMS/OTP phone verification screen was removed.

## What was changed in UAT

| Touchpoint | Action |
|------------|--------|
| `Visit_Screen_Flow_Check_In_Action` | Geofence gate **kept**; `visitOtpVerification` screen **removed**; after geofence passes → check-in task directly |
| `Visit_Verification_Settings__c` org default | `Otp_Enabled__c = false`, `Geofence_Enabled__c = **true**` |

## Current UAT check-in path

```
Check In
  → Geofence gate (silent location check)
       ├─ Blocked → Check-in blocked screen (Finish)
       └─ Allowed → Check-in task created → Success
```

No OTP / phone / SMS screen.

## What remains in the org (inactive until redeploy)

- LWC: `visitOtpVerification` (unwired from flow)
- Apex: `VisitOtpController`, `VisitOtpService`, `VisitSmsClient` (OTP/SMS only; geofence uses `VisitOtpService.evaluateGeofence`)

## Deploy command

```bash
sf project deploy start -o uat --manifest manifest/uatRemoveSmsOtp.xml --test-level NoTestRun --wait 15
```

Re-enable geofence, keep OTP off:

```bash
sf data update record -o uat -s Visit_Verification_Settings__c -i <ORG_DEFAULT_ID> -v "Otp_Enabled__c=false Geofence_Enabled__c=true"
```

## Redeploy SMS to UAT after production

Redeploy from **`feature/REQ-34891`** (or merge commit):

- Restore `ConfirmationScreen` with `c:visitOtpVerification` in `Visit_Screen_Flow_Check_In_Action`
- Restore `Get_Visit_For_Phone` / `Get_Account_For_Phone` lookups
- Set `Otp_Enabled__c = true` in UAT org settings

See full file list in git branch `feature/REQ-34891`.

## Production checklist (SMS)

- [ ] IDH SMS API auth / IP whitelist verified in prod
- [ ] OTP + geofence UAT sign-off complete
- [ ] `Test_Mode__c = false` in production org settings
