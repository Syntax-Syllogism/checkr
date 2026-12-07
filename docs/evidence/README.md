---
title: "Org evidence"
description: "The manual real-org evidence harness and the latest run of each scenario."
---

Real-org evidence is collected by maintainer tooling against a dedicated
development org. This repository does not depend on that tooling. The commands
below run its scenarios. CI runs only the scenario unit tests, without the
tooling or Salesforce access.

```sh
npm run org:evidence -- --scenario apex-local-tests --org <alias>
npm run org:evidence -- --scenario gate-block-pass,insert-gating,bulk-200 --org <alias>
npm run test:org-harness
```

Every source run deploys `sfdx-source/checkr` and `sfdx-source/reference`, including
the Account trigger shim. It assigns `CKR_Admin` to the caller if missing. Use a
dedicated development org with no conflicting Account rules or automation.

Run one evidence harness per org at a time. Published gate rules apply org-wide
and Salesforce Platform licenses are limited. The harness locks the Salesforce
org ID across aliases on the same machine using
`<os.tmpdir()>/checkr-evidence/<15-character-org-id>.lock`. It reclaims locks
whose process has exited. For a stale lock it cannot reclaim, confirm the prior
run has stopped, then remove the lock or recovery file named in the error.

## Latest by scenario

The catalog labels receipts from the previous harness as legacy. The legacy
entries under Other evidence include manually recorded checks and runs with
older summary formats.

<!-- sf-evidence:latest:start -->

| Scenario | Coverage | Latest run | Outcome | Commit | Clean or dirty | Target |
| --- | --- | --- | --- | --- | --- | --- |
| apex-local-tests | Real-org local tests, coverage, and same-source AER comparison. | [Run](2026-12-02-apex-local-tests-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| audit-integrity | Routine admins cannot rewrite history or cascade-delete it; temporary maintenance permits deliberate changes. | [Run](2026-12-02-audit-integrity-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| bulk-200 | Partial save of 200 Accounts against three active rules; 100 complete snapshots. | [Run](2026-12-02-bulk-200-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| bypass | Real API saves through each bypass switch, with complete audit rows and an unprivileged blocked baseline. | [Run](2026-12-02-bypass-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| gate-block-pass | A CKR_User is blocked until a required checklist item is completed. | [Run](2026-12-02-gate-block-pass-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| insert-gating | Observe before-insert gate behavior without changing enforcement. | [Run](2026-12-02-insert-gating-609179f/README.md) (legacy) | passed | 609179f | clean | source |
| install-smoke | Resets any installed checkr in a scratch org, installs --package, checks packaged metadata, deploys the reference shim, and proves a gate block and pass. | [Run](2026-12-02-install-smoke-66aca79/README.md) (legacy) | passed | 66aca79 | clean | 0.2.0.1 |
| install-upgrade | Resets any installed checkr in a scratch org, installs --upgrade-from, completes a gated checklist, upgrades to --package, and checks data and gate behavior survive. | [Run](2026-12-02-install-upgrade-66aca79/README.md) (legacy) · [Passing clean run](2026-11-26-install-upgrade-3ca4df6/README.md) (legacy) | passed | 66aca79 | dirty | 0.2.0.1 |
| version-cutover | Publish v2 while retaining v1 instance rules and enforcing v2 for new records. | [Run](2026-12-02-version-cutover-609179f/README.md) (legacy) | passed | 609179f | clean | source |

### Other evidence

- [2026-10-20-admin-guide-walkthrough-0bf4aa2](2026-10-20-admin-guide-walkthrough-0bf4aa2/README.md)
- [2026-10-20-audit-template-retention-d557d7c](2026-10-20-audit-template-retention-d557d7c/README.md)
- [2026-10-20-gate-bypass-it-639d604](2026-10-20-gate-bypass-it-639d604/README.md)
- [2026-10-20-operational-reporting-7ce1408](2026-10-20-operational-reporting-7ce1408/README.md)

<!-- sf-evidence:latest:end -->

## Releases

<!-- sf-evidence:releases:start -->

### 0.2.0.1

Package: `04tfj000000p8pxAAA` · Commit: ba6d1803c0f4d065111e4f204e311355ef919928 · Status: released

| Scenario | Evidence |
| --- | --- |
| install-smoke | [Run](2026-12-02-install-smoke-66aca79/README.md) (legacy) |
| install-upgrade | [dirty only](2026-12-02-install-upgrade-66aca79/README.md) (legacy) |

### 0.1.5.1

Package: `04tfj000000p2KjAAI` · Commit: ab3a295b1b9e38fe572b4c32c82b4e08e226afc7 · Status: unreleased

| Scenario | Evidence |
| --- | --- |
| install-smoke | missing |
| install-upgrade | missing |

### 0.1.3.1

Package: `04tfj000000nuPFAAY` · Commit: b68cbc8f71be62af201acd8724b5abdc2eeeb5d0 · Status: released

| Scenario | Evidence |
| --- | --- |
| install-smoke | missing |
| install-upgrade | [Run](2026-11-26-install-upgrade-3ca4df6/README.md) (legacy) |

### 0.1.2.1

Package: `04tfj000000ntszAAA` · Commit: 4b303f0375f23d9d38dad87b1240dc792620a16e · Status: released

| Scenario | Evidence |
| --- | --- |
| install-smoke | [dirty only](2026-11-26-install-smoke-ff31b1b/README.md) (legacy) |
| install-upgrade | missing |

### 0.1.0.2

Package: `04tfj000000duX0AAI` · Commit: a2b9252494a4683313c365284049e36e090466e7 · Status: unreleased

| Scenario | Evidence |
| --- | --- |
| install-smoke | missing |
| install-upgrade | [Run](2026-10-20-install-upgrade-93563c6/README.md) (legacy) |

### 0.1.0.1

Package: `04tfj000000duWzAAI` · Commit: 182f4131f63a1ae76e884c03f6d764d32296021f · Status: unreleased

| Scenario | Evidence |
| --- | --- |
| install-smoke | [Run](2026-10-20-install-smoke-0bf4aa2/README.md) (legacy) |
| install-upgrade | missing |

<!-- sf-evidence:releases:end -->

## Findings

- **`apex-local-tests`:** the latest run passes all 113 org Apex tests with
  95% org-wide and 95.4% packaged Apex coverage. The AER comparison in the
  scenario runs 107 tests; the local gate runs every test in `checkr` and
  `reference`. AER does not enforce record sharing, so sharing-dependent
  `*IT` tests must pass in a Private-OWD org through this harness.
- **`bulk-200`:** 100 allowed and 100 blocked as expected, with 2 SOQL queries
  and 78 ms CPU for the gate across 200 records and 3 rules.
- **`insert-gating`:** an Account insert whose values match an active rule is
  **not blocked** in a real org. Inserts are not gated by design.
- **`bypass`:** permission and setting saves, source precedence, and audit
  integrity all pass; the
  [reference integration test](2026-10-20-gate-bypass-it-639d604/README.md)
  passes too. Earlier failed attempts remain as history.
- **Beta 0.1.0-1:** [install-smoke](2026-10-20-install-smoke-0bf4aa2/README.md)
  passes in a fresh scratch org, and an
  [admin guide walkthrough](2026-10-20-admin-guide-walkthrough-0bf4aa2/README.md)
  passes 49 of 49 steps against the installed beta. The walkthrough found that
  installing for Admins Only grants the System Administrator profile gate
  bypass and audit maintenance, and that an inactive template still gates.
  Both are documented in the [installation guide](../installation.md).
- **Beta 0.1.0-2:** [install-upgrade](2026-10-20-install-upgrade-93563c6/README.md)
  upgrades 0.1.0-1 in place in the same org. Checklist data survives, and the
  gate still blocks and passes. The upgrade did not re-grant the System
  Administrator profile the bypass and audit maintenance permissions removed
  after the first install. That is one observation, so the upgrade steps still
  say to re-run the check.

See [scenario details](scenarios.md) for prerequisites, assertions, and limits.

Without an org choice the harness fails with `pass --org <alias> or
--create-scratch`. Only pass `--create-scratch` when you intend to create a scratch org;
it creates from `config/project-scratch-def.json` using the authenticated Dev
Hub (`DEVHUB_ALIAS`, default `devHub`). It deletes only the org it created.
`--org` and `--create-scratch` cannot be combined. The harness retains any org
passed with `--org`.

`--keep` retains scenario fixtures, users and any created scratch org. Otherwise,
fixtures are deleted, newly assigned worker permission sets removed, and newly
created users deactivated (Salesforce cannot delete users). Source deployments
and the caller's admin permission set remain. Failure still triggers cleanup.


Runs write `docs/evidence/<date>-<scenario>-<short-commit>/summary.json` and
`README.md`, plus redacted artifacts. Repeated runs get numeric suffixes.
The summary uses `schemaVersion: 1` and records the commit, package ID and
version for package runs, org type, identity profiles, checks, and metrics.
The harness refuses a dirty tree unless you pass `--allow-dirty`. Such runs
record `dirty: true` and cannot serve as release evidence. Review the redacted
artifacts before committing. The catalog links the most recent attempt,
including failures, and the most recent clean pass when it differs.

`install-smoke` requires `--package <04t>`. `install-upgrade` also requires a
distinct `--upgrade-from <04t>`. Each runs alone in a disposable scratch org
and refuses `checkr-evidence` and the org in `CKR_EVIDENCE_ORG`. They can reuse
a scratch org because each resets the installed CheckR package before
installing. The reference Account trigger shim is the only source deployment
in these scenarios.

For a check performed outside the harness, use
`sf-evidence record --manual --scenario <name>` to create a receipt. Fill in
the timestamps, outcome, and checks, then run `sf-evidence validate <folder>`
and `sf-evidence catalog` before committing the receipt. Run
`sf-evidence catalog` after adding package version records as well.

## Operational reporting

[Reporting metadata and execution validation](2026-10-20-operational-reporting-7ce1408/README.md): 12/12 components deployed and all three starter reports executed in `checkr-evidence`; no reporting fixtures or interactive dashboard inspection.
