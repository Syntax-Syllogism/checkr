import { randomUUID } from "node:crypto";

const BULK_COMPLETED_ACCOUNTS = 100;
// AER measured 4 SOQL and 4 DML per snapshot, out of 100 SOQL and 150 DML.
const SNAPSHOT_BATCH_SIZE = 20;
// The item guard requires the viewer, measured at 5 SOQL and 6 DML per item.
const ITEM_BATCH_SIZE = 10;

export function readMetrics(result) {
  const line = result.logs
    ?.split("\n")
    .find((line) => line.includes("|DEBUG|CKR_EVIDENCE="));
  if (!line) throw new Error("CKR_EVIDENCE JSON was not found in the Apex log");
  return JSON.parse(line.slice(line.indexOf("CKR_EVIDENCE=") + 13));
}

// Fixtures are intentionally system-mode test data, scoped to this invocation.
export function seed(ctx, { count = 1, rules = 1, ownerId } = {}) {
  ctx.fixtureKey = `CKREvidence${randomUUID().replaceAll("-", "")}`;
  const key = ctx.lib.soqlLiteral(ctx.fixtureKey);
  ctx.runAnonymous(`
    String key = ${key};
    List<Account> accounts = new List<Account>();
    for (Integer i=0; i<${count}; i++) accounts.add(new Account(
      Name=key+'-'+i, Rating='Cold'${ownerId ? `, OwnerId=${ctx.lib.soqlLiteral(ownerId)}` : ""}));
    insert accounts;
    for (Integer i=0; i<${rules}; i++) {
      CKR_ChecklistTemplate__c template = new CKR_ChecklistTemplate__c(
        Name=key+'-'+i, CKR_DeveloperName__c=key+'_'+i,
        CKR_TargetObjectApiName__c='Account', CKR_SupportedObjectDeveloperName__c='Account', CKR_Active__c=true);
      insert template;
      CKR_ChecklistTemplateVersion__c version = new CKR_ChecklistTemplateVersion__c(
        CKR_ChecklistTemplate__c=template.Id, CKR_Status__c='Draft',
        CKR_VersionNumber__c=1, CKR_CompletionAccessMode__c='EditAccess');
      insert version;
      insert new CKR_ChecklistTemplateItem__c(CKR_ChecklistTemplateVersion__c=version.Id,
        CKR_Label__c='Evidence required item', CKR_Required__c=true, CKR_ExplanationInputType__c='Text', CKR_SortOrder__c=1);
      insert new CKR_ChecklistGateRule__c(CKR_ChecklistTemplateVersion__c=version.Id,
        CKR_Active__c=true, CKR_ProtectedActionType__c='SpecificFieldValueChange',
        CKR_TargetFieldApiName__c='Rating', CKR_TargetValue__c='Hot',
        CKR_ErrorMessage__c=key+' requires completion', CKR_SortOrder__c=i);
      ((CKR_IChecklistTemplateVersionService)CKR_AppFactory.getInstance(CKR_IChecklistTemplateVersionService.class)).publish(version.Id);
    }
  `);
  if (count === 200) {
    for (let rule = 0; rule < rules; rule++) {
      seedCompletedSnapshots(
        ctx,
        ctx.lib.soqlLiteral(`${ctx.fixtureKey}_${rule}`)
      );
    }
  }
}

function seedCompletedSnapshots(ctx, templateName) {
  for (
    let start = 0;
    start < BULK_COMPLETED_ACCOUNTS;
    start += SNAPSHOT_BATCH_SIZE
  ) {
    const size = Math.min(SNAPSHOT_BATCH_SIZE, BULK_COMPLETED_ACCOUNTS - start);
    const names = Array.from({ length: size }, (_, offset) =>
      ctx.lib.soqlLiteral(`${ctx.fixtureKey}-${start + offset}`)
    );
    ctx.runAnonymous(`
      CKR_ChecklistTemplate__c template = [SELECT Id FROM CKR_ChecklistTemplate__c WHERE CKR_DeveloperName__c=${templateName}];
      Set<String> names = new Set<String>{${names.join(", ")}};
      List<Account> accounts = [SELECT Id FROM Account WHERE Name IN :names];
      System.Assert.areEqual(names.size(), accounts.size(), 'Missing bulk fixture Accounts');
      CKR_IChecklistInstanceService service = (CKR_IChecklistInstanceService)CKR_AppFactory.getInstance(CKR_IChecklistInstanceService.class);
      for (Account account : accounts) {
        CKR_ChecklistInstanceCreateRequest request = new CKR_ChecklistInstanceCreateRequest();
        request.parentRecordId = account.Id;
        request.parentObjectApiName = 'Account';
        request.templateId = template.Id;
        CKR_ChecklistInstanceCreateResult created = service.createFromTemplate(request);
        System.Assert.isTrue(created.success, String.join(created.messages, '; '));
      }
    `);
  }

  // Each seeded template has one required item per snapshot.
  for (
    let start = 0;
    start < BULK_COMPLETED_ACCOUNTS;
    start += ITEM_BATCH_SIZE
  ) {
    const size = Math.min(ITEM_BATCH_SIZE, BULK_COMPLETED_ACCOUNTS - start);
    ctx.runAnonymous(`
      List<CKR_ChecklistInstanceItem__c> items = [
        SELECT Id, LastModifiedDate FROM CKR_ChecklistInstanceItem__c
        WHERE CKR_ChecklistInstance__r.CKR_ChecklistTemplate__r.CKR_DeveloperName__c=${templateName}
          AND CKR_Required__c=true AND CKR_Completed__c=false
        LIMIT ${size}
      ];
      System.Assert.areEqual(${size}, items.size(), 'Missing incomplete bulk fixture items');
      for (CKR_ChecklistInstanceItem__c item : items) {
        CKR_ChecklistItemUpdateRequest request = new CKR_ChecklistItemUpdateRequest();
        request.checklistItemId = item.Id;
        request.lastModifiedDate = CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(item.LastModifiedDate);
        request.checkboxValue = true;
        CKR_ChecklistViewerController.updateChecklistItem(request);
      }
    `);
  }

  ctx.runAnonymous(`
    Integer completed = [
      SELECT COUNT() FROM CKR_ChecklistInstance__c
      WHERE CKR_ChecklistTemplate__r.CKR_DeveloperName__c=${templateName} AND CKR_IsComplete__c=true
    ];
    System.Assert.areEqual(${BULK_COMPLETED_ACCOUNTS}, completed, 'Bulk fixture checklists must be complete');
  `);
}

export function cleanup(ctx) {
  if (!ctx.fixtureKey) return;
  // Never use the smoke seeder's org-wide reset; touch only this run's fixtures.
  withAuditMaintenance(ctx, () =>
    ctx.runAnonymous(`
    String prefix=${ctx.lib.soqlLiteral(ctx.fixtureKey + "%")};
    List<CKR_ChecklistTemplate__c> templates=[SELECT Id, CKR_CurrentPublishedVersion__c FROM CKR_ChecklistTemplate__c WHERE CKR_DeveloperName__c LIKE :prefix];
    Set<Id> ids=new Map<Id, CKR_ChecklistTemplate__c>(templates).keySet();
    delete [SELECT Id FROM CKR_ChecklistAuditEvent__c WHERE CKR_ChecklistInstance__r.CKR_ChecklistTemplate__c IN :ids];
    delete [SELECT Id FROM CKR_ChecklistInstance__c WHERE CKR_ChecklistTemplate__c IN :ids];
    for (CKR_ChecklistTemplate__c template:templates) template.CKR_CurrentPublishedVersion__c=null;
    update templates;
    // Master-detail cascade is reserved for removing this isolated fixture graph.
    delete templates;
    delete [SELECT Id FROM Account WHERE Name LIKE :prefix];
  `)
  );
}

export const noOp = async () => {};

// Scope elevated cleanup privileges to the operation and preserve prior grants.
export function withAuditMaintenance(ctx, action, username) {
  username ??= ctx.sfJson(["org", "display"]).result.username;
  const query = `SELECT Id FROM PermissionSetAssignment WHERE Assignee.Username=${ctx.lib.soqlLiteral(username)} AND PermissionSet.Name='CKR_AuditMaintenance'`;
  const held = ctx.soql(query).length > 0;
  try {
    if (!held)
      ctx.sfJson([
        "org",
        "assign",
        "permset",
        "--name",
        "CKR_AuditMaintenance",
        "--on-behalf-of",
        username
      ]);
    return action();
  } finally {
    if (!held)
      for (const row of ctx.soql(query))
        ctx.sfJson([
          "data",
          "delete",
          "record",
          "--sobject",
          "PermissionSetAssignment",
          "--record-id",
          row.Id
        ]);
  }
}
