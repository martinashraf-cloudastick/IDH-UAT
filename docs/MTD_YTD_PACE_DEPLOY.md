# MTD / YTD Pace — Deploy Notes

## What shipped

Narrow deploy of the Employee Time Card MTD/YTD Pace feature only (Phase 7).

### Apex classes
| Member | Role |
|--------|------|
| `EmployeeTimeCardMtdYtdService` | MTD/YTD pace calculation service |
| `EmployeeTimeCardMtdYtdController` | Aura-enabled controller for the LWC |
| `EmployeeTimeCardMtdYtdControllerTest` | Unit tests (RunSpecifiedTests) |

### Lightning Web Components
| Bundle | Role |
|--------|------|
| `employeePaceMtdYtd` | Child LWC for MTD/YTD pace display |
| `employeePaceDashboard` | Parent dashboard LWC (edited to compose the child) |

## Manifest

Use only:

```
manifest/mtdYtdPace.xml
```

Do **not** deploy `force-app` wholesale or a broad `package.xml`.

## Deploy command

```bash
sf project deploy start --manifest manifest/mtdYtdPace.xml --test-level RunSpecifiedTests --tests EmployeeTimeCardMtdYtdControllerTest --wait 15 --result human-format
```

## Scope guardrails

Included: the three Apex classes and two LWC bundles listed above.  
Excluded: other classes, objects, permission sets, apps, and unrelated metadata.
