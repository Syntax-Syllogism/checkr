@IsTest
private class CKR_ChecklistViewerSelectorTest {
  @IsTest
  static void selectInstancesByParentRecordId_integrationHappyPath_returnsInstancesForTheParent() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      CKR_TestDataFactory.ChecklistInstanceSpec instanceSpec =
        new CKR_TestDataFactory.ChecklistInstanceSpec();
      instanceSpec.accountName = 'Viewer Parent A';
      instanceSpec.templateName = 'Viewer Template A';
      instanceSpec.dueDate = Date.today().addDays(5);
      instanceSpec.requiredItemCount = 1;
      instanceSpec.completedRequiredItemCount = 0;
      instanceSpec.isComplete = false;
      instanceSpec.isOverdue = false;
      instanceSpec.percentComplete = 0;
      CKR_TestDataFactory.ChecklistInstanceFixture matchingFixture =
        CKR_TestDataFactory.createAccountChecklistInstance(instanceSpec);
      CKR_TestDataFactory.ChecklistInstanceSpec otherInstanceSpec =
        new CKR_TestDataFactory.ChecklistInstanceSpec();
      otherInstanceSpec.accountName = 'Viewer Parent B';
      otherInstanceSpec.templateName = 'Viewer Template B';
      otherInstanceSpec.dueDate = Date.today().addDays(3);
      otherInstanceSpec.requiredItemCount = 1;
      otherInstanceSpec.completedRequiredItemCount = 1;
      otherInstanceSpec.isComplete = true;
      otherInstanceSpec.isOverdue = false;
      otherInstanceSpec.percentComplete = 100;
      CKR_TestDataFactory.createAccountChecklistInstance(otherInstanceSpec);

      List<CKR_ChecklistInstance__c> instances =
        new CKR_ChecklistViewerSelector().selectInstancesByParentRecordId(
          String.valueOf(matchingFixture.accountId)
        );

      System.Assert.areEqual(
          1,
          instances.size(),
          'The selector should return only checklist instances for the requested parent record.'
        );
      System.Assert.areEqual(
          matchingFixture.instanceId,
          instances[0].Id,
          'The returned instance should be the one created in the fixture.'
        );
    }
  }

  @IsTest
  static void selectItemsByChecklistInstanceIds_integrationHappyPath_returnsItemsInSortOrder() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Id instanceId = createItemsChecklist();
      CKR_ChecklistInstanceItem__c completed =
        viewerItem(instanceId, 'Completed first', 1);
      completed.CKR_Completed__c = true;
      completed.CKR_CheckboxValue__c = true;
      CKR_ChecklistInstanceItem__c required =
        viewerItem(instanceId, 'Required third', 3);
      required.CKR_Required__c = true;
      CKR_TestDataFactory.insertItemFixtures(
        new List<CKR_ChecklistInstanceItem__c>{
          viewerItem(instanceId, 'Unordered', null),
          required,
          viewerItem(instanceId, 'Optional second', 2),
          completed
        }
      );

      List<String> labels =
        itemLabels(
          new CKR_ChecklistViewerSelector().selectItemsByChecklistInstanceIds(
            new Set<Id>{ instanceId }
          )
        );

      System.Assert.areEqual(
          new List<String>{
            'Completed first',
            'Optional second',
            'Required third',
            'Unordered'
          },
          labels,
          'Template order takes precedence over completion and required state, with null sort orders last.'
        );
    }
  }

  @IsTest
  static void selectItemsByChecklistInstanceIds_completingItemDoesNotReorder() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Id instanceId = createItemsChecklist();
      CKR_ChecklistInstanceItem__c first = viewerItem(instanceId, 'First', 1);
      CKR_TestDataFactory.insertItemFixtures(
        new List<CKR_ChecklistInstanceItem__c>{
          first,
          viewerItem(instanceId, 'Second', 2),
          viewerItem(instanceId, 'Third', 3)
        }
      );
      CKR_ChecklistViewerSelector selector = new CKR_ChecklistViewerSelector();
      Set<Id> instanceIds = new Set<Id>{ instanceId };
      List<String> beforeLabels =
        itemLabels(selector.selectItemsByChecklistInstanceIds(instanceIds));

      // Item answers are only writable through the viewer controller.
      CKR_ChecklistItemUpdateRequest completion =
        new CKR_ChecklistItemUpdateRequest();
      completion.checklistItemId = first.Id;
      completion.lastModifiedDate =
        CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
          [
            SELECT LastModifiedDate
            FROM CKR_ChecklistInstanceItem__c
            WHERE Id = :first.Id
          ]
            .LastModifiedDate
        );
      completion.checkboxValue = true;
      completion.explanation = 'Done';
      completion.explanationRequired = false;
      CKR_ChecklistViewerController.updateChecklistItem(completion);
      List<CKR_ChecklistInstanceItem__c> afterItems =
        selector.selectItemsByChecklistInstanceIds(instanceIds);

      System.Assert.areEqual(
          beforeLabels,
          itemLabels(afterItems),
          'Completing the first item should preserve the sequence on reload.'
        );
      System.Assert.isTrue(
          afterItems[0].CKR_Completed__c,
          'The first item should reflect the saved completion.'
        );
    }
  }

  @IsTest
  static void selectItemsByChecklistInstanceIds_equalSortOrder_keepsInsertionOrder() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Id instanceId = createItemsChecklist();
      CKR_ChecklistInstanceItem__c newer = viewerItem(instanceId, 'Newer', 1);
      CKR_ChecklistInstanceItem__c itemA = viewerItem(instanceId, 'A', 1);
      CKR_ChecklistInstanceItem__c itemB = viewerItem(instanceId, 'B', 1);
      CKR_TestDataFactory.insertItemFixtures(
        new List<CKR_ChecklistInstanceItem__c>{ newer, itemA, itemB }
      );
      Datetime earlierDate = Datetime.newInstanceGmt(2026, 1, 1, 0, 0, 0);
      Test.setCreatedDate(newer.Id, earlierDate.addDays(1));
      Test.setCreatedDate(itemA.Id, earlierDate);
      Test.setCreatedDate(itemB.Id, earlierDate);

      List<String> labels =
        itemLabels(
          new CKR_ChecklistViewerSelector().selectItemsByChecklistInstanceIds(
            new Set<Id>{ instanceId }
          )
        );

      System.Assert.areEqual(
          new List<String>{ 'A', 'B', 'Newer' },
          labels,
          'Equal sort orders tie by creation date first, then by ID for items created together.'
        );
    }
  }

  @IsTest
  static void selectItemsByChecklistInstanceIds_blankInput_returnsEmptyList() {
    System.runAs(new User(Id = UserInfo.getUserId())) {
      List<CKR_ChecklistInstanceItem__c> nullResults =
        new CKR_ChecklistViewerSelector().selectItemsByChecklistInstanceIds(
          null
        );
      List<CKR_ChecklistInstanceItem__c> emptyResults =
        new CKR_ChecklistViewerSelector().selectItemsByChecklistInstanceIds(
          new Set<Id>()
        );

      System.Assert.isTrue(
          nullResults.isEmpty(),
          'A null checklist instance id set should return no items.'
        );
      System.Assert.isTrue(
          emptyResults.isEmpty(),
          'An empty checklist instance id set should return no items.'
        );
    }
  }

  private static Id createItemsChecklist() {
    CKR_TestDataFactory.ChecklistInstanceSpec spec =
      new CKR_TestDataFactory.ChecklistInstanceSpec();
    spec.accountName = 'Viewer Items Parent';
    spec.templateName = 'Viewer Items Template';
    spec.requiredItemCount = 0;
    spec.completedRequiredItemCount = 0;
    spec.isComplete = false;
    spec.isOverdue = false;
    spec.percentComplete = 0;
    return CKR_TestDataFactory.createAccountChecklistInstance(spec).instanceId;
  }

  private static CKR_ChecklistInstanceItem__c viewerItem(
    Id instanceId,
    String label,
    Integer sortOrder
  ) {
    return new CKR_ChecklistInstanceItem__c(
      CKR_ChecklistInstance__c = instanceId,
      CKR_SourceType__c = 'Template',
      CKR_Label__c = label,
      CKR_ExplanationInputType__c = 'Text',
      CKR_SortOrder__c = sortOrder
    );
  }

  private static List<String> itemLabels(
    List<CKR_ChecklistInstanceItem__c> items
  ) {
    List<String> labels = new List<String>();
    for (CKR_ChecklistInstanceItem__c item : items) {
      labels.add(item.CKR_Label__c);
    }
    return labels;
  }
}
