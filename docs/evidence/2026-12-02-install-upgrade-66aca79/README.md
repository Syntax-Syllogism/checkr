---
title: "Org evidence: install-upgrade"
---

Outcome: **passed**

Started: 2026-12-02T09:31:51.236Z
Finished: 2026-12-02T09:39:41.624Z
Commit: 66aca7993b86086f5547e4d7221f3a127862c724 (dirty)
Package version: 0.2.0.1

## Checks

- passed: starting version installed — 0.1.3.1 04tfj000000nuPFAAY
- passed: CKR_User blocked with exact gate error — 
- passed: CKR_User save succeeds after completion — 
- passed: upgraded in place to the new version — 0.2.0.1 04tfj000000p8pxAAA
- passed: templates from the first install survive — 1 before, 1 after
- passed: versions from the first install survive — 1 before, 1 after
- passed: instances from the first install survive — 1 before, 1 after
- passed: items from the first install survive — 1 before, 1 after
- passed: auditEvents from the first install survive — 2 before, 2 after
- passed: completed checklist still passes the gate after upgrade — 
- passed: gate still blocks an incomplete record after upgrade — CKREvidence73f4bd3b38734c54b31248b4417ad550 requires completion
- passed: upgrade performed or skipped with a reason — 

## Metrics

```json
{
  "upgradeFrom": "04tfj000000nuPFAAY",
  "exactError": "CKREvidence73f4bd3b38734c54b31248b4417ad550 requires completion",
  "upgrade": "performed"
}
```
