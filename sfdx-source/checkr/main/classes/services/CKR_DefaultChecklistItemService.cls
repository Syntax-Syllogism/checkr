/**
 * Applies authorized checklist item edits, ad hoc additions and removals, and
 * derived progress updates. System-mode writes are documented in
 * docs/architecture.md.
 */
public with sharing class CKR_DefaultChecklistItemService
  extends CKR_ServiceBase implements CKR_IChecklistItemService {
  private void enforceChecklistPermission(
    CKR_ChecklistInstance__c instanceRecord
  ) {
    if (!permissionService().canUpdateChecklistInstance(instanceRecord)) {
      throw new AuraHandledException(
        'You do not have permission to update checklist items for this checklist.'
      );
    }
  }

  /**
   * Checks maintenance permission and object access for item deletion.
   * @return true when the current user can delete checklist items
   */
  public Boolean canDeleteItems() {
    CKR_IParentAccessGateway access = parentAccessGateway();
    return access.hasCustomPermission('CKR_Audit_Maintenance')
      && CKR_ChecklistInstanceItem__c.SObjectType.getDescribe(
          SObjectDescribeOptions.DEFERRED
        )
        .isDeletable();
  }

  /**
   * Updates the item answer and assignee, records changes, and refreshes progress.
   * @param request request from the caller
   */
  public void updateChecklistItem(CKR_ChecklistItemUpdateRequest request) {
    CKR_ChecklistItemMutation.validateUpdateRequest(request);

    CKR_ChecklistInstanceItem__c itemRecord =
      mutationSelector().selectChecklistItemById(request.checklistItemId);
    if (itemRecord == null) {
      throw new AuraHandledException(
        'The requested checklist item was not found.'
      );
    }

    enforceChecklistPermission(itemRecord.CKR_ChecklistInstance__r);
    CKR_ChecklistViewerItemTimestamp.validateLastModifiedDate(
      itemRecord,
      request.lastModifiedDate
    );

    CKR_ChecklistInstanceItem__c oldItemRecord =
      itemRecord.clone(true, false, false, false);
    CKR_ChecklistItemMutation.applyUpdate(itemRecord, request);

    List<CKR_ChecklistAuditEvent__c> auditEvents =
      CKR_ChecklistItemAuditBuilder.buildUpdateAuditEvents(
        oldItemRecord,
        itemRecord
      );

    Savepoint checkpoint = Database.setSavepoint();
    Id previousEditingItemId =
      CKR_ItemWriteContext.setItemEditorWrite(itemRecord.Id);
    try {
      persistItemUpdate(itemRecord);
      CKR_ItemWriteContext.clearItemEditorWrite(previousEditingItemId);
      auditService().record(auditEvents);
      updateChecklistInstanceRollup(itemRecord.CKR_ChecklistInstance__c);
    } catch (Exception failure) {
      Database.rollback(checkpoint);
      throw failure;
    } finally {
      Database.releaseSavepoint(checkpoint);
      CKR_ItemWriteContext.clearItemEditorWrite(previousEditingItemId);
    }
  }

  private void persistItemUpdate(CKR_ChecklistInstanceItem__c itemRecord) {
    dmlGateway()
      .doUpdate(
        new List<SObject>{ CKR_ChecklistItemMutation.itemChanges(itemRecord) },
        CKR_DmlMode.ALL_OR_NONE
      );
    // Completion state feeds the rollup gate, so it is written in system mode
    // and users have no direct edit access to it. See docs/architecture.md.
    systemDmlGateway()
      .doUpdate(
        new List<SObject>{
          new CKR_ChecklistInstanceItem__c(
            Id = itemRecord.Id,
            CKR_Completed__c = itemRecord.CKR_Completed__c,
            CKR_CompletedBy__c = itemRecord.CKR_CompletedBy__c,
            CKR_CompletedOn__c = itemRecord.CKR_CompletedOn__c
          )
        },
        CKR_DmlMode.ALL_OR_NONE
      );
  }

  /**
   * Appends an optional ad hoc item to the checklist and records its creation.
   * @param request request from the caller
   */
  public void addAdHocItem(CKR_AdHocItemRequest request) {
    CKR_ChecklistItemMutation.validateAdHocRequest(request);

    CKR_ChecklistInstance__c instanceRecord =
      mutationSelector()
        .selectChecklistInstanceById(request.checklistInstanceId);
    if (instanceRecord == null) {
      throw new AuraHandledException(
        'The requested checklist instance was not found.'
      );
    }

    enforceChecklistPermission(instanceRecord);

    Decimal nextSortOrder =
      mutationSelector().selectNextAdHocSortOrder(request.checklistInstanceId);

    CKR_ChecklistInstanceItem__c newItem =
      CKR_ChecklistItemMutation.buildAdHocItem(request, nextSortOrder);
    Savepoint checkpoint = Database.setSavepoint();
    Id previousAdHocParentId =
      CKR_ItemWriteContext.setAdHocItemInsert(request.checklistInstanceId);
    try {
      dmlGateway()
        .doInsert(new List<SObject>{ newItem }, CKR_DmlMode.ALL_OR_NONE);
      CKR_ItemWriteContext.clearAdHocItemInsert(previousAdHocParentId);
      auditAdHocAddition(newItem);
    } catch (Exception failure) {
      Database.rollback(checkpoint);
      throw failure;
    } finally {
      Database.releaseSavepoint(checkpoint);
      CKR_ItemWriteContext.clearAdHocItemInsert(previousAdHocParentId);
    }
  }

  private void auditAdHocAddition(CKR_ChecklistInstanceItem__c newItem) {
    auditService()
      .record(
        new List<CKR_ChecklistAuditEvent__c>{
          new CKR_ChecklistAuditEvent__c(
            CKR_ChecklistInstance__c = newItem.CKR_ChecklistInstance__c,
            CKR_ChecklistInstanceItem__c = newItem.Id,
            CKR_EventType__c = 'AdHocItemAdded',
            CKR_NewValue__c = newItem.CKR_Label__c,
            CKR_Details__c = 'Ad hoc item created'
          )
        }
      );
  }

  /**
   * Audits and removes an ad hoc item from an editable checklist.
   * @param checklistItemId ID of the checklist item
   */
  public void removeAdHocItem(Id checklistItemId) {
    CKR_ChecklistInstanceItem__c itemRecord =
      selectAdHocItemForRemoval(checklistItemId);
    enforceChecklistPermission(itemRecord.CKR_ChecklistInstance__r);
    Savepoint checkpoint = Database.setSavepoint();
    try {
      auditAdHocRemoval(itemRecord);
      dmlGateway()
        .doDelete(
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

  private CKR_ChecklistInstanceItem__c selectAdHocItemForRemoval(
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

    CKR_ChecklistInstanceItem__c itemRecord =
      mutationSelector().selectChecklistItemById(checklistItemId);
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

  private void auditAdHocRemoval(CKR_ChecklistInstanceItem__c itemRecord) {
    String finalAnswer =
      'Checked: '
      + (itemRecord.CKR_CheckboxValue__c == true)
      + '; Explanation: '
      + (
        itemRecord.CKR_Explanation__c == null
        ? ''
        : itemRecord.CKR_Explanation__c
      );
    auditService()
      .record(
        new List<CKR_ChecklistAuditEvent__c>{
          new CKR_ChecklistAuditEvent__c(
            CKR_ChecklistInstance__c = itemRecord.CKR_ChecklistInstance__c,
            CKR_ChecklistInstanceItem__c = itemRecord.Id,
            CKR_EventType__c = 'AdHocItemRemoved',
            CKR_OldValue__c = itemRecord.CKR_Label__c,
            CKR_NewValue__c = finalAnswer,
            CKR_Details__c = 'Ad hoc item removed; Item Id: ' + itemRecord.Id
          )
        }
      );
  }

  /**
   * Recalculates derived completion and progress for a checklist instance.
   * @param checklistInstanceId ID of the checklist instance
   */
  public void updateChecklistInstanceRollup(Id checklistInstanceId) {
    if (checklistInstanceId == null) {
      return;
    }

    CKR_IChecklistMutationSelector selector = mutationSelector();
    CKR_ChecklistInstance__c instanceRecord =
      selector.selectChecklistInstanceForRollup(checklistInstanceId);
    if (instanceRecord == null) {
      return;
    }

    Integer requiredCount =
      selector.countRequiredTemplateItems(checklistInstanceId);
    Integer completedCount =
      selector.countCompletedRequiredTemplateItems(checklistInstanceId);

    // Derived rollup state (IsComplete feeds the parent-save gate) is written
    // in system mode so users cannot set it directly. See docs/architecture.md.
    systemDmlGateway()
      .doUpdate(
        new List<SObject>{
          CKR_ChecklistRollup.buildChanges(
            instanceRecord.Id,
            requiredCount,
            completedCount
          )
        },
        CKR_DmlMode.ALL_OR_NONE
      );
  }

  private static CKR_IChecklistMutationSelector mutationSelector() {
    return (CKR_IChecklistMutationSelector) CKR_AppFactory.getInstance(
      CKR_IChecklistMutationSelector.class
    );
  }
}
