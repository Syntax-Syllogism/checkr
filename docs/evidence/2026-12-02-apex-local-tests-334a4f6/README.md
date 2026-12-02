---
title: "Org evidence: apex-local-tests"
---

Outcome: **passed**

Started: 2026-12-02T05:53:38.409Z
Finished: 2026-12-02T05:56:32.913Z
Commit: 334a4f6a3790b1b8b0f80f29fe3e0456beb93cca
Package version: source deploy

## Checks

- passed: AER suite completed — 113 tests; exit 0
- passed: Local Apex tests — 119 tests; Passed
- passed: Overall Apex coverage >= 85% — 94%
- passed: CheckR package Apex coverage >= 75% — 95%

## Metrics

```json
{
  "aerTestsPassed": 113,
  "aerTestsFailed": 0,
  "aerTestsRan": 113,
  "testsPassed": 119,
  "testsFailed": 0,
  "aerDifferences": [
    {
      "name": "CKR_AuditMaintenanceIT.assignedMaintenanceAllowsChanges_integrationHappyPath",
      "org": true,
      "aer": "missing"
    },
    {
      "name": "CKR_GateBypassIT.assignedPermissionUpdatesGatedAccount_integrationHappyPath",
      "org": true,
      "aer": "missing"
    },
    {
      "name": "CKR_InsertGatingIT.insertingMatchingRecordIsNotGatedByDesign",
      "org": true,
      "aer": "missing"
    },
    {
      "name": "CKR_SmokeSeedIT.dataSeedWithoutSmokeUsersFailsClearly",
      "org": true,
      "aer": "missing"
    },
    {
      "name": "CKR_SmokeSeedIT.userSeedCreatesMissingPersonasAndReassignsPermissions_integrationHappyPath",
      "org": true,
      "aer": "missing"
    },
    {
      "name": "CKR_SmokeSeedIT.userSeedThenDataSeed_integrationHappyPath",
      "org": true,
      "aer": "missing"
    }
  ],
  "coveragePercent": 94,
  "packageCoveragePercent": 95,
  "testsRan": 119
}
```
