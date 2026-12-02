/**
 * Validates and audits ad hoc item removal for checklist maintainers.
 */
public inherited sharing class CKR_ChecklistItemRemoval {
  /**
   * Checks maintenance permission and object access for item deletion.
   * @return true when the current user can delete checklist items
   */
  public static Boolean canDeleteItems() {
    CKR_IParentAccessGateway access =
      (CKR_IParentAccessGateway) CKR_AppFactory.getInstance(
        CKR_IParentAccessGateway.class
      );
    return access.hasCustomPermission('CKR_Audit_Maintenance')
      && CKR_ChecklistInstanceItem__c.SObjectType.getDescribe(
          SObjectDescribeOptions.DEFERRED
        )
        .isDeletable();
  }

  private static CKR_ChecklistInstanceItem__c selectAdHocItemForRemoval(
    Id checklistItemId
  ) {
    if (checklistItemId == null) {
      throw new AuraHandledException('A checklist item is required.');
    }

    if (!canDeleteItems()) {
      String message =
        'Ask an administrator with CheckR Audit Maintenance and item delete access to remove this item.';
      AuraHandledException failure = new AuraHandledException(message);
      failure.setMessage(message);
      throw failure;
    }

    CKR_IChecklistMutationSelector selector =
      (CKR_IChecklistMutationSelector) CKR_AppFactory.getInstance(
        CKR_IChecklistMutationSelector.class
      );
    CKR_ChecklistInstanceItem__c itemRecord =
      selector.selectChecklistItemById(checklistItemId);
    if (itemRecord == null) {
      throw new AuraHandledException(
        'The requested checklist item was not found.'
      );
    }

    if (itemRecord.CKR_SourceType__c != 'AdHoc') {
      throw new AuraHandledException(
        'Only ad hoc checklist items can be removed.'
      );
    }

    return itemRecord;
  }

  /**
   * Removes an authorized ad hoc item and records the removal atomically.
   * @param checklistItemId ID of the item requested for removal
   */
  public static void removeAdHocItem(Id checklistItemId) {
    CKR_ChecklistInstanceItem__c itemRecord =
      selectAdHocItemForRemoval(checklistItemId);
    CKR_ChecklistItemMutation.enforceChecklistPermission(
      itemRecord.CKR_ChecklistInstance__r
    );
    CKR_IDmlGateway dml =
      (CKR_IDmlGateway) CKR_AppFactory.getInstance(CKR_IDmlGateway.class);
    CKR_IChecklistAuditService audit =
      (CKR_IChecklistAuditService) CKR_AppFactory.getInstance(
        CKR_IChecklistAuditService.class
      );
    Savepoint checkpoint = Database.setSavepoint();
    try {
      auditAdHocRemoval(itemRecord, audit);
      dml.doDelete(
        new List<SObject>{
          new CKR_ChecklistInstanceItem__c(Id = itemRecord.Id)
        },
        CKR_DmlMode.ALL_OR_NONE
      );
    } catch (Exception failure) {
      Database.rollback(checkpoint);
      throw failure;
    } finally {
      Database.releaseSavepoint(checkpoint);
    }
  }

  private static void auditAdHocRemoval(
    CKR_ChecklistInstanceItem__c itemRecord,
    CKR_IChecklistAuditService audit
  ) {
    audit.record(
      new List<CKR_ChecklistAuditEvent__c>{
        new CKR_ChecklistAuditEvent__c(
          CKR_ChecklistInstance__c = itemRecord.CKR_ChecklistInstance__c,
          CKR_ChecklistInstanceItem__c = itemRecord.Id,
          CKR_EventType__c = 'AdHocItemRemoved',
          CKR_OldValue__c = String.valueOf(itemRecord.Id),
          CKR_Details__c = 'Ad hoc item removed'
        )
      }
    );
  }
}
