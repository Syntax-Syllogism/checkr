@IsTest
private class CKR_ChecklistViewerIT {
  @IsTest
  static void updateChecklistItem_rollsUpParentCompletion_integrationHappyPath() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CKR_TestDataFactory.ChecklistInstanceFixture fixture =
        createViewerFixture('Viewer Update', Date.today().addDays(-1));

      System.Assert.isTrue(
          [
            SELECT CKR_Overdue__c
            FROM CKR_ChecklistInstance__c
            WHERE Id = :fixture.instanceId
          ]
            .CKR_Overdue__c,
          'A past due date marks an untouched, incomplete checklist overdue.'
        );

      CKR_ChecklistInstanceItem__c itemRecord =
        insertRequiredTemplateItem(fixture.instanceId, 'Capture sign-off');
      CKR_ChecklistItemUpdateRequest actionRequest =
        buildUpdateRequest(
          itemRecord.Id,
          itemTimestamp(itemRecord.Id),
          'Signed by approver'
        );
      actionRequest.checkboxValue = true;
      CKR_ChecklistViewerController.updateChecklistItem(actionRequest);

      assertCompletedItem(itemRecord.Id, 'Signed by approver');
      assertCompletedInstance(fixture.instanceId);
      assertCompletionAuditEvents(fixture.instanceId);
    }
  }

  private static CKR_TestDataFactory.ChecklistInstanceFixture createViewerFixture(
    String namePrefix,
    Date dueDate
  ) {
    CKR_TestDataFactory.ChecklistInstanceSpec instanceSpec =
      new CKR_TestDataFactory.ChecklistInstanceSpec();
    instanceSpec.accountName = namePrefix + ' Parent';
    instanceSpec.templateName = namePrefix + ' Template';
    instanceSpec.dueDate = dueDate;
    instanceSpec.requiredItemCount = 1;
    instanceSpec.completedRequiredItemCount = 0;
    instanceSpec.isComplete = false;
    // Leave the deprecated stored value false. The formula uses the past due date.
    instanceSpec.isOverdue = false;
    instanceSpec.percentComplete = 0;
    return CKR_TestDataFactory.createAccountChecklistInstance(instanceSpec);
  }

  private static CKR_ChecklistInstanceItem__c insertRequiredTemplateItem(
    Id instanceId,
    String label
  ) {
    CKR_ChecklistInstanceItem__c itemRecord =
      new CKR_ChecklistInstanceItem__c(
        CKR_ChecklistInstance__c = instanceId,
        CKR_SourceType__c = 'Template',
        CKR_Label__c = label,
        CKR_ExplanationInputType__c = 'Text',
        CKR_Required__c = true,
        CKR_ExplanationRequired__c = true,
        CKR_Completed__c = false,
        CKR_CheckboxValue__c = false,
        CKR_SortOrder__c = 1
      );
    CKR_TestDataFactory.insertItemFixture(itemRecord);
    return itemRecord;
  }

  private static CKR_ChecklistItemUpdateRequest buildUpdateRequest(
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

  private static CKR_ChecklistInstanceItem__c queryItemState(Id itemId) {
    return [
      SELECT
        Id,
        LastModifiedDate,
        CKR_Completed__c,
        CKR_CheckboxValue__c,
        CKR_Explanation__c,
        CKR_CompletedBy__c,
        CKR_CompletedOn__c
      FROM CKR_ChecklistInstanceItem__c
      WHERE Id = :itemId
    ];
  }

  private static CKR_ChecklistInstance__c queryInstanceRollup(Id instanceId) {
    return [
      SELECT
        CKR_CompletedRequiredItemCount__c,
        CKR_IsComplete__c,
        CKR_Overdue__c,
        CKR_PercentComplete__c
      FROM CKR_ChecklistInstance__c
      WHERE Id = :instanceId
    ];
  }

  private static Integer queryItemAuditCount(Id itemId) {
    return [
      SELECT COUNT()
      FROM CKR_ChecklistAuditEvent__c
      WHERE CKR_ChecklistInstanceItem__c = :itemId
    ];
  }

  private static void assertCompletedItem(
    Id itemId,
    String expectedExplanation
  ) {
    CKR_ChecklistInstanceItem__c refreshedItem = queryItemState(itemId);
    System.Assert.isTrue(
        refreshedItem.CKR_Completed__c,
        'Completing the required checkbox should mark the item complete.'
      );
    System.Assert.isTrue(
        refreshedItem.CKR_CheckboxValue__c,
        'Completing the required checkbox should store the checkbox value.'
      );
    System.Assert.areEqual(
        expectedExplanation,
        refreshedItem.CKR_Explanation__c,
        'The updated explanation should persist on the checklist item.'
      );
    System.Assert.areEqual(
        UserInfo.getUserId(),
        refreshedItem.CKR_CompletedBy__c,
        'Completing an item should stamp the completing user.'
      );
    System.Assert.isNotNull(
        refreshedItem.CKR_CompletedOn__c,
        'Completing an item should stamp the completion timestamp.'
      );
  }

  private static void assertCompletedInstance(Id instanceId) {
    CKR_ChecklistInstance__c refreshedInstance =
      queryInstanceRollup(instanceId);
    System.Assert.areEqual(
        1,
        refreshedInstance.CKR_CompletedRequiredItemCount__c,
        'Rollup should count the completed required item.'
      );
    System.Assert.isTrue(
        refreshedInstance.CKR_IsComplete__c,
        'Rollup should mark the checklist complete when all required items are done.'
      );
    System.Assert.isFalse(
        refreshedInstance.CKR_Overdue__c,
        'Completing the final required item should clear the overdue flag.'
      );
    System.Assert.areEqual(
        100,
        refreshedInstance.CKR_PercentComplete__c,
        'Completing the final required item should set percent complete to one hundred.'
      );
  }

  private static void assertCompletionAuditEvents(Id instanceId) {
    Map<String, CKR_ChecklistAuditEvent__c> auditEventsByType =
      new Map<String, CKR_ChecklistAuditEvent__c>();
    for (CKR_ChecklistAuditEvent__c auditEvent : [
      SELECT CKR_EventType__c, CKR_OldValue__c, CKR_NewValue__c
      FROM CKR_ChecklistAuditEvent__c
      WHERE CKR_ChecklistInstance__c = :instanceId
    ]) {
      auditEventsByType.put(auditEvent.CKR_EventType__c, auditEvent);
    }
    System.Assert.areEqual(
        3,
        auditEventsByType.size(),
        'Updating the checkbox fixture should produce three audit events.'
      );
    System.Assert.areEqual(
        'false',
        auditEventsByType.get('AnswerChanged').CKR_OldValue__c,
        'AnswerChanged should capture the prior checkbox value.'
      );
    System.Assert.areEqual(
        'true',
        auditEventsByType.get('AnswerChanged').CKR_NewValue__c,
        'AnswerChanged should capture the new checkbox value.'
      );
    System.Assert.isNotNull(
        auditEventsByType.get('ExplanationChanged'),
        'ExplanationChanged should be emitted when the explanation changes.'
      );
    System.Assert.isNotNull(
        auditEventsByType.get('ItemCompleted'),
        'ItemCompleted should be emitted when the item transitions to complete.'
      );
  }

  private static String itemTimestamp(Id itemId) {
    return CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
      [
        SELECT LastModifiedDate
        FROM CKR_ChecklistInstanceItem__c
        WHERE Id = :itemId
        LIMIT 1
      ]
        .LastModifiedDate
    );
  }

  @IsTest
  static void staleItemSaveRejectedUntilReRead_integrationHappyPath() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CKR_TestDataFactory.ChecklistInstanceFixture fixture =
        createViewerFixture('Stale Save', null);
      CKR_ChecklistInstanceItem__c itemRecord =
        insertRequiredTemplateItem(fixture.instanceId, 'Two client item');

      CKR_ChecklistInstanceItem__c clientASnapshot =
        queryItemState(itemRecord.Id);
      String clientATimestamp =
        CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
          clientASnapshot.LastModifiedDate
        );

      CKR_ChecklistItemUpdateRequest clientBSave =
        buildUpdateRequest(
          itemRecord.Id,
          clientATimestamp,
          'Saved by client B'
        );
      clientBSave.checkboxValue = false;
      CKR_ChecklistViewerController.updateChecklistItem(clientBSave);

      CKR_ChecklistInstanceItem__c afterClientB = queryItemState(itemRecord.Id);
      System.Assert.areEqual(
          'Saved by client B',
          afterClientB.CKR_Explanation__c,
          'Client B should persist its explanation.'
        );
      System.Assert.isFalse(
          afterClientB.CKR_Completed__c,
          'Client B should leave the unchecked item incomplete.'
        );
      System.Assert.isNotNull(
          afterClientB.LastModifiedDate,
          'Client B save should leave a modification timestamp.'
        );

      Integer auditCountBeforeStale = queryItemAuditCount(itemRecord.Id);
      CKR_ChecklistInstance__c instanceBeforeStale =
        queryInstanceRollup(fixture.instanceId);

      // AER uses one transaction timestamp for all DML, so use an explicit
      // earlier-snapshot timestamp to model a client from an earlier transaction.
      CKR_ChecklistItemUpdateRequest staleSave =
        buildUpdateRequest(
          itemRecord.Id,
          CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
            clientASnapshot.LastModifiedDate.addSeconds(-1)
          ),
          'Stale client A answer'
        );
      staleSave.checkboxValue = true;
      assertRejectedAsStale(
        staleSave,
        'A save from the stale client A snapshot should prompt for a refresh.'
      );
      assertStateUnchangedAfterStale(
        itemRecord.Id,
        instanceBeforeStale,
        auditCountBeforeStale
      );

      CKR_ChecklistItemUpdateRequest missingTimestamp =
        buildUpdateRequest(itemRecord.Id, null, 'Missing timestamp answer');
      missingTimestamp.checkboxValue = true;
      assertRejectedAsStale(
        missingTimestamp,
        'A save without a modification timestamp must be rejected as stale.'
      );
      System.Assert.areEqual(
          auditCountBeforeStale,
          queryItemAuditCount(itemRecord.Id),
          'A missing timestamp save must not write audit events.'
        );

      CKR_ChecklistItemUpdateRequest retrySave =
        buildUpdateRequest(
          itemRecord.Id,
          itemTimestamp(itemRecord.Id),
          'Client A final answer'
        );
      retrySave.checkboxValue = true;
      CKR_ChecklistViewerController.updateChecklistItem(retrySave);

      assertCompletedItem(itemRecord.Id, 'Client A final answer');
      assertCompletedInstance(fixture.instanceId);
    }
  }

  private static void assertRejectedAsStale(
    CKR_ChecklistItemUpdateRequest request,
    String failureMessage
  ) {
    Boolean rejected = false;
    try {
      CKR_ChecklistViewerController.updateChecklistItem(request);
    } catch (AuraHandledException failure) {
      rejected =
        failure.getMessage().contains('Refresh the page and try again');
    }
    System.Assert.isTrue(rejected, failureMessage);
  }

  private static void assertStateUnchangedAfterStale(
    Id itemId,
    CKR_ChecklistInstance__c instanceBeforeStale,
    Integer auditCountBeforeStale
  ) {
    CKR_ChecklistInstanceItem__c afterStale = queryItemState(itemId);
    System.Assert.isFalse(
        afterStale.CKR_CheckboxValue__c,
        'A rejected stale save must not change the checkbox.'
      );
    System.Assert.areEqual(
        'Saved by client B',
        afterStale.CKR_Explanation__c,
        'A rejected stale save must preserve client B explanation.'
      );
    System.Assert.isFalse(
        afterStale.CKR_Completed__c,
        'A rejected stale save must not complete the item.'
      );
    System.Assert.isNull(
        afterStale.CKR_CompletedBy__c,
        'A rejected stale save must not stamp completion.'
      );
    System.Assert.isNull(
        afterStale.CKR_CompletedOn__c,
        'A rejected stale save must not stamp completion time.'
      );
    System.Assert.areEqual(
        auditCountBeforeStale,
        queryItemAuditCount(itemId),
        'A rejected stale save must not write audit events.'
      );
    CKR_ChecklistInstance__c instanceAfterStale =
      queryInstanceRollup(instanceBeforeStale.Id);
    System.Assert.areEqual(
        instanceBeforeStale.CKR_IsComplete__c,
        instanceAfterStale.CKR_IsComplete__c,
        'A rejected stale save must not change the completion rollup.'
      );
    System.Assert.areEqual(
        instanceBeforeStale.CKR_PercentComplete__c,
        instanceAfterStale.CKR_PercentComplete__c,
        'A rejected stale save must not change percent complete.'
      );
    System.Assert.areEqual(
        instanceBeforeStale.CKR_CompletedRequiredItemCount__c,
        instanceAfterStale.CKR_CompletedRequiredItemCount__c,
        'A rejected stale save must not change the completed item count.'
      );
  }

  @IsTest
  static void addAdHocItem_createsOptionalUnlockedItem_integrationHappyPath() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CKR_TestDataFactory.ChecklistInstanceSpec instanceSpec =
        new CKR_TestDataFactory.ChecklistInstanceSpec();
      instanceSpec.accountName = 'Viewer Ad Hoc Parent';
      instanceSpec.templateName = 'Viewer Ad Hoc Template';
      instanceSpec.requiredItemCount = 0;
      instanceSpec.completedRequiredItemCount = 0;
      instanceSpec.isComplete = true;
      instanceSpec.isOverdue = false;
      instanceSpec.percentComplete = 100;
      CKR_TestDataFactory.ChecklistInstanceFixture fixture =
        CKR_TestDataFactory.createAccountChecklistInstance(instanceSpec);

      CKR_AdHocItemRequest actionRequest2 = new CKR_AdHocItemRequest();
      actionRequest2.checklistInstanceId = fixture.instanceId;
      actionRequest2.label = 'Capture verbal note';
      actionRequest2.explanationInputType = 'Picklist';
      actionRequest2.explanationPicklistValues =
        'Left voicemail;Reached contact';
      actionRequest2.explanationRequired = true;
      CKR_ChecklistViewerController.addAdHocItem(actionRequest2);

      CKR_ChecklistInstanceItem__c itemRecord = [
        SELECT
          CKR_SourceType__c,
          CKR_LockedFromTemplate__c,
          CKR_Label__c,
          CKR_Required__c,
          CKR_ExplanationRequired__c,
          CKR_ExplanationInputType__c,
          CKR_ExplanationPicklistValues__c
        FROM CKR_ChecklistInstanceItem__c
        WHERE CKR_ChecklistInstance__c = :fixture.instanceId
        LIMIT 1
      ];

      System.Assert.areEqual(
          'AdHoc',
          itemRecord.CKR_SourceType__c,
          'Ad hoc creation should mark the source type as AdHoc.'
        );
      System.Assert.isFalse(
          itemRecord.CKR_LockedFromTemplate__c,
          'Ad hoc items should not be locked from template.'
        );
      System.Assert.areEqual(
          'Capture verbal note',
          itemRecord.CKR_Label__c,
          'Ad hoc creation should preserve the entered label.'
        );
      System.Assert.areEqual(
          'Picklist',
          itemRecord.CKR_ExplanationInputType__c,
          'Ad hoc creation should preserve the selected explanation input type.'
        );
      System.Assert.isFalse(
          itemRecord.CKR_Required__c,
          'Ad hoc items should always be optional.'
        );
      System.Assert.isTrue(
          itemRecord.CKR_ExplanationRequired__c,
          'Ad hoc creation should preserve the explanation-required flag.'
        );
      System.Assert.areEqual(
          'Left voicemail;Reached contact',
          itemRecord.CKR_ExplanationPicklistValues__c,
          'Ad hoc creation should persist the explanation picklist value set.'
        );

      CKR_ChecklistAuditEvent__c auditEvent = [
        SELECT CKR_EventType__c, CKR_NewValue__c
        FROM CKR_ChecklistAuditEvent__c
        WHERE CKR_ChecklistInstance__c = :fixture.instanceId
        LIMIT 1
      ];
      System.Assert.areEqual(
          'AdHocItemAdded',
          auditEvent.CKR_EventType__c,
          'Ad hoc creation should write an AdHocItemAdded audit event.'
        );
      System.Assert.areEqual(
          'Capture verbal note',
          auditEvent.CKR_NewValue__c,
          'Ad hoc creation audit should capture the new item label.'
        );
    }
  }

  @IsTest
  static void addAdHocItems_getDistinctIncreasingSortOrders_integrationHappyPath() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CKR_TestDataFactory.ChecklistInstanceSpec instanceSpec =
        new CKR_TestDataFactory.ChecklistInstanceSpec();
      instanceSpec.accountName = 'Ad Hoc Order Parent';
      instanceSpec.templateName = 'Ad Hoc Order Template';
      instanceSpec.requiredItemCount = 0;
      instanceSpec.completedRequiredItemCount = 0;
      instanceSpec.isComplete = true;
      instanceSpec.isOverdue = false;
      instanceSpec.percentComplete = 100;
      CKR_TestDataFactory.ChecklistInstanceFixture fixture =
        CKR_TestDataFactory.createAccountChecklistInstance(instanceSpec);

      addAdHocItem(fixture.instanceId, 'First ad hoc item');
      addAdHocItem(fixture.instanceId, 'Second ad hoc item');

      List<CKR_ChecklistInstanceItem__c> adHocItems = [
        SELECT CKR_SortOrder__c, CKR_Label__c
        FROM CKR_ChecklistInstanceItem__c
        WHERE
          CKR_ChecklistInstance__c = :fixture.instanceId
          AND CKR_SourceType__c = 'AdHoc'
        ORDER BY CKR_SortOrder__c ASC, CreatedDate ASC, Id ASC
      ];
      System.Assert.areEqual(
          2,
          adHocItems.size(),
          'Both ad hoc additions should create an item.'
        );
      System.Assert.areEqual(
          'First ad hoc item',
          adHocItems[0].CKR_Label__c,
          'The first ad hoc item should keep the lower sort order.'
        );
      System.Assert.areEqual(
          'Second ad hoc item',
          adHocItems[1].CKR_Label__c,
          'The second ad hoc item should sort after the first.'
        );
      System.Assert.isNotNull(
          adHocItems[0].CKR_SortOrder__c,
          'The first ad hoc item should receive a sort order.'
        );
      System.Assert.isTrue(
          adHocItems[1].CKR_SortOrder__c > adHocItems[0].CKR_SortOrder__c,
          'Consecutive ad hoc additions should receive distinct increasing sort orders.'
        );
    }
  }

  private static void addAdHocItem(Id instanceId, String label) {
    CKR_AdHocItemRequest request = new CKR_AdHocItemRequest();
    request.checklistInstanceId = instanceId;
    request.label = label;
    request.explanationInputType = 'Text';
    request.explanationRequired = false;
    CKR_ChecklistViewerController.addAdHocItem(request);
  }
}
