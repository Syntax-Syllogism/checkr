/**
 * Protects snapshot metadata and requires item edits to use the audited editor.
 */
public with sharing class CKR_ChecklistInstanceItemTriggerHandler {
  /**
   * Validates direct item updates and deletes before they reach the database.
   * @param operation current before-trigger operation
   * @param newRecords incoming item records
   * @param oldMap previous item state keyed by ID
   */
  public static void handle(
    System.TriggerOperation operation,
    List<CKR_ChecklistInstanceItem__c> newRecords,
    Map<Id, CKR_ChecklistInstanceItem__c> oldMap
  ) {
    switch on operation {
      when BEFORE_INSERT {
        for (CKR_ChecklistInstanceItem__c item : newRecords) {
          if (
            !CKR_DefaultChecklistInstanceService.isSnapshotItemInsert(
              item.CKR_ChecklistInstance__c
            )
            && !CKR_ChecklistViewerController.isAdHocItemInsert(
              item.CKR_ChecklistInstance__c
            )
          ) {
            item.addError(
              'Add checklist items through the CheckR create action or viewer.'
            );
          }
        }
      }
      when BEFORE_DELETE {
        CKR_AuditRecordGuard.blockUnlessMaintainer(oldMap.values());
      }
      when BEFORE_UPDATE {
        for (CKR_ChecklistInstanceItem__c item : newRecords) {
          validateUpdate(item, oldMap.get(item.Id));
        }
      }
    }
  }

  private static void validateUpdate(
    CKR_ChecklistInstanceItem__c item,
    CKR_ChecklistInstanceItem__c previous
  ) {
    if (snapshotFieldsChanged(item, previous)) {
      item.addError('Checklist item snapshot fields cannot be changed.');
      return;
    }
    Boolean metadataChanged = editorMetadataChanged(item, previous);
    if (previous.CKR_SourceType__c == 'Template' && metadataChanged) {
      item.addError('Template item configuration cannot be changed.');
      return;
    }
    if (
      !CKR_ChecklistViewerController.isItemEditorWrite(item.Id)
      && (metadataChanged || answerFieldsChanged(item, previous))
    ) {
      item.addError('Edit checklist items through the CheckR viewer.');
    }
  }
  private static Boolean snapshotFieldsChanged(
    CKR_ChecklistInstanceItem__c item,
    CKR_ChecklistInstanceItem__c previous
  ) {
    return CKR_ChecklistItemMutation.textChanged(
        previous.CKR_SourceType__c,
        item.CKR_SourceType__c
      )
      || item.CKR_ChecklistTemplateItem__c
        != previous.CKR_ChecklistTemplateItem__c
      || item.CKR_ChecklistInstance__c != previous.CKR_ChecklistInstance__c
      || item.CKR_Required__c != previous.CKR_Required__c
      || item.CKR_LockedFromTemplate__c != previous.CKR_LockedFromTemplate__c
      || item.CKR_SortOrder__c != previous.CKR_SortOrder__c;
  }

  private static Boolean editorMetadataChanged(
    CKR_ChecklistInstanceItem__c item,
    CKR_ChecklistInstanceItem__c previous
  ) {
    return CKR_ChecklistItemMutation.textChanged(
        previous.CKR_Label__c,
        item.CKR_Label__c
      )
      || item.CKR_ExplanationRequired__c != previous.CKR_ExplanationRequired__c
      || CKR_ChecklistItemMutation.textChanged(
        previous.CKR_ExplanationInputType__c,
        item.CKR_ExplanationInputType__c
      )
      || CKR_ChecklistItemMutation.textChanged(
        previous.CKR_ExplanationPicklistValues__c,
        item.CKR_ExplanationPicklistValues__c
      );
  }

  private static Boolean answerFieldsChanged(
    CKR_ChecklistInstanceItem__c item,
    CKR_ChecklistInstanceItem__c previous
  ) {
    return item.CKR_CheckboxValue__c != previous.CKR_CheckboxValue__c
      || CKR_ChecklistItemMutation.textChanged(
        previous.CKR_Explanation__c,
        item.CKR_Explanation__c
      )
      || item.CKR_AssigneeUser__c != previous.CKR_AssigneeUser__c
      || item.CKR_Completed__c != previous.CKR_Completed__c
      || item.CKR_CompletedBy__c != previous.CKR_CompletedBy__c
      || item.CKR_CompletedOn__c != previous.CKR_CompletedOn__c;
  }
}
