// In-memory unit tests exercise logic and stubbed dependencies without database access.
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class CKR_ChecklistViewerControllerTest {
  private static CKR_Mocks.MethodRecorder systemDml;
  private static final Id INSTANCE_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstance__c.SObjectType, 1);
  private static final Id ITEM_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 1);
  private static final Id ASSIGNEE_ID =
    CKR_TestRecords.fakeId(User.SObjectType, 1);
  private static final String ITEM_LAST_MODIFIED = '2026-01-01T12:00:00.000Z';

  @IsTest
  static void getRecordChecklists_mapsInstancesItemsAndPermissions() {
    CKR_Mocks.MethodRecorder viewer =
      new CKR_Mocks.MethodRecorder()
        .when(
          'selectInstancesByParentRecordId',
          new List<CKR_ChecklistInstance__c>{ viewerInstance() }
        )
        .when(
          'selectItemsByChecklistInstanceIds',
          new List<CKR_ChecklistInstanceItem__c>{ viewerItem() }
        );
    CKR_Mocks.MethodRecorder permissions = allowingPermissions();
    CKR_Mocks.MethodRecorder itemService =
      new CKR_Mocks.MethodRecorder().when('canDeleteItems', true);
    install(CKR_IChecklistViewerSelector.class, viewer);
    install(CKR_IChecklistPermissionService.class, permissions);
    install(CKR_IChecklistItemService.class, itemService);

    try {
      Id parentRecordId = CKR_TestRecords.fakeId(Account.SObjectType, 1);
      Integer queriesBefore = Limits.getQueries();
      Integer dmlBefore = Limits.getDmlStatements();

      CKR_ChecklistViewerController.ChecklistViewerResponse response =
        CKR_ChecklistViewerController.getRecordChecklists(parentRecordId);

      System.Assert.areEqual(
          queriesBefore,
          Limits.getQueries(),
          'The stubbed selector should keep the unit test off the database.'
        );
      System.Assert.areEqual(
          dmlBefore,
          Limits.getDmlStatements(),
          'Reading checklists should not perform DML.'
        );
      assertViewerSummary(viewer, response, parentRecordId);
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  private static void assertViewerSummary(
    CKR_Mocks.MethodRecorder viewer,
    CKR_ChecklistViewerController.ChecklistViewerResponse response,
    Id parentRecordId
  ) {
    System.Assert.areEqual(
        String.valueOf(parentRecordId),
        (String) viewer.lastArguments('selectInstancesByParentRecordId')[0],
        'The selector should be asked for the requested parent record.'
      );
    System.Assert.areEqual(
        1,
        response.checklists.size(),
        'The stub selector should return one visible checklist.'
      );
    CKR_ChecklistViewerController.ChecklistSummary summary =
      response.checklists[0];
    System.Assert.areEqual(
        String.valueOf(INSTANCE_ID),
        summary.checklistInstanceId,
        'Checklist summaries should carry the instance id.'
      );
    System.Assert.areEqual(
        'Account Launch',
        summary.name,
        'Checklist names should prefer the template relationship name.'
      );
    System.Assert.isTrue(
        summary.isOverdue,
        'Checklist summaries should carry the overdue flag.'
      );
    System.Assert.isTrue(
        summary.canEditItems,
        'Allowed permission responses should mark checklist items editable.'
      );
    System.Assert.isNull(
        summary.permissionMessage,
        'Editable checklists should not carry a permission warning.'
      );
    System.Assert.areEqual(
        1,
        summary.items.size(),
        'Checklist items should attach to their parent checklist summary.'
      );
    CKR_ChecklistViewerController.ChecklistItemSummary item = summary.items[0];
    System.Assert.areEqual(
        String.valueOf(ITEM_ID),
        item.checklistItemId,
        'Viewer items should carry the checklist item id.'
      );
    System.Assert.areEqual(
        'Confirm billing contact',
        item.label,
        'Item labels should map from the selector result.'
      );
    System.Assert.isTrue(
        item.required,
        'Viewer items should carry the required flag.'
      );
    System.Assert.isFalse(
        item.completed,
        'Viewer items should carry the completed flag.'
      );
    System.Assert.isFalse(
        item.checkboxValue,
        'Viewer items should carry the checkbox value.'
      );
    System.Assert.areEqual(
        'Initial note',
        item.explanation,
        'Viewer items should carry the explanation.'
      );
    System.Assert.areEqual(
        'Picklist',
        item.explanationInputType,
        'Viewer items should normalize their explanation input type.'
      );
    System.Assert.areEqual(
        'Yes;No',
        item.explanationPicklistValues,
        'Viewer items should carry picklist explanation values.'
      );
    System.Assert.areEqual(
        String.valueOf(ASSIGNEE_ID),
        item.assigneeUserId,
        'Viewer items should carry the assignee user id.'
      );
    System.Assert.isTrue(
        item.canEdit,
        'Editable checklists should mark their items editable.'
      );
    System.Assert.isFalse(
        item.canDelete,
        'Template items should not be deletable through the viewer.'
      );
    System.Assert.isFalse(
        item.isAdHoc,
        'Template items should not be marked as ad hoc.'
      );
    System.Assert.isTrue(
        item.explanationRequired,
        'Viewer items should carry the explanation required flag.'
      );
    System.Assert.areEqual(
        ITEM_LAST_MODIFIED,
        item.lastModifiedDate,
        'Viewer items should carry their modification timestamp for stale-save checks.'
      );
    assertRemovedViewerFields(response);
  }

  private static void assertRemovedViewerFields(
    CKR_ChecklistViewerController.ChecklistViewerResponse response
  ) {
    String serialized = JSON.serialize(response);
    for (String removedField : new List<String>{
      'recordId',
      'ownerName',
      'isComplete',
      'percentComplete',
      'dueDate',
      'assigneeName'
    }) {
      System.Assert.isFalse(
          serialized.contains('"' + removedField + '"'),
          'Viewer responses should not expose removed field '
          + removedField
          + '.'
        );
    }
  }

  @IsTest
  static void itemTextAndTimestampHelpers_preserveComparisonAndFormatting() {
    CKR_ChecklistInstanceItem__c item = viewerItem();
    System.Assert.isTrue(
        CKR_ChecklistItemText.textChanged(null, 'new'),
        'Adding text should count as a change.'
      );
    System.Assert.isFalse(
        CKR_ChecklistItemText.textChanged(null, null),
        'Missing text on both sides should not count as a change.'
      );
    System.Assert.isFalse(
        CKR_ChecklistItemText.textChanged('same', 'same'),
        'Equal text should not count as a change.'
      );
    System.Assert.isTrue(
        CKR_ChecklistItemText.textChanged('lower', 'Lower'),
        'Text comparison should remain case-sensitive.'
      );
    System.Assert.areEqual(
        'Picklist',
        CKR_ChecklistItemText.normalizeExplanationInputType('Picklist'),
        'Picklist explanation types should be preserved.'
      );
    System.Assert.areEqual(
        'Text',
        CKR_ChecklistItemText.normalizeExplanationInputType(null),
        'Missing explanation types should normalize to Text.'
      );
    System.Assert.areEqual(
        'Text',
        CKR_ChecklistItemText.normalizeExplanationInputType('Unknown'),
        'Unknown explanation types should normalize to Text.'
      );
    System.Assert.isNull(
        CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(null),
        'Missing modification times should stay null.'
      );
    System.Assert.areEqual(
        ITEM_LAST_MODIFIED,
        CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
          item.LastModifiedDate
        ),
        'Modification times should format as GMT ISO-8601 with milliseconds.'
      );
    CKR_ChecklistViewerItemTimestamp.validateLastModifiedDate(
      item,
      ITEM_LAST_MODIFIED
    );
    Boolean rejected = false;
    try {
      CKR_ChecklistViewerItemTimestamp.validateLastModifiedDate(item, 'stale');
    } catch (AuraHandledException expected) {
      rejected =
        expected.getMessage().contains('Refresh the page and try again');
    }
    System.Assert.isTrue(
        rejected,
        'Mismatched modification times should prompt for a refresh.'
      );
  }

  @IsTest
  static void getRecordChecklists_checksDeletePermissionOnceForAllAdHocItems() {
    Id adHocAId =
      CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 2);
    Id adHocBId =
      CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 3);
    CKR_Mocks.MethodRecorder viewer =
      new CKR_Mocks.MethodRecorder()
        .when(
          'selectInstancesByParentRecordId',
          new List<CKR_ChecklistInstance__c>{ viewerInstance() }
        )
        .when(
          'selectItemsByChecklistInstanceIds',
          new List<CKR_ChecklistInstanceItem__c>{
            viewerItem(),
            viewerItemAt(adHocAId, 'AdHoc', 'Ad hoc A'),
            viewerItemAt(adHocBId, 'AdHoc', 'Ad hoc B')
          }
        );
    CKR_Mocks.MethodRecorder itemService =
      new CKR_Mocks.MethodRecorder().when('canDeleteItems', true);
    install(CKR_IChecklistViewerSelector.class, viewer);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
    install(CKR_IChecklistItemService.class, itemService);

    try {
      CKR_ChecklistViewerController.ChecklistViewerResponse response =
        CKR_ChecklistViewerController.getRecordChecklists(
          CKR_TestRecords.fakeId(Account.SObjectType, 1)
        );

      System.Assert.areEqual(
          1,
          itemService.callCount('canDeleteItems'),
          'Delete permission should be checked once per viewer response.'
        );
      List<CKR_ChecklistViewerController.ChecklistItemSummary> items =
        response.checklists[0].items;
      System.Assert.isFalse(
          items[0].canDelete,
          'Template items should never be deletable from the viewer.'
        );
      System.Assert.isTrue(
          items[1].canDelete,
          'Ad hoc items should be deletable when the permission check allows it.'
        );
      System.Assert.isTrue(
          items[2].canDelete,
          'Every ad hoc item should receive the shared delete permission result.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void getRecordChecklists_hidesDeleteWhenPermissionIsDenied() {
    Id adHocId =
      CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 2);
    CKR_Mocks.MethodRecorder viewer =
      new CKR_Mocks.MethodRecorder()
        .when(
          'selectInstancesByParentRecordId',
          new List<CKR_ChecklistInstance__c>{ viewerInstance() }
        )
        .when(
          'selectItemsByChecklistInstanceIds',
          new List<CKR_ChecklistInstanceItem__c>{
            viewerItemAt(adHocId, 'AdHoc', 'Ad hoc A')
          }
        );
    CKR_Mocks.MethodRecorder itemService =
      new CKR_Mocks.MethodRecorder().when('canDeleteItems', false);
    install(CKR_IChecklistViewerSelector.class, viewer);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
    install(CKR_IChecklistItemService.class, itemService);

    try {
      CKR_ChecklistViewerController.ChecklistViewerResponse response =
        CKR_ChecklistViewerController.getRecordChecklists(
          CKR_TestRecords.fakeId(Account.SObjectType, 1)
        );

      System.Assert.areEqual(
          1,
          itemService.callCount('canDeleteItems'),
          'Delete permission should be checked once per viewer response.'
        );
      System.Assert.isFalse(
          response.checklists[0].items[0].canDelete,
          'Ad hoc items should not be deletable without the maintenance permission.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void getRecordChecklists_returnsEmptyForNullRecordId() {
    CKR_ChecklistViewerController.ChecklistViewerResponse response =
      CKR_ChecklistViewerController.getRecordChecklists(null);

    System.Assert.areEqual(
        0,
        response.checklists.size(),
        'Null record requests should not query or return checklists.'
      );
  }

  @IsTest
  static void updateChecklistItem_requiresCheckboxAndExplanationForCompletion() {
    updateAdHocMetadataAndReopenCompletedItem();
    updateAdHocMetadataRejectsBlankLabelWithoutWriting();
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
    installMutation(mutationItem(), dml, audit);
    Id assigneeId = CKR_TestRecords.fakeId(User.SObjectType, 1);

    try {
      CKR_ChecklistItemUpdateRequest actionRequest =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest.checklistItemId = ITEM_ID;
      actionRequest.lastModifiedDate = ITEM_LAST_MODIFIED;
      actionRequest.checkboxValue = true;
      actionRequest.explanation = '';
      actionRequest.explanationRequired = false;
      actionRequest.assigneeUserId = assigneeId;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest);

      System.Assert.areEqual(
          CKR_DmlMode.ALL_OR_NONE,
          dml.argumentsAt('doUpdate', 0)[1],
          'Item updates should be all-or-none.'
        );
      System.Assert.isTrue(
          dml.callCount('doUpdate') >= 1,
          'Completing an item should update the item.'
        );
      System.Assert.areEqual(
          2,
          systemDml.callCount('doUpdate'),
          'Completion state and the derived instance rollup should be written in system mode.'
        );
      CKR_ChecklistInstanceItem__c updated =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) dml.argumentsAt('doUpdate', 0)[0]
        )[0];
      CKR_ChecklistInstanceItem__c completion =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) systemDml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.isTrue(
          completion.CKR_Completed__c,
          'Checkbox items with no required explanation should be complete when checked.'
        );
      System.Assert.areEqual(
          assigneeId,
          updated.CKR_AssigneeUser__c,
          'Viewer updates should persist the item assignee user.'
        );
      System.Assert.isTrue(
          auditEventTypes(audit).contains('ItemCompleted'),
          'Completing the item should create an ItemCompleted audit event.'
        );
      System.Assert.isTrue(
          auditEventTypes(audit).contains('AssigneeChanged'),
          'Changing the item assignee should create an AssigneeChanged audit event.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistItem_storesPicklistExplanationAsExplanation() {
    CKR_ChecklistInstanceItem__c item = mutationItem();
    item.CKR_ExplanationInputType__c = 'Picklist';
    item.CKR_ExplanationRequired__c = true;
    item.CKR_ExplanationPicklistValues__c = 'Approved\nRejected';
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    installMutation(item, dml, new CKR_Mocks.MethodRecorder());

    try {
      CKR_ChecklistItemUpdateRequest actionRequest2 =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest2.checklistItemId = ITEM_ID;
      actionRequest2.lastModifiedDate = ITEM_LAST_MODIFIED;
      actionRequest2.checkboxValue = true;
      actionRequest2.explanation = 'Approved';
      actionRequest2.explanationRequired = false;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest2);

      System.Assert.isTrue(
          dml.callCount('doUpdate') >= 1,
          'Completing an item should update the item, then roll up the parent.'
        );
      CKR_ChecklistInstanceItem__c updated =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) dml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.areEqual(
          'Approved',
          updated.CKR_Explanation__c,
          'Picklist explanation selections should store in Explanation.'
        );
      CKR_ChecklistInstanceItem__c completion =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) systemDml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.isTrue(
          completion.CKR_Completed__c,
          'Required explanation should be satisfied by the selected explanation value.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistItem_rejectsMissingItemId() {
    try {
      CKR_ChecklistItemUpdateRequest actionRequest3 =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest3.checkboxValue = true;
      actionRequest3.explanationRequired = false;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest3);
      System.Assert.fail('A missing item id should throw an Aura exception.');
    } catch (AuraHandledException ex) {
      System.Assert.isTrue(
          true,
          'The expected Aura exception was thrown for a missing item id.'
        );
    }
  }

  @IsTest
  static void updateChecklistItem_rejectsPermissionDeniedChecklist() {
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    installMutation(mutationItem(), dml, new CKR_Mocks.MethodRecorder());
    install(
      CKR_IChecklistPermissionService.class,
      new CKR_Mocks.MethodRecorder().when('canUpdateChecklistInstance', false)
    );

    try {
      CKR_ChecklistItemUpdateRequest actionRequest4 =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest4.checklistItemId = ITEM_ID;
      actionRequest4.lastModifiedDate = ITEM_LAST_MODIFIED;
      actionRequest4.checkboxValue = true;
      actionRequest4.explanationRequired = false;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest4);
      System.Assert.fail(
          'Permission-denied checklist updates should throw an Aura exception.'
        );
    } catch (AuraHandledException ex) {
      System.Assert.areEqual(
          0,
          dml.callCount('doUpdate'),
          'Permission-denied updates should not write.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void addAdHocItem_insertsOptionalItemAndAuditEvent() {
    CKR_Mocks.MethodRecorder dml =
      new CKR_Mocks.MethodRecorder().assignsIds('doInsert');
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
    installMutation(mutationItem(), dml, audit);

    try {
      CKR_AdHocItemRequest actionRequest5 = new CKR_AdHocItemRequest();
      actionRequest5.checklistInstanceId = INSTANCE_ID;
      actionRequest5.label = '  Follow up with buyer  ';
      actionRequest5.explanationInputType = 'Picklist';
      actionRequest5.explanationPicklistValues = 'Needed\nBlocked';
      actionRequest5.explanationRequired = true;
      actionRequest5.assigneeUserId =
        CKR_TestRecords.fakeId(User.SObjectType, 2);
      CKR_ChecklistViewerController.addAdHocItem(actionRequest5);

      System.Assert.areEqual(
          CKR_DmlMode.ALL_OR_NONE,
          dml.lastArguments('doInsert')[1],
          'Ad hoc inserts should be all-or-none.'
        );
      CKR_ChecklistInstanceItem__c inserted =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) dml.lastArguments('doInsert')[0]
        )[0];
      System.Assert.areEqual(
          'Follow up with buyer',
          inserted.CKR_Label__c,
          'Ad hoc item labels should be trimmed before insert.'
        );
      System.Assert.areEqual(
          'AdHoc',
          inserted.CKR_SourceType__c,
          'Inline-created items should be marked as ad hoc.'
        );
      System.Assert.isFalse(
          inserted.CKR_Required__c,
          'Ad hoc items should always be optional.'
        );
      System.Assert.areEqual(
          'Needed\nBlocked',
          inserted.CKR_ExplanationPicklistValues__c,
          'Picklist explanation options should be preserved for ad hoc items.'
        );
      System.Assert.isTrue(
          auditEventTypes(audit).contains('AdHocItemAdded'),
          'Adding an ad hoc item should create an audit event.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void addAdHocItem_rejectsBlankLabel() {
    try {
      CKR_AdHocItemRequest actionRequest6 = new CKR_AdHocItemRequest();
      actionRequest6.checklistInstanceId = INSTANCE_ID;
      actionRequest6.label = ' ';
      actionRequest6.explanationInputType = 'Text';
      actionRequest6.explanationRequired = false;
      CKR_ChecklistViewerController.addAdHocItem(actionRequest6);
      System.Assert.fail('Blank ad hoc labels should throw an Aura exception.');
    } catch (AuraHandledException ex) {
      System.Assert.isTrue(
          true,
          'The expected Aura exception was thrown for a blank ad hoc label.'
        );
    }
  }

  @IsTest
  static void removeAdHocItem_deletesOnlyAdHocItemsAndAudits() {
    CKR_ChecklistInstanceItem__c item = mutationItem();
    item.CKR_SourceType__c = 'AdHoc';
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
    installMutation(item, dml, audit);

    installMaintenancePermission();

    try {
      CKR_ChecklistViewerController.removeAdHocItem(ITEM_ID);

      System.Assert.areEqual(
          CKR_DmlMode.ALL_OR_NONE,
          dml.lastArguments('doDelete')[1],
          'Ad hoc deletes should be all-or-none.'
        );
      System.Assert.areEqual(
          ITEM_ID,
          ((List<SObject>) dml.lastArguments('doDelete')[0])[0].Id,
          'Removing an ad hoc item should delete the selected item.'
        );
      System.Assert.isTrue(
          auditEventTypes(audit).contains('AdHocItemRemoved'),
          'Removing an ad hoc item should create an audit event.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void removeAdHocItem_rejectsTemplateItems() {
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    installMutation(mutationItem(), dml, new CKR_Mocks.MethodRecorder());

    installMaintenancePermission();

    try {
      CKR_ChecklistViewerController.removeAdHocItem(ITEM_ID);
      System.Assert.fail('Template items should not be removable as ad hoc.');
    } catch (AuraHandledException ex) {
      System.Assert.areEqual(
          0,
          dml.callCount('doDelete'),
          'Template items should never be deleted.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  private static void installMaintenancePermission() {
    install(
      CKR_IParentAccessGateway.class,
      new CKR_Mocks.MethodRecorder().when('hasCustomPermission', true)
    );
  }

  @IsTest
  static void updateAdHocMetadataAndReopenCompletedItem() {
    CKR_ChecklistInstanceItem__c item = mutationItem();
    item.CKR_SourceType__c = 'AdHoc';
    item.CKR_Completed__c = true;
    item.CKR_CheckboxValue__c = true;
    item.CKR_Explanation__c = 'Previously approved';
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
    installMutation(item, dml, audit);
    try {
      CKR_ChecklistItemUpdateRequest actionRequest7 =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest7.checklistItemId = ITEM_ID;
      actionRequest7.lastModifiedDate = ITEM_LAST_MODIFIED;
      actionRequest7.checkboxValue = false;
      actionRequest7.explanation = 'No';
      actionRequest7.assigneeUserId =
        CKR_TestRecords.fakeId(User.SObjectType, 7);
      actionRequest7.label = '  Reopened step  ';
      actionRequest7.explanationInputType = 'Picklist';
      actionRequest7.explanationPicklistValues = 'Yes\nNo';
      actionRequest7.explanationRequired = true;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest7);
      CKR_ChecklistInstanceItem__c changed =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) dml.lastArguments('doUpdate')[0]
        )[0];
      System.Assert.areEqual('Reopened step', changed.CKR_Label__c);
      System.Assert.areEqual('No', changed.CKR_Explanation__c);
      System.Assert.areEqual(
          actionRequest7.assigneeUserId,
          changed.CKR_AssigneeUser__c
        );
      System.Assert.areEqual('Picklist', changed.CKR_ExplanationInputType__c);
      System.Assert.areEqual(
          'Yes\nNo',
          changed.CKR_ExplanationPicklistValues__c
        );
      System.Assert.isTrue(changed.CKR_ExplanationRequired__c);
      CKR_ChecklistInstanceItem__c completion =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) systemDml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.isFalse(completion.CKR_Completed__c);
      System.Assert.isNull(completion.CKR_CompletedBy__c);
      System.Assert.isNull(completion.CKR_CompletedOn__c);
      System.Assert.areEqual(
          new Set<String>{
            'ItemUncompleted',
            'AnswerChanged',
            'ExplanationChanged',
            'AssigneeChanged',
            'AdHocItemLabelChanged',
            'AdHocItemExplanationRequiredChanged',
            'AdHocItemExplanationInputTypeChanged',
            'AdHocItemExplanationPicklistValuesChanged'
          },
          auditEventTypes(audit),
          'Reopening preserves the complete change history.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateAdHocMetadataRejectsBlankLabelWithoutWriting() {
    CKR_ChecklistInstanceItem__c item = mutationItem();
    item.CKR_SourceType__c = 'AdHoc';
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
    installMutation(item, dml, audit);
    try {
      CKR_ChecklistItemUpdateRequest actionRequest8 =
        new CKR_ChecklistItemUpdateRequest();
      actionRequest8.checklistItemId = ITEM_ID;
      actionRequest8.lastModifiedDate = ITEM_LAST_MODIFIED;
      actionRequest8.checkboxValue = false;
      actionRequest8.label = ' ';
      actionRequest8.explanationInputType = 'Text';
      actionRequest8.explanationRequired = false;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest8);
      System.Assert.fail('Blank labels must be rejected on edit.');
    } catch (AuraHandledException expected) {
      System.Assert.areEqual(0, dml.callCount('doUpdate'));
      System.Assert.areEqual(0, systemDml.callCount('doUpdate'));
      System.Assert.areEqual(0, audit.callCount('record'));
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  private static void install(Type port, CKR_Mocks.MethodRecorder recorder) {
    CKR_AppFactory.setMock(port, CKR_Mocks.stub(port, recorder));
  }

  private static void installMutation(
    CKR_ChecklistInstanceItem__c item,
    CKR_Mocks.MethodRecorder dml,
    CKR_Mocks.MethodRecorder audit
  ) {
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .when('selectChecklistItemById', item)
        .when('selectChecklistInstanceById', rollupInstance())
        .when('selectNextAdHocSortOrder', (Decimal) 1)
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 1)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    install(CKR_IChecklistMutationSelector.class, mutation);
    install(CKR_IDmlGateway.class, dml);
    systemDml = new CKR_Mocks.MethodRecorder();
    install(CKR_ISystemDmlGateway.class, systemDml);
    install(CKR_IChecklistAuditService.class, audit);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
  }

  private static CKR_Mocks.MethodRecorder allowingPermissions() {
    return new CKR_Mocks.MethodRecorder()
      .when('canUpdateChecklistInstance', true)
      .when(
        'canUpdateChecklistInstances',
        new Map<Id, Boolean>{ INSTANCE_ID => true }
      );
  }

  private static Set<String> auditEventTypes(CKR_Mocks.MethodRecorder audit) {
    Set<String> eventTypes = new Set<String>();
    for (List<Object> call : allCalls(audit, 'record')) {
      for (CKR_ChecklistAuditEvent__c auditEvent : (List<CKR_ChecklistAuditEvent__c>) call[0]) {
        eventTypes.add(auditEvent.CKR_EventType__c);
      }
    }
    return eventTypes;
  }

  private static List<List<Object>> allCalls(
    CKR_Mocks.MethodRecorder recorder,
    String methodName
  ) {
    List<List<Object>> calls = new List<List<Object>>();
    for (Integer i = 0; i < recorder.callCount(methodName); i++) {
      calls.add(recorder.argumentsAt(methodName, i));
    }
    return calls;
  }

  private static CKR_ChecklistInstance__c viewerInstance() {
    return (CKR_ChecklistInstance__c) CKR_TestRecords.build(
      CKR_ChecklistInstance__c.SObjectType,
      new Map<String, Object>{
        'Id' => INSTANCE_ID,
        'Name' => 'Fallback Name',
        'CKR_ChecklistTemplate__r.Name' => 'Account Launch',
        'CKR_Overdue__c' => true
      }
    );
  }

  private static CKR_ChecklistInstanceItem__c viewerItem() {
    return viewerItemAt(ITEM_ID, 'Template', 'Confirm billing contact');
  }

  private static CKR_ChecklistInstanceItem__c viewerItemAt(
    Id itemId,
    String sourceType,
    String label
  ) {
    return (CKR_ChecklistInstanceItem__c) CKR_TestRecords.build(
      CKR_ChecklistInstanceItem__c.SObjectType,
      new Map<String, Object>{
        'Id' => itemId,
        'CKR_ChecklistInstance__c' => INSTANCE_ID,
        'CKR_Label__c' => label,
        'CKR_SourceType__c' => sourceType,
        'CKR_Required__c' => true,
        'CKR_ExplanationRequired__c' => true,
        'CKR_ExplanationInputType__c' => 'Picklist',
        'CKR_ExplanationPicklistValues__c' => 'Yes;No',
        'CKR_Explanation__c' => 'Initial note',
        'CKR_AssigneeUser__c' => ASSIGNEE_ID,
        'CKR_CheckboxValue__c' => false,
        'CKR_Completed__c' => false,
        'LastModifiedDate' => Datetime.newInstanceGmt(2026, 1, 1, 12, 0, 0)
      }
    );
  }

  private static CKR_ChecklistInstance__c rollupInstance() {
    return new CKR_ChecklistInstance__c(
      Id = INSTANCE_ID,
      CKR_DueDate__c = Date.today().addDays(1)
    );
  }

  private static CKR_ChecklistInstanceItem__c mutationItem() {
    return (CKR_ChecklistInstanceItem__c) CKR_TestRecords.build(
      CKR_ChecklistInstanceItem__c.SObjectType,
      new Map<String, Object>{
        'Id' => ITEM_ID,
        'CKR_ChecklistInstance__c' => INSTANCE_ID,
        'CKR_ChecklistInstance__r.CKR_ParentRecordId__c' => String.valueOf(
          CKR_TestRecords.fakeId(Account.SObjectType, 1)
        ),
        'CKR_ChecklistInstance__r.CKR_ChecklistTemplateVersion__r.CKR_CompletionAccessMode__c' => 'ReadAccess',
        'CKR_SourceType__c' => 'Template',
        'CKR_Label__c' => 'Confirm billing contact',
        'CKR_Required__c' => true,
        'CKR_ExplanationRequired__c' => false,
        'CKR_ExplanationInputType__c' => 'Text',
        'CKR_CheckboxValue__c' => false,
        'CKR_Completed__c' => false,
        'LastModifiedDate' => Datetime.newInstanceGmt(2026, 1, 1, 12, 0, 0)
      }
    );
  }
}
