// In-memory unit tests exercise logic and stubbed dependencies without database access.
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class CKR_DefaultChecklistItemServiceTest {
  private static final Id INSTANCE_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstance__c.SObjectType, 1);
  private static final Id ITEM_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 1);
  private static final Id OTHER_ITEM_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstanceItem__c.SObjectType, 2);
  private static final Id OTHER_INSTANCE_ID =
    CKR_TestRecords.fakeId(CKR_ChecklistInstance__c.SObjectType, 2);
  private static final Datetime ITEM_LAST_MODIFIED =
    Datetime.newInstanceGmt(2026, 1, 1, 12, 0, 0);
  private static final String ITEM_LAST_MODIFIED_TEXT =
    '2026-01-01T12:00:00.000Z';

  @IsTest
  static void updateChecklistItem_appliesFieldsAuditsAndRollsUp() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    MutationMocks mocks = new MutationMocks();
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
    Id assigneeId = CKR_TestRecords.fakeId(User.SObjectType, 2);

    try {
      CKR_ChecklistItemUpdateRequest request =
        new CKR_ChecklistItemUpdateRequest();
      request.checklistItemId = ITEM_ID;
      request.lastModifiedDate = ITEM_LAST_MODIFIED_TEXT;
      request.checkboxValue = true;
      request.explanation = 'Signed off';
      request.assigneeUserId = assigneeId;

      new CKR_DefaultChecklistItemService().updateChecklistItem(request);

      System.Assert.isTrue(
          mocks.dml.callCount('doUpdate') >= 1,
          'Updating an item should write the editable fields in user mode.'
        );
      CKR_ChecklistInstanceItem__c updated =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) mocks.dml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.isTrue(
          updated.CKR_CheckboxValue__c,
          'The user-mode update should carry the checkbox value.'
        );
      System.Assert.areEqual(
          'Signed off',
          updated.CKR_Explanation__c,
          'The user-mode update should carry the explanation.'
        );
      System.Assert.areEqual(
          assigneeId,
          updated.CKR_AssigneeUser__c,
          'The user-mode update should carry the assignee.'
        );
      System.Assert.areEqual(
          2,
          mocks.systemDml.callCount('doUpdate'),
          'Completion state and the derived rollup should use system mode.'
        );
      CKR_ChecklistInstanceItem__c completion =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) mocks.systemDml.argumentsAt('doUpdate', 0)[0]
        )[0];
      System.Assert.isTrue(
          completion.CKR_Completed__c,
          'Completing the item should write the completion state.'
        );
      CKR_ChecklistInstance__c rollup =
        (CKR_ChecklistInstance__c) (
          (List<SObject>) mocks.systemDml.argumentsAt('doUpdate', 1)[0]
        )[0];
      System.Assert.isTrue(
          rollup.CKR_IsComplete__c,
          'The rollup should complete the checklist when required items are done.'
        );
      Set<String> eventTypes = auditEventTypes(mocks.audit);
      System.Assert.isTrue(
          eventTypes.contains('ItemCompleted'),
          'Completion should be audited.'
        );
      System.Assert.isTrue(
          eventTypes.contains('AnswerChanged'),
          'Checkbox changes should be audited.'
        );
      System.Assert.isTrue(
          eventTypes.contains('ExplanationChanged'),
          'Explanation changes should be audited.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistItem_rejectsStaleAndMissingTimestampsWithoutWriting() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    MutationMocks mocks = new MutationMocks();
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      List<String> rejectedTimestamps =
        new List<String>{ null, '', '2026-01-01T11:59:59.999Z' };
      for (String rejectedTimestamp : rejectedTimestamps) {
        CKR_ChecklistItemUpdateRequest request =
          new CKR_ChecklistItemUpdateRequest();
        request.checklistItemId = ITEM_ID;
        request.lastModifiedDate = rejectedTimestamp;
        request.checkboxValue = true;
        request.explanation = 'Stale';
        Boolean rejected = false;
        try {
          new CKR_DefaultChecklistItemService().updateChecklistItem(request);
        } catch (AuraHandledException failure) {
          rejected =
            failure.getMessage().contains('Refresh the page and try again');
        }
        System.Assert.isTrue(
            rejected,
            'A missing or stale timestamp should prompt for a refresh.'
          );
      }

      System.Assert.areEqual(
          0,
          mocks.dml.callCount('doUpdate'),
          'Rejected stale saves must not write user-mode changes.'
        );
      System.Assert.areEqual(
          0,
          mocks.systemDml.callCount('doUpdate'),
          'Rejected stale saves must not write completion or rollup state.'
        );
      System.Assert.areEqual(
          0,
          mocks.audit.callCount('record'),
          'Rejected stale saves must not write audit events.'
        );
      System.Assert.isFalse(
          item.CKR_CheckboxValue__c,
          'Rejected stale saves must not mutate the loaded item.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void twoClientStaleSaveIsRejectedAndRereadSucceeds() {
    Datetime clientATime = Datetime.newInstanceGmt(2026, 1, 1, 12, 0, 0);
    Datetime clientBTime = Datetime.newInstanceGmt(2026, 1, 1, 12, 1, 0);
    MutationMocks mocks = installTwoClientMocks(clientATime, clientBTime);
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();

    try {
      String clientATimestamp = currentFormattedTimestamp();
      System.Assert.areEqual(
          CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(clientATime),
          clientATimestamp,
          'Client A should read the stored modification timestamp.'
        );

      CKR_ChecklistItemUpdateRequest clientBSave =
        buildUpdateRequestFor(
          ITEM_ID,
          CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(clientBTime),
          'Saved by client B'
        );
      clientBSave.checkboxValue = false;
      service.updateChecklistItem(clientBSave);
      Integer dmlAfterB = mocks.dml.callCount('doUpdate');
      Integer systemDmlAfterB = mocks.systemDml.callCount('doUpdate');
      Integer auditAfterB = mocks.audit.callCount('record');
      System.Assert.isTrue(
          dmlAfterB >= 1,
          'Client B save should write the item.'
        );

      CKR_ChecklistItemUpdateRequest clientAStaleSave =
        buildUpdateRequestFor(
          ITEM_ID,
          clientATimestamp,
          'Stale client A answer'
        );
      clientAStaleSave.checkboxValue = true;
      Boolean staleRejected = false;
      try {
        service.updateChecklistItem(clientAStaleSave);
      } catch (AuraHandledException failure) {
        staleRejected =
          failure.getMessage().contains('Refresh the page and try again');
      }
      System.Assert.isTrue(
          staleRejected,
          'Client A\'s stale snapshot save should be rejected.'
        );
      System.Assert.areEqual(
          dmlAfterB,
          mocks.dml.callCount('doUpdate'),
          'A rejected stale save must not write item fields.'
        );
      System.Assert.areEqual(
          systemDmlAfterB,
          mocks.systemDml.callCount('doUpdate'),
          'A rejected stale save must not write completion or rollup state.'
        );
      System.Assert.areEqual(
          auditAfterB,
          mocks.audit.callCount('record'),
          'A rejected stale save must not write audit events.'
        );

      CKR_ChecklistItemUpdateRequest clientARetry =
        buildUpdateRequestFor(
          ITEM_ID,
          currentFormattedTimestamp(),
          'Client A final answer'
        );
      clientARetry.checkboxValue = true;
      service.updateChecklistItem(clientARetry);
      System.Assert.isTrue(
          mocks.dml.callCount('doUpdate') > dmlAfterB,
          'Client A should save after rereading the current timestamp.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void addAdHocItem_insertsOptionalItemAndAudits() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    MutationMocks mocks = new MutationMocks();
    mocks.dml = new CKR_Mocks.MethodRecorder().assignsIds('doInsert');
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      CKR_AdHocItemRequest request = new CKR_AdHocItemRequest();
      request.checklistInstanceId = INSTANCE_ID;
      request.label = '  Capture VAT certificate  ';
      request.explanationInputType = 'Picklist';
      request.explanationPicklistValues = 'Needed\nBlocked';
      request.explanationRequired = true;

      new CKR_DefaultChecklistItemService().addAdHocItem(request);

      System.Assert.areEqual(
          CKR_DmlMode.ALL_OR_NONE,
          mocks.dml.lastArguments('doInsert')[1],
          'Ad hoc inserts should be all-or-none.'
        );
      CKR_ChecklistInstanceItem__c inserted =
        (CKR_ChecklistInstanceItem__c) (
          (List<SObject>) mocks.dml.lastArguments('doInsert')[0]
        )[0];
      System.Assert.areEqual(
          'Capture VAT certificate',
          inserted.CKR_Label__c,
          'Ad hoc labels should be trimmed.'
        );
      System.Assert.areEqual(
          'AdHoc',
          inserted.CKR_SourceType__c,
          'Inline items should be marked as ad hoc.'
        );
      System.Assert.isFalse(
          inserted.CKR_Required__c,
          'Ad hoc items should always be optional.'
        );
      System.Assert.isTrue(
          auditEventTypes(mocks.audit).contains('AdHocItemAdded'),
          'Adding an ad hoc item should be audited.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistItem_setsEditorWriteFlagOnlyForMatchingItemDuringDml() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();
    FlagObservingRecorder dml = new FlagObservingRecorder();
    dml.service = service;
    dml.watchedMethod = 'doUpdate';
    dml.matchingId = ITEM_ID;
    dml.otherId = OTHER_ITEM_ID;
    dml.oppositeFlagId = INSTANCE_ID;
    MutationMocks mocks = new MutationMocks();
    mocks.dml = dml;
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      service.updateChecklistItem(
        buildUpdateRequestFor(ITEM_ID, ITEM_LAST_MODIFIED_TEXT, 'Signed off')
      );

      System.Assert.areEqual(
          new List<Boolean>{ true },
          dml.matchingFlags,
          'The editor flag should be true for the item being written.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false },
          dml.otherFlags,
          'The editor flag should be false for other items.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false },
          dml.oppositeFlags,
          'The ad hoc insert flag should stay false during an item update.'
        );
      assertEditorAndAdHocFlagsCleared();
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void writeFailures_clearWriteFlagsAfterFailedDml() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();
    MutationMocks updateMocks = new MutationMocks();
    updateMocks.dml =
      new CKR_Mocks.MethodRecorder().whenThrow(
        'doUpdate',
        new DmlException('Simulated write failure')
      );
    installMutation(item, updateMocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      Boolean updateFailed = false;
      try {
        service.updateChecklistItem(
          buildUpdateRequestFor(ITEM_ID, ITEM_LAST_MODIFIED_TEXT, 'Signed off')
        );
      } catch (DmlException expected) {
        updateFailed = true;
      }
      System.Assert.isTrue(
          updateFailed,
          'The simulated update failure should throw.'
        );
      assertEditorAndAdHocFlagsCleared();

      MutationMocks insertMocks = new MutationMocks();
      insertMocks.dml =
        new CKR_Mocks.MethodRecorder().whenThrow(
          'doInsert',
          new DmlException('Simulated insert failure')
        );
      installMutation(item, insertMocks);
      Boolean insertFailed = false;
      try {
        service.addAdHocItem(
          buildAdHocRequest(INSTANCE_ID, 'Capture VAT certificate')
        );
      } catch (DmlException expected) {
        insertFailed = true;
      }
      System.Assert.isTrue(
          insertFailed,
          'The simulated insert failure should throw.'
        );
      assertEditorAndAdHocFlagsCleared();
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void addAdHocItem_setsAdHocInsertFlagOnlyForMatchingInstanceDuringDml() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();
    FlagObservingRecorder dml = new FlagObservingRecorder();
    dml.service = service;
    dml.watchedMethod = 'doInsert';
    dml.matchingId = INSTANCE_ID;
    dml.otherId = OTHER_INSTANCE_ID;
    dml.oppositeFlagId = ITEM_ID;
    dml.assignsIds('doInsert');
    MutationMocks mocks = new MutationMocks();
    mocks.dml = dml;
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      service.addAdHocItem(
        buildAdHocRequest(INSTANCE_ID, 'Capture VAT certificate')
      );

      System.Assert.areEqual(
          new List<Boolean>{ true },
          dml.matchingFlags,
          'The ad hoc insert flag should be true for the target instance.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false },
          dml.otherFlags,
          'The ad hoc insert flag should be false for other instances.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false },
          dml.oppositeFlags,
          'The editor flag should stay false during an ad hoc insert.'
        );
      assertEditorAndAdHocFlagsCleared();
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistItem_nestedCallRestoresPreviousEditorWriteFlag() {
    CKR_ChecklistInstanceItem__c outerItem = itemFixture('Template');
    CKR_ChecklistInstanceItem__c nestedItem =
      itemFixtureWithId(OTHER_ITEM_ID, 'Template', ITEM_LAST_MODIFIED);
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();
    FlagObservingRecorder dml = new FlagObservingRecorder();
    dml.service = service;
    dml.watchedMethod = 'doUpdate';
    dml.matchingId = ITEM_ID;
    dml.otherId = OTHER_ITEM_ID;
    dml.oppositeFlagId = INSTANCE_ID;
    dml.expectsNested = true;
    dml.nestedUpdateRequest =
      buildUpdateRequestFor(
        OTHER_ITEM_ID,
        ITEM_LAST_MODIFIED_TEXT,
        'Nested save'
      );
    MutationMocks mocks = new MutationMocks();
    mocks.dml = dml;
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .whenSequence(
          'selectChecklistItemById',
          new List<Object>{ outerItem, nestedItem }
        )
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 1)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    installGateways(mutation, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      service.updateChecklistItem(
        buildUpdateRequestFor(ITEM_ID, ITEM_LAST_MODIFIED_TEXT, 'Outer save')
      );

      System.Assert.areEqual(
          new List<Boolean>{ true, false },
          dml.matchingFlags,
          'The outer and nested updates should each flag only their own item.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false, true },
          dml.otherFlags,
          'Each update should leave the other item unmarked.'
        );
      System.Assert.isTrue(
          dml.observedRestore,
          'The nested update should run while the outer DML is in progress.'
        );
      System.Assert.isTrue(
          dml.restoredMatchingFlag,
          'Returning from the nested update should restore the outer item flag.'
        );
      System.Assert.isFalse(
          dml.restoredOtherFlag,
          'The nested update should clear its own flag before returning.'
        );
      assertEditorAndAdHocFlagsCleared();
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void addAdHocItem_nestedCallRestoresPreviousAdHocParentFlag() {
    CKR_DefaultChecklistItemService service =
      new CKR_DefaultChecklistItemService();
    FlagObservingRecorder dml = new FlagObservingRecorder();
    dml.service = service;
    dml.watchedMethod = 'doInsert';
    dml.matchingId = INSTANCE_ID;
    dml.otherId = OTHER_INSTANCE_ID;
    dml.oppositeFlagId = ITEM_ID;
    dml.assignsIds('doInsert');
    dml.expectsNested = true;
    dml.nestedAdHocRequest =
      buildAdHocRequest(OTHER_INSTANCE_ID, 'Nested ad hoc item');
    MutationMocks mocks = new MutationMocks();
    mocks.dml = dml;
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .whenSequence(
          'selectChecklistInstanceById',
          new List<Object>{
            rollupInstance(),
            instanceFixture(OTHER_INSTANCE_ID)
          }
        )
        .whenSequence('selectNextAdHocSortOrder', new List<Object>{ 1, 2 })
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 1)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    installGateways(mutation, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());

    try {
      service.addAdHocItem(buildAdHocRequest(INSTANCE_ID, 'Outer ad hoc item'));

      System.Assert.areEqual(
          2,
          dml.callCount('doInsert'),
          'The outer and nested additions should both insert an item.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ true, false },
          dml.matchingFlags,
          'The outer and nested inserts should each flag only their own instance.'
        );
      System.Assert.areEqual(
          new List<Boolean>{ false, true },
          dml.otherFlags,
          'Each insert should leave the other instance unmarked.'
        );
      System.Assert.isTrue(
          dml.observedRestore,
          'The nested insert should run while the outer DML is in progress.'
        );
      System.Assert.isTrue(
          dml.restoredMatchingFlag,
          'Returning from the nested insert should restore the outer instance flag.'
        );
      System.Assert.isFalse(
          dml.restoredOtherFlag,
          'The nested insert should clear its own flag before returning.'
        );
      assertEditorAndAdHocFlagsCleared();
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void writeOperations_rejectPermissionDeniedChecklistWithoutWriting() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    MutationMocks updateMocks = new MutationMocks();
    installMutation(item, updateMocks);
    install(
      CKR_IChecklistPermissionService.class,
      new CKR_Mocks.MethodRecorder().when('canUpdateChecklistInstance', false)
    );

    try {
      Boolean updateDenied = false;
      try {
        new CKR_DefaultChecklistItemService().updateChecklistItem(
          buildUpdateRequestFor(
            ITEM_ID,
            ITEM_LAST_MODIFIED_TEXT,
            'Denied update'
          )
        );
      } catch (AuraHandledException failure) {
        updateDenied = true;
      }
      System.Assert.isTrue(
          updateDenied,
          'The service should enforce checklist permission before an update.'
        );
      System.Assert.areEqual(0, updateMocks.dml.callCount('doUpdate'));
      System.Assert.areEqual(0, updateMocks.systemDml.callCount('doUpdate'));
      System.Assert.areEqual(0, updateMocks.audit.callCount('record'));

      MutationMocks adHocMocks = new MutationMocks();
      installMutation(item, adHocMocks);
      Boolean adHocDenied = false;
      try {
        new CKR_DefaultChecklistItemService().addAdHocItem(
          buildAdHocRequest(INSTANCE_ID, 'Permission denied item')
        );
      } catch (AuraHandledException failure) {
        adHocDenied = true;
      }
      System.Assert.isTrue(
          adHocDenied,
          'The service should enforce checklist permission before an ad hoc insert.'
        );
      System.Assert.areEqual(0, adHocMocks.dml.callCount('doInsert'));
      System.Assert.areEqual(0, adHocMocks.audit.callCount('record'));

      MutationMocks removeMocks = new MutationMocks();
      installMutation(itemFixture('AdHoc'), removeMocks);
      install(
        CKR_IParentAccessGateway.class,
        new CKR_Mocks.MethodRecorder().when('hasCustomPermission', true)
      );
      Boolean removeDenied = false;
      try {
        new CKR_DefaultChecklistItemService().removeAdHocItem(ITEM_ID);
      } catch (AuraHandledException failure) {
        removeDenied = true;
      }
      System.Assert.isTrue(
          removeDenied,
          'The service should enforce checklist permission before an ad hoc delete.'
        );
      System.Assert.areEqual(0, removeMocks.dml.callCount('doDelete'));
      System.Assert.areEqual(0, removeMocks.audit.callCount('record'));
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void removeAdHocItem_auditsLabelFinalAnswerAndOriginalId() {
    CKR_ChecklistInstanceItem__c item = itemFixture('AdHoc');
    item.CKR_Label__c = 'Capture VAT certificate';
    item.CKR_CheckboxValue__c = true;
    item.CKR_Explanation__c = 'Certificate received';
    MutationMocks mocks = new MutationMocks();
    installMutation(item, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
    install(
      CKR_IParentAccessGateway.class,
      new CKR_Mocks.MethodRecorder().when('hasCustomPermission', true)
    );

    try {
      new CKR_DefaultChecklistItemService().removeAdHocItem(ITEM_ID);

      System.Assert.areEqual(
          ITEM_ID,
          ((List<SObject>) mocks.dml.lastArguments('doDelete')[0])[0].Id,
          'Removing an ad hoc item should delete the selected item.'
        );
      List<CKR_ChecklistAuditEvent__c> events =
        (List<CKR_ChecklistAuditEvent__c>) mocks.audit.lastArguments(
          'record'
        )[0];
      System.Assert.areEqual(
          1,
          events.size(),
          'Removing an ad hoc item should write one removal event.'
        );
      CKR_ChecklistAuditEvent__c removal = events[0];
      System.Assert.areEqual(
          'AdHocItemRemoved',
          removal.CKR_EventType__c,
          'The removal event should keep its event type.'
        );
      System.Assert.areEqual(
          'Capture VAT certificate',
          removal.CKR_OldValue__c,
          'The removal event should retain the removed item label.'
        );
      System.Assert.areEqual(
          'Checked: true; Explanation: Certificate received',
          removal.CKR_NewValue__c,
          'The removal event should retain the final answer.'
        );
      System.Assert.isTrue(
          removal.CKR_Details__c.contains('Item Id: ' + ITEM_ID),
          'The removal event details should retain the original item Id.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  @IsTest
  static void updateChecklistInstanceRollup_writesDerivedProgress() {
    CKR_ChecklistInstanceItem__c item = itemFixture('Template');
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .when('selectChecklistItemById', item)
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 2)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder systemDml = new CKR_Mocks.MethodRecorder();
    install(CKR_IChecklistMutationSelector.class, mutation);
    install(CKR_IDmlGateway.class, dml);
    install(CKR_ISystemDmlGateway.class, systemDml);

    try {
      new CKR_DefaultChecklistItemService().updateChecklistInstanceRollup(
        INSTANCE_ID
      );

      CKR_ChecklistInstance__c rollup =
        (CKR_ChecklistInstance__c) (
          (List<SObject>) systemDml.lastArguments('doUpdate')[0]
        )[0];
      System.Assert.areEqual(
          2,
          rollup.CKR_RequiredItemCount__c,
          'The rollup should store the required item count.'
        );
      System.Assert.areEqual(
          1,
          rollup.CKR_CompletedRequiredItemCount__c,
          'The rollup should store the completed required item count.'
        );
      System.Assert.isFalse(
          rollup.CKR_IsComplete__c,
          'A partially completed checklist should stay incomplete.'
        );
      System.Assert.areEqual(
          50.00,
          rollup.CKR_PercentComplete__c,
          'The rollup should store the derived percent complete.'
        );
      System.Assert.areEqual(
          CKR_DmlMode.ALL_OR_NONE,
          systemDml.lastArguments('doUpdate')[1],
          'The rollup update should be all-or-none.'
        );
      System.Assert.areEqual(
          0,
          dml.callCount('doUpdate'),
          'The derived rollup must not use the user-mode gateway.'
        );
    } finally {
      CKR_AppFactory.clearMocks();
    }
  }

  private class MutationMocks {
    CKR_Mocks.MethodRecorder dml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder systemDml = new CKR_Mocks.MethodRecorder();
    CKR_Mocks.MethodRecorder audit = new CKR_Mocks.MethodRecorder();
  }

  private class FlagObservingRecorder extends CKR_Mocks.MethodRecorder {
    public CKR_DefaultChecklistItemService service;
    public String watchedMethod;
    public Id matchingId;
    public Id otherId;
    public Id oppositeFlagId;
    public List<Boolean> matchingFlags = new List<Boolean>();
    public List<Boolean> otherFlags = new List<Boolean>();
    public List<Boolean> oppositeFlags = new List<Boolean>();
    private Boolean nestedInvoked = false;
    public CKR_ChecklistItemUpdateRequest nestedUpdateRequest;
    public CKR_AdHocItemRequest nestedAdHocRequest;
    public Boolean expectsNested = false;
    public Boolean observedRestore = false;
    public Boolean restoredMatchingFlag;
    public Boolean restoredOtherFlag;

    @SuppressWarnings('PMD.ExcessiveParameterList')
    public override Object handleMethodCall(
      Object stubbedObject,
      String stubbedMethodName,
      Type returnType,
      List<Type> listOfParameterTypes,
      List<String> listOfParameterNames,
      List<Object> listOfArgs
    ) {
      if (stubbedMethodName == watchedMethod) {
        matchingFlags.add(matchingFlag(matchingId));
        otherFlags.add(matchingFlag(otherId));
        oppositeFlags.add(
          watchedMethod == 'doUpdate'
          ? CKR_ItemWriteContext.isAdHocItemInsert(oppositeFlagId)
          : CKR_ItemWriteContext.isItemEditorWrite(oppositeFlagId)
        );
        if (!nestedInvoked && expectsNested) {
          nestedInvoked = true;
          runNestedRequest();
          restoredMatchingFlag = matchingFlag(matchingId);
          restoredOtherFlag = matchingFlag(otherId);
          observedRestore = true;
        }
      }
      return super.handleMethodCall(
        stubbedObject,
        stubbedMethodName,
        returnType,
        listOfParameterTypes,
        listOfParameterNames,
        listOfArgs
      );
    }

    private Boolean matchingFlag(Id recordId) {
      return watchedMethod == 'doUpdate'
      ? CKR_ItemWriteContext.isItemEditorWrite(recordId)
      : CKR_ItemWriteContext.isAdHocItemInsert(recordId);
    }

    private void runNestedRequest() {
      if (nestedUpdateRequest != null) {
        service.updateChecklistItem(nestedUpdateRequest);
        return;
      }
      service.addAdHocItem(nestedAdHocRequest);
    }
  }

  private static void assertEditorAndAdHocFlagsCleared() {
    System.Assert.isFalse(
        CKR_ItemWriteContext.isItemEditorWrite(ITEM_ID),
        'The editor write flag should be cleared for the original item.'
      );
    System.Assert.isFalse(
        CKR_ItemWriteContext.isItemEditorWrite(OTHER_ITEM_ID),
        'The editor write flag should be cleared for other items.'
      );
    System.Assert.isFalse(
        CKR_ItemWriteContext.isAdHocItemInsert(INSTANCE_ID),
        'The ad hoc insert flag should be cleared for the original instance.'
      );
    System.Assert.isFalse(
        CKR_ItemWriteContext.isAdHocItemInsert(OTHER_INSTANCE_ID),
        'The ad hoc insert flag should be cleared for other instances.'
      );
    System.Assert.isFalse(
        CKR_ItemWriteContext.isSnapshotItemInsert(INSTANCE_ID),
        'The snapshot insert flag should be cleared for the original instance.'
      );
  }

  private static void installMutation(
    CKR_ChecklistInstanceItem__c item,
    MutationMocks mocks
  ) {
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .when('selectChecklistItemById', item)
        .when('selectChecklistInstanceById', rollupInstance())
        .when('selectNextAdHocSortOrder', (Decimal) 1)
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 1)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    installGateways(mutation, mocks);
  }

  private static MutationMocks installTwoClientMocks(
    Datetime clientATime,
    Datetime clientBTime
  ) {
    CKR_ChecklistInstanceItem__c itemAtClientA =
      itemFixtureAt('Template', clientATime);
    CKR_ChecklistInstanceItem__c itemAtClientB =
      itemFixtureAt('Template', clientBTime);
    CKR_ChecklistInstanceItem__c itemAfterClientB =
      itemFixtureAt('Template', clientBTime.addMinutes(1));
    itemAfterClientB.CKR_Explanation__c = 'Saved by client B';
    MutationMocks mocks = new MutationMocks();
    CKR_Mocks.MethodRecorder mutation =
      new CKR_Mocks.MethodRecorder()
        .whenSequence(
          'selectChecklistItemById',
          new List<Object>{ itemAtClientA, itemAtClientB, itemAfterClientB }
        )
        .when('selectChecklistInstanceForRollup', rollupInstance())
        .when('countRequiredTemplateItems', (Integer) 1)
        .when('countCompletedRequiredTemplateItems', (Integer) 1);
    installGateways(mutation, mocks);
    install(CKR_IChecklistPermissionService.class, allowingPermissions());
    return mocks;
  }

  private static void installGateways(
    CKR_Mocks.MethodRecorder mutation,
    MutationMocks mocks
  ) {
    install(CKR_IChecklistMutationSelector.class, mutation);
    install(CKR_IDmlGateway.class, mocks.dml);
    install(CKR_ISystemDmlGateway.class, mocks.systemDml);
    install(CKR_IChecklistAuditService.class, mocks.audit);
  }

  private static String currentFormattedTimestamp() {
    CKR_IChecklistMutationSelector selector =
      (CKR_IChecklistMutationSelector) CKR_AppFactory.getInstance(
        CKR_IChecklistMutationSelector.class
      );
    return CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
      selector.selectChecklistItemById(ITEM_ID).LastModifiedDate
    );
  }

  private static CKR_ChecklistItemUpdateRequest buildUpdateRequestFor(
    Id itemId,
    String lastModifiedDate,
    String explanation
  ) {
    CKR_ChecklistItemUpdateRequest request =
      new CKR_ChecklistItemUpdateRequest();
    request.checklistItemId = itemId;
    request.lastModifiedDate = lastModifiedDate;
    request.explanation = explanation;
    return request;
  }

  private static CKR_AdHocItemRequest buildAdHocRequest(
    Id instanceId,
    String label
  ) {
    CKR_AdHocItemRequest request = new CKR_AdHocItemRequest();
    request.checklistInstanceId = instanceId;
    request.label = label;
    request.explanationInputType = 'Text';
    request.explanationRequired = false;
    return request;
  }

  private static void install(Type port, CKR_Mocks.MethodRecorder recorder) {
    CKR_AppFactory.setMock(port, CKR_Mocks.stub(port, recorder));
  }

  private static CKR_Mocks.MethodRecorder allowingPermissions() {
    return new CKR_Mocks.MethodRecorder().when(
      'canUpdateChecklistInstance',
      true
    );
  }

  private static Set<String> auditEventTypes(CKR_Mocks.MethodRecorder audit) {
    Set<String> eventTypes = new Set<String>();
    for (Integer i = 0; i < audit.callCount('record'); i++) {
      for (CKR_ChecklistAuditEvent__c auditEvent : (List<CKR_ChecklistAuditEvent__c>) audit.argumentsAt(
        'record',
        i
      )[0]) {
        eventTypes.add(auditEvent.CKR_EventType__c);
      }
    }
    return eventTypes;
  }

  private static CKR_ChecklistInstance__c rollupInstance() {
    return instanceFixture(INSTANCE_ID);
  }

  private static CKR_ChecklistInstance__c instanceFixture(Id instanceId) {
    return new CKR_ChecklistInstance__c(
      Id = instanceId,
      CKR_DueDate__c = Date.today().addDays(1)
    );
  }

  private static CKR_ChecklistInstanceItem__c itemFixture(String sourceType) {
    return itemFixtureAt(sourceType, ITEM_LAST_MODIFIED);
  }

  private static CKR_ChecklistInstanceItem__c itemFixtureAt(
    String sourceType,
    Datetime lastModified
  ) {
    return itemFixtureWithId(ITEM_ID, sourceType, lastModified);
  }

  private static CKR_ChecklistInstanceItem__c itemFixtureWithId(
    Id itemId,
    String sourceType,
    Datetime lastModified
  ) {
    return (CKR_ChecklistInstanceItem__c) CKR_TestRecords.build(
      CKR_ChecklistInstanceItem__c.SObjectType,
      new Map<String, Object>{
        'Id' => itemId,
        'CKR_ChecklistInstance__c' => INSTANCE_ID,
        'CKR_ChecklistInstance__r.CKR_ParentRecordId__c' => String.valueOf(
          CKR_TestRecords.fakeId(Account.SObjectType, 1)
        ),
        'CKR_ChecklistInstance__r.CKR_ChecklistTemplateVersion__r.CKR_CompletionAccessMode__c' => 'ReadAccess',
        'CKR_SourceType__c' => sourceType,
        'CKR_Label__c' => 'Confirm billing contact',
        'CKR_Required__c' => true,
        'CKR_ExplanationRequired__c' => false,
        'CKR_ExplanationInputType__c' => 'Text',
        'CKR_CheckboxValue__c' => false,
        'CKR_Completed__c' => false,
        'LastModifiedDate' => lastModified
      }
    );
  }
}
