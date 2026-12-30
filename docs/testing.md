---
title: "Testing, gate, and CI"
description: "How CheckR is tested without an org, how the gate and CI run the same checks, and the tool versions they need."
---

How CheckR is verified without an org, how the gate and CI run the same checks,
and which tool versions they depend on. The test tiers and what each covers are
in [architecture: test tiers](architecture.md#test-tiers). Real-org checks are
in org evidence.

## No-org suite: `npm test`

`npm test` runs these in order and stops at the first failure:

1. `npm run lint`: ESLint on Aura and LWC JavaScript, then `slds-linter` on LWC
   HTML and CSS.
2. `npm run prettier:verify`: Prettier on Markdown, JSON, YAML, XML, and the LWC
   and page formats. Apex is skipped.
3. `npm run format:apex:verify`: afmt check for Apex, configured by `.afmt.toml`.
4. `npm run test:unit` and `npm run test:unit:inband`: LWC Jest, in parallel and
   in band.
5. `npm run lint:md`: markdownlint-cli2 over all Markdown.
6. `npm run test:org-harness`, `test:reporting`, `test:object-model`,
   `test:docs-images`, `test:docs-links`, `test:docs-theme`,
   `test:dependencies`, `test:system-mode`, `test:permission-sets`,
   `test:aura-dtos`, and `test:release`: Node tests for the repo's evidence
   scenarios (run with a fake `ctx.lib`, no org or evidence CLI needed),
   reporting metadata, the object-model doc, the admin-guide images, the
   docs-site repository file links (evidence links point to GitHub), the
   docs-site theme dependency and docs workflow (see
   [Docs site](#docs-site)), dependency override matching (see
   [Dependency overrides](#dependency-overrides)), the system-mode sites table
   in `docs/architecture.md`, permission set class access, Aura request DTO
   properties, and the public-tree release check.
7. `npm run test:analyzer` checks analyzer command construction, optional
   plugin discovery, exit status, and engine errors using a stubbed `sf`.

`scripts/gate.mjs` also warns, without failing, when
`sfdx-source/checkr/main/default` exists. That folder is ignored retrieve
output; delete it so it is not deployed with the package.

Notes:

- afmt owns Apex (`*.cls`, `*.trigger`, `*.apex`, `*.apexc`). `.prettierignore`
  skips those files, and it also keeps `docs/evidence/**`
  verbatim.
- afmt 1.0.0 must be on `PATH`. CI installs it from the upstream release tarball
  and checks the tarball's SHA-256 before extracting it. The version and hash are
  `AFMT_VERSION` and `AFMT_SHA256` in `ci.yml`; change both together.
- `npm test` needs no org, no DevHub secrets, and no AER. Apex runs in a
  separate step.

## Static analysis with `npm run analyze`

Salesforce Code Analyzer v5 scans `sfdx-source/checkr` and `scripts`. Its
threshold includes every severity. The runner also checks the engine log and
writes `code-analyzer-results.json` for inspection. The reference package
contains separately maintained admin smoke seeds and integration tests, so it
stays outside the analyzer scope.

`code-analyzer.yml` and the files it references explain each override. The
ESLint config applies Node globals and runtime exceptions only to Node scripts.
CPD's JavaScript extensions omit `.mjs` because its lexer fails on script
shebangs. The custom PMD rule `CheckrMethodNamingConventions` permits
`subject_behaviour` test names and keeps camelCase for production methods.

Tests that assert CRUD, FLS, or sharing behavior use `System.runAs` with an
inserted test user. Database wiring tests that depend on the administrative
context may use the existing running user. Pure logic and stubbed unit-test
classes document their class-level exception to the PMD `runAs` rule.

## Gate: `scripts/gate.mjs`

`node scripts/gate.mjs` runs the local verification gate.

1. Runs `npm ci --no-audit --no-fund` only when `node_modules` is absent, as in
   a fresh worktree.
2. Runs `npm test`.
3. Runs `npm run analyze -- --if-installed`. This skips when the Salesforce
   CLI or an installed analyzer plugin is absent. A JIT-only listing means the
   plugin still needs installation.
4. Checks that `aer` is on `PATH`.
5. Warns if the local `aer` version differs from the version pinned in
   `scripts/gate.mjs`.
6. Runs `npm run test:apex` against both `sfdx-source/checkr` and
   `sfdx-source/reference` with `-p CKR_Admin`, with no skips.

The gate never calls an org. Using AER requires a license: without one it stops
at 100 test methods, and the suite has more. Set `AER_LICENSE_KEY` (never
commit it). While `CHECKR_ORG_VALIDATION` is unset, no Apex compile or test
check runs in CI: both jobs in `.github/workflows/apex-validation.yml` are
skipped, and GitHub treats a skipped check as passing. Run the local gate before
opening a pull request, or run `npm run test:apex` locally, and treat a green CI
run as evidence only for `npm test` and static analysis. Maintainers verify Apex
manually, either with the local gate or with the workflow after the setup in
[Apex validation](#apex-validation).

## CI: `.github/workflows/ci.yml`

CI runs on pull requests to `master` and `main`, and on manual dispatch. Its
`choose-runner` job calls the shared `Syntax-Syllogism/workflows`
`choose-runner.yml` (pinned to `workflows/v2`). It picks an online ephemeral
self-hosted runner only for private, same-repository, non-fork runs when the
`RUNNER_CHECK_TOKEN` secret can list one, otherwise `ubuntu-latest`.

The `lint-and-test` job uses Node 22 and the npm cache.

1. Check out the repository.
2. `npm ci`.
3. Download afmt 1.0.0, verify its SHA-256, and add it to `GITHUB_PATH`.
4. `npm test`.

The `code-analyzer` job uses Node 22, Temurin Java 17, Salesforce CLI
`2.158.7`, and Code Analyzer `5.13.0`. It runs `npm run analyze` after
installing dependencies. Each pull request must pass both checks.

The `docs-check` workflow, `.github/workflows/docs-check.yml`, runs on pull
requests to `master` that touch `docs/**`, `docs-site/**`, or the workflow
itself, and on manual dispatch. It installs the root and `docs-site`
dependencies, builds the docs site, and runs
`node --test test/sidebar.test.mjs` in `docs-site` to check that every docs page
appears in the sidebar. The sidebar test is not part of `npm test` or the local
gate.

The docs site publish workflow is `.github/workflows/docs.yml`; see
[Docs site](#docs-site).

### Apex validation

**While `CHECKR_ORG_VALIDATION` is unset, no Apex compile or test check runs
in CI.** `.github/workflows/apex-validation.yml` defines both jobs, but both
are skipped unless the repository variable `CHECKR_ORG_VALIDATION` is
`enabled`, and nothing in the repository sets it. GitHub treats a skipped
check as passing, so a green pull request is not evidence that Apex compiled or
that Apex tests passed. The `lint-and-test` job runs only `npm test`, which has
no Apex step, and `code-analyzer` is static analysis.

Contributors must run `node scripts/gate.mjs` or `npm run test:apex` locally
before opening a pull request (AER needs `AER_LICENSE_KEY`). Maintainers verify
Apex manually before release, using the local gate or a maintainer-run
workflow once the environment is set up.

The workflow is kept as future setup. Once enabled, the `apex-validation` job
validates both package directories using a check-only deployment with
`RunLocalTests` and reports the result on the pull request or branch commit; it
fails if the org run is skipped or unsuccessful. To enable this check, a
maintainer provisions a dedicated validation org, creates the protected GitHub
environment `checkr-apex-validation`, and stores an SFDX auth URL for that org
as the environment secret `CHECKR_VALIDATION_AUTH_URL`. Limit environment
access to reviewed runs and trusted repository branches. Set the repository
variable `CHECKR_ORG_VALIDATION` to `enabled`, run the workflow, and configure
branch protection to require the `apex-validation` check. GitHub treats a
skipped check as passing, so keep `CHECKR_ORG_VALIDATION` enabled while the
check is required. The workflow applies to every pull request so source changes
always receive the check. For a fork pull request, a maintainer reviews the
commit and opens a same-repository branch for validation. Confirm a green check
on the release commit before releasing. These enablement steps are not active
today.

## Docs site

The public documentation site is an Astro Starlight project in `docs-site/`.
Its pages are the Markdown files under `docs/`, except `docs/evidence/`. Site
chrome, search, the `llms.txt` index, and the Starlight preset come from
the public npm package `@syntax-syllogism/docs-theme`. The Mermaid renderer and
the repository file-link transform are local, in `docs-site/src/`.

- **Theme pin.** `docs-site/package.json` requires `@syntax-syllogism/docs-theme`
  `^0.9.1`. `docs-site/package-lock.json` must resolve every package from
  `https://registry.npmjs.org`; `npm run test:docs-theme` checks this and that
  the docs workflow passes only its site secret.
- **Build and preview.** From `docs-site/`, run `npm ci`, then `npm run build`
  to write `dist/`, or `npm run dev` to serve it. Use Node 22, as the root
  `engines` field requires. Both
  `dist/` and `.astro/` are git-ignored. `.github/workflows/docs-check.yml`
  builds the site and runs `docs-site/test/sidebar.test.mjs` on pull requests
  that touch `docs/**`, `docs-site/**`, or the workflow itself. The sidebar test
  is not part of `npm test` or the local gate, so build the site locally and
  run that test after you change `docs-site/` or a page's links.
- **Navigation.** `docs-site/astro.config.mjs` lists the sidebar explicitly, in
  the order of [docs/README.md](README.md). A new page under `docs/` does not
  appear in the navigation until it is added to that list.
- **Links.** `starlightLinksValidator` fails the build on broken links between
  site pages. Links from a page to a repository file outside `docs/`, or into
  `docs/evidence/`, point to GitHub on the `release` branch. The transform is
  covered by `npm run test:docs-links`.
- **Publishing.** `.github/workflows/docs.yml` runs on pushes to `master` and
  `release` that touch `docs/**` or `docs-site/**`. Its publish job runs only
  in `Syntax-Syllogism/checkr` on the `release` branch, and it calls the shared
  `docs-publish.yml` workflow pinned at `workflows/v3`. The job passes only
  `SITE_PAGES_TOKEN` to that workflow.
- **Dependencies.** `.github/dependabot.yml` checks `/docs-site` npm
  dependencies weekly, grouping minor and patch updates, as it does for the
  repository root.

## Dependency overrides

`package.json` and `docs-site/package.json` pin transitive dependencies through
npm `overrides`. Commit `5d47e8a` (#93) added them to address open Dependabot
alerts; the repository history does not record the individual GHSA IDs. Review
each override when its upstream dependency updates. `npm run test:dependencies`
fails when an override no longer matches an installed package, or when a
version-scoped override key no longer matches any installed dependency request;
remove stale entries instead of leaving them in place.

### Root overrides (`package.json`)

- `katex` `0.18.10` — Advisory: open Dependabot alert addressed by #93.
  Upstream `markdownlint-cli2` -> `markdownlint` ->
  `micromark-extension-math@3.1.0` requests `katex@^0.16.0`. Remove when that
  path accepts `katex` `0.18.10` or newer on its own.
- `domutils` `4.1.2` — Advisory: open Dependabot alert addressed by #93.
  Upstream `@salesforce-ux/slds-linter` -> `@salesforce-ux/context-extractor`
  -> `cheerio` -> `htmlparser2`/`cheerio-select`/`css-select` requests older
  `domutils` ranges (`^3.2.2`, `^3.0.1`, and `^3`), and
  `@salesforce/sfdx-lwc-jest` -> `@lwc/jest-preset` -> `jest-serializer-html`
  -> `diffable-html` -> `htmlparser2@3.10.1` requests `^1.5.1`. Remove when
  those paths resolve `domutils` `4.1.2` or newer without the override.
- `parse5` `8.1.1` — Advisory: open Dependabot alert addressed by #93. Upstream
  `jsdom`/`@types/jsdom` and the `cheerio` chain request `parse5@^7`. Remove
  when those paths accept `parse5` `8.1.1` or newer.
- `@babel/core` `7.29.13` — Advisory: open Dependabot alert addressed by #93.
  Upstream `@salesforce/eslint-config-lwc` and `@lwc/compiler` request older
  `@babel/core` versions (`~7.26.0`, exact `7.28.6` and `7.29.7` in parts of
  the LWC/Jest tree). Remove when the tooling resolves `@babel/core` `7.29.13`
  or newer on its own.
- `minimatch@^9` -> `11.0.22` — Advisory: open Dependabot alert for the
  `minimatch` 9.x line addressed by #93. Upstream
  `@lwc/eslint-plugin-lwc@3.5.0` requests `minimatch@~9.0.4` (dev lint
  tooling); this cross-major override forces the patched 11.0.22 release.
  Remove when `@lwc/eslint-plugin-lwc` (or any other `^9` requester) upgrades
  to `minimatch` `11.0.22` or newer, or stops depending on `minimatch`.
- `minimatch@^10` -> `11.0.22` — Advisory: open Dependabot alert for the
  `minimatch` 10.x line (`<11.0.22`) addressed by #93. Upstream
  `@salesforce-ux/slds-linter` -> `@typescript-eslint/parser` ->
  `@typescript-eslint/typescript-estree@8.72.0` requests
  `minimatch@^10.2.2`; this cross-major override forces the patched 11.0.22
  release. (`glob@15.0.5` requests `minimatch@^11.0.13` and resolves its own
  11.0.13 copy, which these selectors do not match.) Remove when the TypeScript
  ESLint chain upgrades to `minimatch` `11.0.22` or newer, or stops depending
  on `minimatch`.

### Docs-site overrides (`docs-site/package.json`)

- `css-select` `7.0.0` — Advisory: open Dependabot alert addressed by #93.
  Upstream `svgo@4.1.0` requests `css-select@^6.0.0`. Remove when `svgo` (or its
  replacement in the Astro/Starlight build) accepts `css-select` `7.0.0` or
  newer.
- `css-what` `8.1.0` — Advisory: open Dependabot alert addressed by #93.
  Upstream `svgo@4.1.0` requests `css-what@^7.0.0`, while the pinned
  `css-select@7.0.0` requests `^8.0.0`. Remove when `svgo` accepts `css-what`
  `8.1.0` or newer. The root package keeps `css-what` 6.2.2 because
  `@salesforce-ux/context-extractor` needs its default export; see #93.
- `domutils` `4.1.2` — Advisory: open Dependabot alert addressed by #93.
  Upstream `css-select@7.0.0` requests `domutils@^4.0.2`. Remove when the
  docs-site lock resolves `domutils` `4.1.2` or newer without the override.
- `parse5` `8.1.1` — Advisory: open Dependabot alert addressed by #93. Upstream
  `hast-util-from-html@2.1.0` and `hast-util-raw@9.2.1` request `parse5@^8.0.0`
  and `^8.1.0`. Remove when the docs-site lock resolves `parse5` `8.1.1` or
  newer without the override.

## Other scripts (outside the gate and CI)

- `npm run test:lwc` is the same `sfdx-lwc-jest` runner as `test:unit`.
  `test:lwc:coverage` and `test:unit:coverage` add coverage; `test:unit:watch`
  and `test:unit:debug` are for local work.
- `npm run test:e2e` runs the Playwright suite in `tests/playwright` against a
  live org, so it is not in `npm test`, the gate, or CI. It reads `SF_BASE_URL`
  and the auth file from `.env.playwright` (template:
  `.env.playwright.example`). `npm run test:e2e:setup` fills that file from the
  org alias (`SF_ORG_ALIAS`, default `checkr`), and `npm run test:e2e:auth`
  saves the browser sign-in to `SF_AUTH_FILE` (default
  `.playwright/auth/salesforce.json`). Both paths are git-ignored.
  `test:e2e:headed` and `test:e2e:ui` run the same suite visibly.

## Commit and staging hooks

- `.husky/pre-commit` runs `lint-staged`:
  - Prettier writes staged web, data, and XML files. For Markdown it runs
    Prettier, then `markdownlint-cli2 --fix`.
  - afmt writes staged Apex.
  - ESLint runs on staged Aura and LWC JavaScript.
  - Related LWC Jest tests run for staged LWC files.
- `.husky/commit-msg` runs commitlint with `@commitlint/config-conventional`, so
  a message such as `bad message` is rejected.
- The formatting baseline is commit `c728cef`, listed in
  `.git-blame-ignore-revs`. Pass `--ignore-revs-file .git-blame-ignore-revs` to
  `git blame` to skip it.

## Toolchain

| Item           | Value                                                                 | Where                                                   |
| -------------- | --------------------------------------------------------------------- | ------------------------------------------------------- |
| Node           | 22 or later (`engines.node` is `>=22`)                                | `package.json`, `ci.yml`                                |
| afmt           | 1.0.0 on `PATH`                                                       | `ci.yml`, [README](../README.md)                        |
| AER            | v1.6.23; the local binary must match                                  | `scripts/gate.mjs`, `aer upgrade`                       |
| Salesforce API | 67.0 for `sourceApiVersion` and every metadata `<apiVersion>`         | `sfdx-project.json`, `sfdx-source`                      |
| Docs theme     | `@syntax-syllogism/docs-theme` `^0.9.1`, from the public npm registry | `docs-site/package.json`, `docs-site/package-lock.json` |

## AER pin and known tool issues

- The local Apex gate includes every test in the reference package, including
  `CKR_SmokeSeedIT`, `CKR_AuditMaintenanceIT`, and `CKR_GateBypassIT`.
  Permission tests assign permission sets to a fresh Standard User inside
  `runAs` of the current admin, then exercise behavior in `runAs` of that user.
  Assigning permission sets to the already running user is not reflected by
  AER. Audit fixtures are created as the admin before switching users.

- The gate pins AER v1.6.23, the latest stable release. Keep the local binary on the
  same version with `aer upgrade`, or install it with
  `brew install octoberswimmer/tap/aer`.
- On 2026-11-25 at API 67.0, v1.6.23 passed all 113 Apex tests, including the
  4 user-mode tests that failed on v1.5.4. It also counts each `System.runAs`
  as one DML statement, as a real org does; v1.4.33 does not. A test that
  asserted zero DML statements inside `runAs` passed on v1.4.33 and failed in
  the org, so assert DML as a delta measured inside the `runAs` block.
- On 2026-10-20 at API 67.0, v1.4.32, v1.4.33, and v1.5.10 passed all 100 Apex
  tests. v1.5.4 failed 4 user-mode tests with "fields being inaccessible":
  - `CKR_AuditRecordGuardTest`: `triggersAndSystemInsert` and
    `referencedGateRuleDeletion`.
  - `CKR_DefaultTemplateVersionServiceTest`:
    `directStatusAndPublishedEditsRejected` and
    `reparentingImmutableChildrenRejected`.

  The same tests pass on v1.5.4 at API 66.0.

- Earlier pins avoided v1.5.5+ and v1.4.17+ for a `CKR_UserModeIT` ad-hoc delete
  failure that no longer reproduces. No upstream issue was opened, because the
  newer releases pass.
- File AER issues at <https://github.com/octoberswimmer/aer-dist/issues>.
- AER does not enforce record sharing. `*IT` tests that depend on sharing, such
  as `CKR_UserModeIT` parent Account access, must also pass in a Private-OWD org
  through `npm run org:evidence`.
