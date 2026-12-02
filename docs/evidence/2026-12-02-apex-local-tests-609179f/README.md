---
title: "Org evidence: apex-local-tests"
---

Outcome: **passed**

Started: 2026-12-02T06:09:38.153Z
Finished: 2026-12-02T06:12:25.334Z
Commit: 609179fea798664e29340d2ca6be3e8df02e5ccd
Package version: source deploy

## Checks

- passed: AER suite completed — 115 tests; exit 0
- passed: Local Apex tests — 121 tests; Passed
- passed: Overall Apex coverage >= 85% — 94%
- passed: CheckR package Apex coverage >= 75% — 95%

## Metrics

```json
{
  "aerTestsPassed": 115,
  "aerTestsFailed": 0,
  "aerTestsRan": 115,
  "testsPassed": 121,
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
  "testsRan": 121
}
```
