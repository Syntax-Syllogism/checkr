---
title: "Apex architecture"
description: "How CheckR's Apex is structured: thin triggers and controllers, services, selectors, gateways, and ports."
---

## Layers and data-access seams

Triggers and `@AuraEnabled` controllers are thin. Logic lives in services; queries live in selectors; DML lives in gateways. Each of these is reached through an interface (a _port_) and resolved by `CKR_AppFactory`:

```apex
CKR_IChecklistGateService gate = (CKR_IChecklistGateService) CKR_AppFactory.getInstance(
  CKR_IChecklistGateService.class
);
```

`CKR_AppFactory` is a type-keyed registry. `getInstance` returns the test override when one is registered, otherwise the default implementation. `setMock(Type, Object)` and `clearMocks()` are `@TestVisible` and are the only test hooks.

Base classes:

- `CKR_ServiceBase` (services): helpers to resolve the selectors, gateways and services a service uses.
- `CKR_SelectorBase` (selectors): `queryWithBinds`, `countWithBinds` (both user mode) and `querySystemModeWithBinds` (system mode, see below).

Both DML gateways take `CKR_DmlMode` for insert, update, and delete.
`ALL_OR_NONE` rolls back the batch when any row fails. `PARTIAL` returns each
row's result and preserves successful writes. A null mode uses
`ALL_OR_NONE`. The normal gateway uses `AccessLevel.USER_MODE`, as do the
normal selector query helpers.

`CKR_ParentAccess` exposes read and edit flags derived from the strongest
`CKR_ParentAccessLevel` returned by the parent access gateway. The viewer
accepts `CKR_ChecklistItemUpdateRequest` and `CKR_AdHocItemRequest`. The
create action reuses `CKR_ChecklistInstanceCreateRequest`. LWC callers send
those DTOs under the `request` argument. Their members are `{ get; set; }`
properties because Aura binds properties when deserializing LWC arguments.
`npm run test:aura-dtos` enforces this.

The viewer's item order is set in the query, not in the LWC: `CKR_ChecklistViewerSelector` orders items by `CKR_SortOrder__c` (nulls last), then `CreatedDate` and `Id`, and `ckrChecklistViewer` does not re-sort them. Required status does not affect order. An ad hoc item takes the instance's maximum sort order plus one after the mutation selector locks the checklist instance `FOR UPDATE` (`CKR_DefaultChecklistMutationSelector.selectChecklistInstanceById`), so it appears after template items and concurrent additions serialize to distinct increasing sort orders.

The instance, instance-item, and template-version triggers pass
`Trigger.operationType` to `CKR_ChecklistInstanceTriggerHandler`,
`CKR_ChecklistInstanceItemTriggerHandler`, and
`CKR_TemplateVersionTriggerHandler`. The instance handler accepts inserts only
from snapshot creation (`CKR_DefaultChecklistInstanceService.isSnapshotInsert`),
rejects later changes to the template, version, parent, and unique key, and
runs the audit guard (`CKR_AuditRecordGuard.validateInstanceDeletes`) before
deletes. The handlers route save and delete operations to lifecycle checks and
audit retention guards.

### Checklist item writes

`CKR_ChecklistViewerController` keeps the viewer's `@AuraEnabled` read and write
signatures and maps records to summaries. Item updates, ad hoc additions, ad
hoc removals, and rollup writes delegate to `CKR_IChecklistItemService`,
implemented by `CKR_DefaultChecklistItemService`. `CKR_ChecklistItemMutation`
maps viewer requests to item changes and applies completion rules.
`CKR_ItemWriteContext` holds the transaction-scoped snapshot-item-insert, ad
hoc-insert, and editor-write authorization flags; the item trigger handler and
services check, set, and clear that context directly. The item service
enforces the checklist edit permission itself, and `CKR_ChecklistItemText` and
`CKR_ChecklistViewerItemTimestamp` hold the shared text/explanation and
timestamp/stale-check helpers.

Before an item update writes anything, the service loads the item `FOR UPDATE`,
enforces the checklist edit permission, and requires the request's GMT ISO-8601
millisecond `lastModifiedDate` to match the stored `LastModifiedDate`. Adding an
ad hoc item also locks its checklist instance `FOR UPDATE` before computing the
next sort order. A missing or stale timestamp fails with a refresh prompt
before the savepoint, DML, audit or rollup. A successful update writes changed
user fields in user mode and completion state in system mode, records audit
events through `CKR_ChecklistItemAuditBuilder` (including ad hoc metadata
changes), and recalculates the instance rollup. Ad hoc removal requires
`CKR_Audit_Maintenance` plus item delete access and audits the item's label,
final answer, and original Id before deleting it.

### User-mode updates

A user-mode update fails if the record carries any field the user cannot write, including the master-detail parent (which cannot be granted in a permission set). Controllers therefore send a fresh SObject holding the Id and only the fields the flow changes, never the whole queried record.

## System-mode exceptions

Everything else runs in user mode. The exceptions fall into five categories, all deliberate. The [system-mode sites](#system-mode-sites) table lists every class that runs in system mode, and `npm run test:system-mode` fails when the table and the code diverge.

1. **Gate evaluation** (`CKR_ChecklistGateSelector`, `CKR_DefaultSupportedObjectSelector`, `CKR_DefaultChecklistGateService`, `CKR_ChecklistTriggerGateway`). All are `inherited sharing`. The gate is a control on the _parent_ object's save, so it must fire for every user, including one who has no CheckR permission set. If the gate read in user mode, a user without access to gate rules would silently bypass the gate. The supported-object read is system mode because it is non-sensitive configuration metadata.
2. **Audit writes** go through `CKR_ISystemDmlGateway` (`CKR_SystemModeDmlGateway`). Users have no create permission on `CKR_ChecklistAuditEvent__c`, so they cannot forge audit events; the application writes them on the user's behalf. Gate bypass audits on `CKR_GateBypassEvent__c` also use this gateway from `CKR_DefaultChecklistGateService`, with all-or-none insertion. `CKR_Admin` can read all bypass events; the dedicated bypass permission set grants read-only object access.

3. **Snapshot creation and derived progress** go through `CKR_ISystemDmlGateway`. `CKR_DefaultChecklistInstanceService.insertSnapshot` inserts the instance and its template items atomically after checking create permission and parent edit access. A transaction-scoped authorization (`CKR_ItemWriteContext` for the snapshot items and the instance service's snapshot key for the instance) allows the insert and the instance guard freezes the template, version, parent and unique key. `CKR_DefaultChecklistItemService.updateChecklistInstanceRollup` updates read-only progress fields, including `CKR_IsComplete__c`, which feeds the gate.

4. **Gate-driving item fields** (`CKR_Required__c`, `CKR_Completed__c`, `CKR_CompletedBy__c`, `CKR_CompletedOn__c`) are read-only for `CKR_User`. The application writes them in system mode through `CKR_ISystemDmlGateway`: template item inserts in `CKR_DefaultChecklistInstanceService.insertSnapshot` and completion state on `CKR_DefaultChecklistItemService.updateChecklistItem`. Universally required fields (for example `CKR_SourceType__c`) cannot carry field permissions in Salesforce; they are always accessible to users with object access.

5. **Audit retention reads** (`CKR_AuditRetentionSelector`, `without sharing`): a system-mode aggregate query detects all audit children before instance deletion, regardless of the actor's visibility. This prevents master-detail cascade from silently erasing hidden history. `CKR_AuditRecordGuard` exempts only `CKR_Audit_Maintenance` for audited instance deletion. Direct item deletion requires the same permission for every item. The same selector checks bypass-referenced rules before template/version cascades; those parents stay protected for maintainers too, matching the bypass rule lookup Restrict constraint. Export and explicitly remove linked bypass events before deleting configuration; see [retention](records-and-retention.md).

### System-mode sites

Each row is a class under `sfdx-source/checkr/main/classes` that uses a system-mode marker: `SYSTEM_MODE`, `querySystemModeWithBinds`, `systemDmlGateway()`, `CKR_ISystemDmlGateway`, or `without sharing`. Categories refer to the numbered list above; _seam_ rows are the shared plumbing the sites use.

| Class                                 | Methods                                                                                             | Why system mode                                                                        | Covering test                             |
| ------------------------------------- | --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ----------------------------------------- |
| `CKR_ChecklistGateSelector`           | `selectActivePublishedGateRulesByObjectApiName`, `selectInstancesByRecordId`                        | 1. The gate must read rules and instances for every user.                              | `CKR_ChecklistGateSelectorTest`           |
| `CKR_DefaultSupportedObjectSelector`  | `selectActiveByObjectApiName`                                                                       | 1. Non-sensitive configuration metadata that drives the gate.                          | `CKR_ChecklistSupportServicesTest`        |
| `CKR_DefaultChecklistGateService`     | `applyBypass`                                                                                       | 2. Users cannot create `CKR_GateBypassEvent__c`; the bypass audit is written for them. | `CKR_DefaultChecklistGateServiceTest`     |
| `CKR_DefaultChecklistAuditService`    | `record`                                                                                            | 2. Users cannot create `CKR_ChecklistAuditEvent__c`, so they cannot forge audits.      | `CKR_ChecklistSupportServicesTest`        |
| `CKR_DefaultChecklistItemService`     | `persistItemUpdate`, `updateChecklistInstanceRollup`                                                | 3 and 4. Completion state and `CKR_IsComplete__c` feed the gate.                       | `CKR_DefaultChecklistItemServiceTest`     |
| `CKR_DefaultChecklistInstanceService` | `insertSnapshot`                                                                                    | 3 and 4. Snapshots carry protected identity, item configuration and derived progress.  | `CKR_DefaultChecklistInstanceServiceTest` |
| `CKR_AuditRetentionSelector`          | `selectBypassReferencedTemplateIds`, `selectBypassReferencedVersionIds`, `selectAuditedInstanceIds` | 5. `without sharing`: deletion guards must see audit children the actor cannot.        | `CKR_AuditRecordGuardTest`                |
| `CKR_SelectorBase`                    | `querySystemModeWithBinds`                                                                          | Seam: the only system-mode query helper, used by the selectors above.                  | The selector tests above                  |
| `CKR_ServiceBase`                     | `systemDmlGateway`                                                                                  | Seam: resolves `CKR_ISystemDmlGateway` for services.                                   | The service tests above                   |
| `CKR_ISystemDmlGateway`               | `doInsert`, `doUpdate`, `doDelete`                                                                  | Seam: the system-mode DML port, separate from `CKR_IDmlGateway`.                       | `CKR_AppFactoryTest`                      |
| `CKR_SystemModeDmlGateway`            | `doInsert`, `doUpdate`, `doDelete`                                                                  | Seam: the only `AccessLevel.SYSTEM_MODE` DML.                                          | `CKR_DefaultDmlGatewayTest`               |
| `CKR_AppFactory`                      | `getInstance`                                                                                       | Seam: binds `CKR_ISystemDmlGateway` to `CKR_SystemModeDmlGateway`.                     | `CKR_AppFactoryTest`                      |

`CKR_ChecklistTriggerGateway` is part of gate evaluation (category 1) but has no row: it is `inherited sharing` and reaches system mode only through `CKR_DefaultChecklistGateService` and the gate selectors.

Operational reports and the CheckR Operations dashboard add no Apex and no system-mode path. They are declarative metadata that runs under the viewer's sharing and field access; see the [admin guide](admin-guide/10-reports.md#operational-reporting).

Do not add other system-mode paths without documenting them here.

## Permission sets

- `CKR_Admin`: administration of templates and gate rules, with view-all read-only audit access. Also grants the `CKR_TemplateVersionPublishController` class, which backs the Publish Version action.
- `CKR_User`: runtime access. Create snapshots and edit items through CheckR, edit instance due dates, and read templates and gate rules. No View All Records (sharing applies), no edit on derived rollup fields, no template or gate administration and no audit create. Grants access to the two `@AuraEnabled` controllers.
- `CKR_ReadOnly`: read only on objects and fields. It grants no Apex class access, so it cannot call the `@AuraEnabled` controllers.
- `CKR_GateBypass`: the `CKR_BypassGate` custom permission plus read-only access on `CKR_GateBypassEvent__c`. Operational only, not part of routine assignments; see [gate bypass operations](gate-bypass.md) and [security operations](security.md).
- `CKR_AuditMaintenance`: temporary audit edit/delete and view/modify-all, item deletion, and the maintenance custom permission. Assign separately; never routine access.

`CKR_Admin`, `CKR_User`, and `CKR_ReadOnly` all grant read (never edit) on the `CKR_AgeBand__c` report formula, so the viewer-run operational reports keep their age grouping for every runtime user.

Required fields and master-detail fields cannot appear in permission sets, so they are absent from every set above.

## Testing

### Stub API mocks

Unit tests do not hand-write fake classes. `CKR_Mocks.MethodRecorder` implements `System.StubProvider`, records every call, and returns canned responses:

```apex
CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder()
  .when('doUpdate', new List<Database.SaveResult>());
CKR_AppFactory.setMock(CKR_IDmlGateway.class, CKR_Mocks.stub(CKR_IDmlGateway.class, dml));
// ... run code under test ...
Assert.areEqual(1, dml.callCount('doUpdate'));
List<SObject> sent = (List<SObject>) dml.argumentsAt('doUpdate', 0)[0];
```

Recorder methods: `when`, `whenSequence` (ordered responses, last repeats), `whenThrow`, `whenThrowOnCall` (fails one numbered call, for rollback tests), `assignsIds` (gives Id-less records a fake Id, as a real insert would), `performsRealUpdates` (explicit integration tests only), `callCount`, `lastArguments`, `argumentsAt`. `MethodRecorder` and `handleMethodCall` are `virtual`, so a test can subclass the recorder to observe state during a DML call, as the item write-authorization tests do.

`Database.SaveResult` has no public constructor. Build one by JSON-deserializing `{"success":true,"id":"..."}`. A stub that returns the wrong type for a method fails at the call site with a type error, so give every stubbed method a response of the right type.

### Test records

`CKR_TestRecords.build(SObjectType, Map<String, Object>)` builds an in-memory record by JSON-deserializing the field map (no DML, so no required-field or validation failures). It throws `CKR_TestRecordsException` on an unknown field name, because deserialization would otherwise ignore typos silently. `fakeId(type, n)` returns a valid deterministic Id.

### Test tiers

| Tier              | How                                                                                                                                                | Covers                                                                                                                                                                                         |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Node (no org)     | `npm test` (lint, SLDS, prettier, afmt, LWC Jest, markdownlint, and the `test:*` suites; full list in [testing](testing.md#no-org-suite-npm-test)) | Static checks and LWC unit tests, plus report and report-type XML, evidence-harness units, object-model and security docs against metadata, the system-mode inventory, and admin-guide images. |
| Analyzer (no org) | `npm run analyze` (the gate runs it with `--if-installed`; CI job `code-analyzer`)                                                                 | Salesforce Code Analyzer v5 over `sfdx-source/checkr` and `scripts`: zero findings at every severity and no engine errors.                                                                     |
| AER (no org)      | `npm run test:apex` (checkr + reference, with no skips), run by `node scripts/gate.mjs`; not run in CI                                             | Unit tests and DB-backed `*IT` / selector tests, in the AER in-memory database.                                                                                                                |
| Real org          | `npm run org:evidence` (evidence); ad hoc `sf`/`sfq` apex run                                                                                      | Real sharing, `UserRecordAccess`, permission-set enforcement, Playwright e2e.                                                                                                                  |

Commands, the CI job, hooks, and toolchain pins are in [testing](testing.md).

Notes on AER:

- `-p CKR_Admin` assigns the permission set to the test user. Without it, user-mode queries fail with "No such column" because FLS hides every field.
- AER treats master-detail fields as FLS-gated, unlike Salesforce.
- AER requires a license: without one it stops at 100 test methods, and the suite has more. Set `AER_LICENSE_KEY` locally and never commit it. AER does not run in CI.
- Behaviour AER cannot confirm (`UserRecordAccess` in user mode, `countQueryWithBinds(AccessLevel)` at API 66, sharing rules) needs a real-org run; see org evidence.

## Template version lifecycle and gate evaluation

`CKR_IChecklistTemplateVersionService.publish(Id)` resolves to
`CKR_DefaultTemplateVersionService`. The implementation locks the template row
through `CKR_IChecklistTemplateVersionSelector`, then rereads the requested
version after the lock. Only Draft versions with at least one item can publish.
It retires all previous Published versions to Historical, publishes the Draft
with `CKR_PublishedBy__c` and `CKR_PublishedOn__c`, and updates
`CKR_CurrentPublishedVersion__c`. User-mode DML runs under a savepoint: any
failure rolls back the entire cutover even when a caller catches the exception.
The shared template lock serializes concurrent publishers.

The version trigger delegates to `CKR_TemplateVersionLifecycleService`, which
rejects direct lifecycle transitions and edits to Published/Historical versions.
Only version IDs held privately by the publish service during its DML may change
lifecycle status. Cross-object validation rules reject inserts and edits of items
and gate rules whose parent version is Published or Historical. Thin delete
triggers also prevent direct deletion of immutable versions, items, and rules.
Whole-template deletion still uses Salesforce master-detail cascade (for example,
scoped evidence-fixture cleanup). No new
system-mode exception is introduced. The admin action calls the service through
`CKR_TemplateVersionPublishController`; see [publishing instructions](template-version-publishing.md).

The gate selector reads active rules from both Published and Historical
versions and loads all matching instances, including incomplete instances, in
system mode. For each parent record and template, an existing instance selects
only its own version's rules. A matching rule blocks only if that instance is
incomplete. Without an instance, only the Published version's rules apply and a
matching rule blocks. Rules keep their sort order (`CKR_SortOrder__c`, then
`CreatedDate`), and the first blocking rule supplies the error. Historical rules
for other instance versions do not apply. Publishing never migrates instances.

**Inserts are not gated.** In `before insert`, Salesforce has
no record Id and `Trigger.newMap` is null. `CKR_ChecklistTriggerGateway` returns
without calling the gate service. Checklist attachment requires a persisted
record. A unit test pins this early return; `CKR_InsertGatingIT` exercises the
reference Account trigger, and the `insert-gating` evidence scenario asserts
that matching inserts succeed.

## Audited gate bypass

`CKR_IGateBypass` resolves through `CKR_AppFactory` to `CKR_GateBypass`.
The service caches the effective source per running user per transaction:
`CKR_BypassGate` custom permission first, then the effective hierarchy
`CKR_Settings__c.CKR_BypassGate__c`, otherwise null. Explicit false values at a
more specific scope override true values inherited from org or profile.

Gate evaluation completes normally before applying bypass. Only blocked results
are changed to allowed; their existing `gateRuleId` identifies the first blocking
rule. One bulk system-mode insert records actor, parent Id and object, rule,
source, time and original error. Allowed saves emit nothing. Evaluation errors
and audit insertion failures propagate, preventing unaudited saves. Events share
the parent save transaction and roll back if the save fails. Inserts remain
ungated. The audit object is private and independent of checklist instances;
deleting a gate rule clears its lookup without deleting the audit.

AER supports hierarchy resolution and transaction caching, but dynamic
`PermissionSetAssignment` to the already running user does not refresh
`FeatureManagement.checkPermission` in AER. Integration tests assign permissions
to a fresh Standard User before entering `runAs` for that user. Permission assignment, source precedence and
real trigger updates are confirmed by the successful
`bypass` org scenario and
reference `CKR_GateBypassIT` test.
Earlier initialization failures remain in the evidence history. See the
org evidence catalog and [operator instructions](gate-bypass.md).
