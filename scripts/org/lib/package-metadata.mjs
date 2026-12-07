import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

export const CHECKR_PACKAGE = "checkr";
export const PERMISSION_SETS = [
  "CKR_Admin",
  "CKR_User",
  "CKR_ReadOnly",
  "CKR_GateBypass",
  "CKR_AuditMaintenance"
];
export const LWC_BUNDLES = [
  "ckrChecklistViewer",
  "ckrChecklistCreateAction",
  "ckrPublishTemplateVersion"
];
export const REFERENCE_SHIM = "sfdx-source/reference/main/triggers";
const REFERENCE_SHIM_TRIGGER = "CKR_AccountTrigger";
// The post-install step from docs/installation.md: a subscriber enables an
// object by deploying its own trigger shim. The reference Account shim stands
// in for it; the supported-object record for Account ships in the package.
export function deployReferenceShim(ctx) {
  return ctx.sfJson([
    "project",
    "deploy",
    "start",
    "--source-dir",
    join(ctx.root, REFERENCE_SHIM),
    "--wait",
    "20"
  ]).result;
}

const queryTooling = (sfJson, query) =>
  sfJson([
    "data",
    "query",
    "--use-tooling-api",
    "--query",
    query
  ]).result?.records ?? [];

export function removeReferenceShim({ sfJson, root, lib }) {
  const triggers = queryTooling(
    sfJson,
    `SELECT Id FROM ApexTrigger WHERE Name = ${lib.soqlLiteral(REFERENCE_SHIM_TRIGGER)}`
  );
  if (!triggers.length) return;

  const { sourceApiVersion } = JSON.parse(
    readFileSync(join(root, "sfdx-project.json"), "utf8")
  );
  const dir = mkdtempSync(join(tmpdir(), "checkr-uninstall-"));
  try {
    const manifest = join(dir, "package.xml");
    const destructive = join(dir, "destructiveChanges.xml");
    const packageXml = (types = "") => `<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata">
${types}  <version>${sourceApiVersion}</version>
</Package>
`;
    writeFileSync(manifest, packageXml());
    writeFileSync(
      destructive,
      packageXml(`  <types>
    <members>${REFERENCE_SHIM_TRIGGER}</members>
    <name>ApexTrigger</name>
  </types>
`)
    );
    sfJson([
      "project",
      "deploy",
      "start",
      "--manifest",
      manifest,
      "--post-destructive-changes",
      destructive,
      "--ignore-conflicts",
      "--wait",
      "20"
    ]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function packageMetadata(ctx) {
  const permissionSets = ctx
    .soql(
      `SELECT Name FROM PermissionSet WHERE Name IN (${PERMISSION_SETS.map(ctx.lib.soqlLiteral).join(", ")})`
    )
    .map((row) => row.Name);
  const lwc = queryTooling(
    ctx.sfJson,
    `SELECT DeveloperName FROM LightningComponentBundle WHERE DeveloperName IN (${LWC_BUNDLES.map(ctx.lib.soqlLiteral).join(", ")})`
  ).map((row) => row.DeveloperName);
  // Querying the type proves it exists; the Account row ships with the package.
  const supportedObjects = ctx
    .soql("SELECT DeveloperName FROM CKR_SupportedObject__mdt")
    .map((row) => row.DeveloperName);
  return { permissionSets, lwc, supportedObjects };
}

export function checkPackageMetadata(ctx, metadata) {
  const missing = (expected, found) =>
    expected.filter((name) => !found.includes(name));
  const permsets = missing(PERMISSION_SETS, metadata.permissionSets);
  ctx.check(
    "packaged permission sets exist",
    !permsets.length,
    permsets.length ? `missing ${permsets.join(", ")}` : ""
  );
  const lwc = missing(LWC_BUNDLES, metadata.lwc);
  ctx.check(
    "packaged LWCs exist",
    !lwc.length,
    lwc.length ? `missing ${lwc.join(", ")}` : ""
  );
  ctx.check(
    "CKR_SupportedObject__mdt ships the Account record",
    metadata.supportedObjects.includes("Account"),
    metadata.supportedObjects.join(", ")
  );
}

// Checklist rows owned by this run's fixture key, compared across an upgrade.
export function fixtureSnapshot(ctx) {
  const prefix = ctx.lib.soqlLiteral(`${ctx.fixtureKey}%`);
  const template = `CKR_ChecklistTemplate__r.CKR_DeveloperName__c LIKE ${prefix}`;
  return {
    templates: ctx.soql(
      `SELECT Id, CKR_CurrentPublishedVersion__c FROM CKR_ChecklistTemplate__c WHERE CKR_DeveloperName__c LIKE ${prefix} ORDER BY Id`
    ),
    versions: ctx.soql(
      `SELECT Id, CKR_Status__c FROM CKR_ChecklistTemplateVersion__c WHERE ${template} ORDER BY Id`
    ),
    instances: ctx.soql(
      `SELECT Id, CKR_IsComplete__c FROM CKR_ChecklistInstance__c WHERE ${template} ORDER BY Id`
    ),
    items: ctx.soql(
      `SELECT Id, CKR_Completed__c FROM CKR_ChecklistInstanceItem__c WHERE CKR_ChecklistInstance__r.${template} ORDER BY Id`
    ),
    auditEvents: ctx.soql(
      `SELECT Id FROM CKR_ChecklistAuditEvent__c WHERE CKR_ChecklistInstance__r.${template} ORDER BY Id`
    )
  };
}

// Saves an Account as the non-admin worker; returns the gate error, if any.
export function workerSave(ctx, accountId, rating) {
  try {
    ctx.sfJson([
      "data",
      "update",
      "record",
      "--target-org",
      ctx.worker,
      "--sobject",
      "Account",
      "--record-id",
      accountId,
      "--values",
      `Rating=${rating}`
    ]);
    return null;
  } catch (error) {
    return error.message;
  }
}
