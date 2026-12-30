# Contributing to CheckR

Thanks for helping out. CheckR is an open-source checklist framework for
Salesforce, and we welcome bug reports and feature ideas as issues.

## Ways to contribute

1. **Report a bug.** Open an issue with a clear description, steps to
   reproduce it, and the CheckR version or commit.
2. **Suggest a feature.** Open an issue to discuss it before you start
   building.
3. **Open an issue, not a pull request.** This repository does not accept pull requests. Describe the problem or proposed change in an issue, and include a minimal example or the steps to reproduce it.

Everyone taking part is expected to follow the
[Code of Conduct](CODE_OF_CONDUCT.md). Security issues go through [SECURITY.md](SECURITY.md), not public issues.

## Development setup

Local development needs Node 22+, [afmt](https://github.com/xixiaofinland/afmt)
1.0.0, and the [AER](https://aertest.com) binary pinned in
`scripts/gate.mjs`. AER needs a license in `AER_LICENSE_KEY` to run
the full Apex suite; without one it stops at 100 test methods. Run `npm ci` once to install dependencies and the
commit hooks.

[Testing, gate, and CI](docs/testing.md) describes each command. CI runs
`npm test` and static analysis but no Apex compile or test check while
`CHECKR_ORG_VALIDATION` is unset; run `node scripts/gate.mjs` or
`npm run test:apex` locally before opening a pull request. The
[architecture guide](docs/architecture.md) covers the Apex layers, the
`CKR_AppFactory` seams, the system-mode rules, and the test pattern; read it
before a larger change.

Real-org evidence is produced by maintainer tooling. The
[org evidence guide](docs/evidence/README.md) lists the scenarios and the latest
runs.
