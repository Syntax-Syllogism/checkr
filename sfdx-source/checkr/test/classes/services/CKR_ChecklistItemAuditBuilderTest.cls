// Pure in-memory unit tests exercise audit event building without database access.
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class CKR_ChecklistItemAuditBuilderTest {
  @IsTest
  static void buildUpdateAuditEvents_emitsAdHocMetadataEventsForChangedFields() {
    CKR_ChecklistInstanceItem__c oldItem = item('AdHoc');
    oldItem.CKR_Label__c = 'Old label';
    oldItem.CKR_ExplanationRequired__c = false;
    oldItem.CKR_ExplanationInputType__c = 'Text';
    oldItem.CKR_ExplanationPicklistValues__c = null;
    CKR_ChecklistInstanceItem__c newItem = item('AdHoc');
    newItem.CKR_Label__c = 'New label';
    newItem.CKR_ExplanationRequired__c = true;
    newItem.CKR_ExplanationInputType__c = 'Picklist';
    newItem.CKR_ExplanationPicklistValues__c = 'Yes\nNo';

    List<CKR_ChecklistAuditEvent__c> events =
      CKR_ChecklistItemAuditBuilder.buildUpdateAuditEvents(oldItem, newItem);

    System.Assert.areEqual(
        4,
        events.size(),
        'Each changed ad hoc metadata field should emit one event.'
      );
    Map<String, CKR_ChecklistAuditEvent__c> eventsByType =
      new Map<String, CKR_ChecklistAuditEvent__c>();
    for (CKR_ChecklistAuditEvent__c event : events) {
      eventsByType.put(event.CKR_EventType__c, event);
      System.Assert.areEqual(
          newItem.CKR_ChecklistInstance__c,
          event.CKR_ChecklistInstance__c,
          'Metadata events should attach to the checklist instance.'
        );
      System.Assert.areEqual(
          newItem.Id,
          event.CKR_ChecklistInstanceItem__c,
          'Metadata events should attach to the edited item.'
        );
    }
    System.Assert.areEqual(
        'Old label',
        eventsByType.get('AdHocItemLabelChanged').CKR_OldValue__c,
        'The label event should capture the old label.'
      );
    System.Assert.areEqual(
        'New label',
        eventsByType.get('AdHocItemLabelChanged').CKR_NewValue__c,
        'The label event should capture the new label.'
      );
    System.Assert.areEqual(
        'false',
        eventsByType.get('AdHocItemExplanationRequiredChanged').CKR_OldValue__c,
        'The requirement event should capture the old flag.'
      );
    System.Assert.areEqual(
        'true',
        eventsByType.get('AdHocItemExplanationRequiredChanged').CKR_NewValue__c,
        'The requirement event should capture the new flag.'
      );
    System.Assert.areEqual(
        'Text',
        eventsByType.get('AdHocItemExplanationInputTypeChanged')
          .CKR_OldValue__c,
        'The input type event should capture the old type.'
      );
    System.Assert.areEqual(
        'Picklist',
        eventsByType.get('AdHocItemExplanationInputTypeChanged')
          .CKR_NewValue__c,
        'The input type event should capture the new type.'
      );
    System.Assert.isNull(
        eventsByType.get('AdHocItemExplanationPicklistValuesChanged')
          .CKR_OldValue__c,
        'The picklist event should capture the missing old values.'
      );
    System.Assert.areEqual(
        'Yes\nNo',
        eventsByType.get('AdHocItemExplanationPicklistValuesChanged')
          .CKR_NewValue__c,
        'The picklist event should capture the new values.'
      );
  }

  @IsTest
  static void buildUpdateAuditEvents_ignoresUnchangedAdHocAndTemplateMetadata() {
    CKR_ChecklistInstanceItem__c adHocOld = item('AdHoc');
    CKR_ChecklistInstanceItem__c adHocNew = item('AdHoc');
    List<CKR_ChecklistAuditEvent__c> unchangedAdHoc =
      CKR_ChecklistItemAuditBuilder.buildUpdateAuditEvents(adHocOld, adHocNew);
    System.Assert.areEqual(
        0,
        unchangedAdHoc.size(),
        'Unchanged ad hoc metadata should not emit audit events.'
      );

    CKR_ChecklistInstanceItem__c templateOld = item('Template');
    templateOld.CKR_Label__c = 'Old template label';
    templateOld.CKR_ExplanationRequired__c = false;
    templateOld.CKR_ExplanationInputType__c = 'Text';
    CKR_ChecklistInstanceItem__c templateNew = item('Template');
    templateNew.CKR_Label__c = 'Changed template label';
    templateNew.CKR_ExplanationRequired__c = true;
    templateNew.CKR_ExplanationInputType__c = 'Picklist';
    templateNew.CKR_ExplanationPicklistValues__c = 'Yes\nNo';
    List<CKR_ChecklistAuditEvent__c> templateEvents =
      CKR_ChecklistItemAuditBuilder.buildUpdateAuditEvents(
        templateOld,
        templateNew
      );
    System.Assert.areEqual(
        0,
        templateEvents.size(),
        'Template metadata edits should not emit ad hoc metadata events.'
      );
  }

  private static CKR_ChecklistInstanceItem__c item(String sourceType) {
    return new CKR_ChecklistInstanceItem__c(
      Id = CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 1),
      CKR_ChecklistInstance__c =
        CKR_TestRecords.fakeId(CKR_ChecklistInstance__c.SObjectType, 1),
      CKR_SourceType__c = sourceType,
      CKR_Label__c = 'Label',
      CKR_ExplanationRequired__c = false,
      CKR_ExplanationInputType__c = 'Text',
      CKR_ExplanationPicklistValues__c = null,
      CKR_CheckboxValue__c = false,
      CKR_Explanation__c = null,
      CKR_Completed__c = false,
      CKR_AssigneeUser__c = null
    );
  }
}
