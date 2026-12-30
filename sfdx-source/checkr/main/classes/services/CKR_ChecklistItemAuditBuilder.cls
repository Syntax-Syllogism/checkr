/**
 * Builds audit rows for the checklist fields editable in the viewer.
 */
public inherited sharing class CKR_ChecklistItemAuditBuilder {
  private static final Map<String, String> DETAILS_BY_TYPE =
    new Map<String, String>{
      'ItemCompleted' => 'Completion status changed',
      'ItemUncompleted' => 'Completion status changed',
      'AnswerChanged' => 'Checkbox answer changed',
      'ExplanationChanged' => 'Explanation changed',
      'AssigneeChanged' => 'Item assignee changed',
      'AdHocItemLabelChanged' => 'Ad hoc item label changed',
      'AdHocItemExplanationRequiredChanged' => 'Ad hoc item explanation requirement changed',
      'AdHocItemExplanationInputTypeChanged' => 'Ad hoc item explanation input type changed',
      'AdHocItemExplanationPicklistValuesChanged' => 'Ad hoc item explanation picklist values changed'
    };

  /**
   * Builds events for changes made by a checklist item update.
   * @param oldItemRecord snapshot before applying the request
   * @param newItemRecord item after applying the request
   * @return the changes eligible for audit, in display order
   */
  public static List<CKR_ChecklistAuditEvent__c> buildUpdateAuditEvents(
    CKR_ChecklistInstanceItem__c oldItemRecord,
    CKR_ChecklistInstanceItem__c newItemRecord
  ) {
    List<CKR_ChecklistAuditEvent__c> auditEvents =
      new List<CKR_ChecklistAuditEvent__c>();
    if (oldItemRecord == null || newItemRecord == null) {
      return auditEvents;
    }

    addCoreItemEvents(oldItemRecord, newItemRecord, auditEvents);

    if (newItemRecord.CKR_SourceType__c == 'AdHoc') {
      addAdHocMetadataEvents(oldItemRecord, newItemRecord, auditEvents);
    }

    attachItemContext(auditEvents, newItemRecord);
    return auditEvents;
  }

  private static void addCoreItemEvents(
    CKR_ChecklistInstanceItem__c oldItemRecord,
    CKR_ChecklistInstanceItem__c newItemRecord,
    List<CKR_ChecklistAuditEvent__c> auditEvents
  ) {
    if (oldItemRecord.CKR_Completed__c != newItemRecord.CKR_Completed__c) {
      auditEvents.add(
        buildAuditEvent(
          newItemRecord.CKR_Completed__c ? 'ItemCompleted' : 'ItemUncompleted',
          String.valueOf(oldItemRecord.CKR_Completed__c),
          String.valueOf(newItemRecord.CKR_Completed__c)
        )
      );
    }

    if (
      oldItemRecord.CKR_CheckboxValue__c != newItemRecord.CKR_CheckboxValue__c
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AnswerChanged',
          String.valueOf(oldItemRecord.CKR_CheckboxValue__c),
          String.valueOf(newItemRecord.CKR_CheckboxValue__c)
        )
      );
    }

    if (
      CKR_ChecklistItemText.textChanged(
        oldItemRecord.CKR_Explanation__c,
        newItemRecord.CKR_Explanation__c
      )
    ) {
      auditEvents.add(
        buildAuditEvent(
          'ExplanationChanged',
          oldItemRecord.CKR_Explanation__c,
          newItemRecord.CKR_Explanation__c
        )
      );
    }

    if (
      oldItemRecord.CKR_AssigneeUser__c != newItemRecord.CKR_AssigneeUser__c
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AssigneeChanged',
          String.valueOf(oldItemRecord.CKR_AssigneeUser__c),
          String.valueOf(newItemRecord.CKR_AssigneeUser__c)
        )
      );
    }
  }

  private static void attachItemContext(
    List<CKR_ChecklistAuditEvent__c> auditEvents,
    CKR_ChecklistInstanceItem__c newItemRecord
  ) {
    for (CKR_ChecklistAuditEvent__c event : auditEvents) {
      event.CKR_ChecklistInstance__c = newItemRecord.CKR_ChecklistInstance__c;
      event.CKR_ChecklistInstanceItem__c = newItemRecord.Id;
    }
  }

  private static void addAdHocMetadataEvents(
    CKR_ChecklistInstanceItem__c oldItemRecord,
    CKR_ChecklistInstanceItem__c newItemRecord,
    List<CKR_ChecklistAuditEvent__c> auditEvents
  ) {
    if (
      CKR_ChecklistItemText.textChanged(
        oldItemRecord.CKR_Label__c,
        newItemRecord.CKR_Label__c
      )
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AdHocItemLabelChanged',
          oldItemRecord.CKR_Label__c,
          newItemRecord.CKR_Label__c
        )
      );
    }

    if (
      oldItemRecord.CKR_ExplanationRequired__c
      != newItemRecord.CKR_ExplanationRequired__c
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AdHocItemExplanationRequiredChanged',
          String.valueOf(oldItemRecord.CKR_ExplanationRequired__c),
          String.valueOf(newItemRecord.CKR_ExplanationRequired__c)
        )
      );
    }

    if (
      CKR_ChecklistItemText.textChanged(
        oldItemRecord.CKR_ExplanationInputType__c,
        newItemRecord.CKR_ExplanationInputType__c
      )
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AdHocItemExplanationInputTypeChanged',
          oldItemRecord.CKR_ExplanationInputType__c,
          newItemRecord.CKR_ExplanationInputType__c
        )
      );
    }

    if (
      CKR_ChecklistItemText.textChanged(
        oldItemRecord.CKR_ExplanationPicklistValues__c,
        newItemRecord.CKR_ExplanationPicklistValues__c
      )
    ) {
      auditEvents.add(
        buildAuditEvent(
          'AdHocItemExplanationPicklistValuesChanged',
          oldItemRecord.CKR_ExplanationPicklistValues__c,
          newItemRecord.CKR_ExplanationPicklistValues__c
        )
      );
    }
  }

  private static CKR_ChecklistAuditEvent__c buildAuditEvent(
    String eventType,
    String oldValue,
    String newValue
  ) {
    return new CKR_ChecklistAuditEvent__c(
      CKR_EventType__c = eventType,
      CKR_OldValue__c = oldValue,
      CKR_NewValue__c = newValue,
      CKR_Details__c = DETAILS_BY_TYPE.get(eventType)
    );
  }
}
