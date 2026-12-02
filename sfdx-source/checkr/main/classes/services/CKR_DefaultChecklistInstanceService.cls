/**
 * Creates checklist snapshots from published templates and their active items.
 */
public with sharing class CKR_DefaultChecklistInstanceService
  extends CKR_ServiceBase implements CKR_IChecklistInstanceService {
  @TestVisible
  private static String snapshotKey;
  @TestVisible
  private static Id snapshotItemParentId;

  /**
   * Checks whether the creation service is currently inserting this snapshot.
   * @param record candidate instance
   * @return true for the instance currently being created
   */
  public static Boolean isSnapshotInsert(CKR_ChecklistInstance__c record) {
    return snapshotKey != null && snapshotKey.equals(record.CKR_UniqueKey__c);
  }

  /**
   * Identifies items being copied to the new snapshot.
   * @param instanceId item parent
   * @return true while the service is inserting items for this instance
   */
  public static Boolean isSnapshotItemInsert(Id instanceId) {
    return snapshotItemParentId != null && snapshotItemParentId == instanceId;
  }

  /**
   * Creates one checklist for a parent and template when the published version is eligible.
   * @param request parent, template selection, and optional due date
   * @return creation outcome and validation messages
   */
  public CKR_ChecklistInstanceCreateResult createFromTemplate(
    CKR_ChecklistInstanceCreateRequest request
  ) {
    CKR_ChecklistInstanceCreateResult result =
      new CKR_ChecklistInstanceCreateResult();
    List<String> validationMessages = validateCreateRequest(request);
    if (!validationMessages.isEmpty()) {
      result.messages.addAll(validationMessages);
      return result;
    }

    if (
      !CKR_ChecklistInstance__c.SObjectType.getDescribe(
          SObjectDescribeOptions.DEFERRED
        )
        .isCreateable()
    ) {
      result.messages.add('You do not have permission to create checklists.');
      return result;
    }

    String parentObjectApiName =
      request.parentRecordId.getSObjectType().getDescribe().getName();
    String parentProblem = validateParent(request, parentObjectApiName);
    if (parentProblem != null) {
      result.messages.add(parentProblem);
      return result;
    }

    CKR_IChecklistInstanceSelector selector = checklistInstanceSelector();
    CKR_ChecklistTemplateVersion__c templateVersion =
      selectTemplateVersion(selector, request);
    String templateProblem =
      templateVersionProblem(templateVersion, parentObjectApiName);
    if (templateProblem != null) {
      result.messages.add(templateProblem);
      return result;
    }

    String uniqueKey =
      buildUniqueKey(
        request.parentRecordId,
        templateVersion.CKR_ChecklistTemplate__c
      );

    if (selector.existingInstanceExists(uniqueKey)) {
      result.messages.add(
          'A checklist instance already exists for this record and template.'
        );
      return result;
    }

    List<CKR_ChecklistTemplateItem__c> templateItems =
      selector.selectActiveTemplateItemsByVersionId(templateVersion.Id);

    CKR_ChecklistInstance__c instanceRecord =
      new CKR_ChecklistInstance__c(
        CKR_ChecklistTemplate__c = templateVersion.CKR_ChecklistTemplate__c,
        CKR_ChecklistTemplateVersion__c = templateVersion.Id,
        CKR_ParentRecordId__c = String.valueOf(request.parentRecordId),
        CKR_ParentObjectApiName__c = parentObjectApiName,
        CKR_DueDate__c = request.dueDate,
        CKR_UniqueKey__c = uniqueKey
      );
    insertSnapshot(instanceRecord, templateItems);

    result.success = true;
    result.checklistInstanceId = instanceRecord.Id;
    result.messages.add('Checklist instance created successfully.');
    return result;
  }

  private static String templateVersionProblem(
    CKR_ChecklistTemplateVersion__c templateVersion,
    String parentObjectApiName
  ) {
    if (templateVersion == null) {
      return 'The selected published checklist template could not be found.';
    }

    if (templateVersion.CKR_Status__c != 'Published') {
      return 'Only published checklist template versions can create checklist instances.';
    }

    if (templateVersion.CKR_ChecklistTemplate__r == null) {
      return 'The selected checklist template version is missing its parent template.';
    }

    if (!templateVersion.CKR_ChecklistTemplate__r.CKR_Active__c) {
      return 'The selected checklist template is inactive.';
    }

    if (
      templateVersion.CKR_ChecklistTemplate__r.CKR_TargetObjectApiName__c
      != parentObjectApiName
    ) {
      return 'The selected checklist template does not support the requested parent object.';
    }

    return null;
  }

  private void insertSnapshot(
    CKR_ChecklistInstance__c instanceRecord,
    List<CKR_ChecklistTemplateItem__c> templateItems
  ) {
    Integer requiredItemCount = countRequiredItems(templateItems);
    CKR_ChecklistInstance__c progress =
      CKR_ChecklistRollup.buildChanges(null, requiredItemCount, 0);
    instanceRecord.CKR_RequiredItemCount__c = progress.CKR_RequiredItemCount__c;
    instanceRecord.CKR_CompletedRequiredItemCount__c =
      progress.CKR_CompletedRequiredItemCount__c;
    instanceRecord.CKR_PercentComplete__c = progress.CKR_PercentComplete__c;
    instanceRecord.CKR_IsComplete__c = progress.CKR_IsComplete__c;

    Savepoint checkpoint = Database.setSavepoint();
    String previousKey = snapshotKey;
    Id previousItemParentId = snapshotItemParentId;
    try {
      snapshotKey = instanceRecord.CKR_UniqueKey__c;
      systemDmlGateway()
        .doInsert(new List<SObject>{ instanceRecord }, CKR_DmlMode.ALL_OR_NONE);
      snapshotKey = previousKey;
      List<CKR_ChecklistInstanceItem__c> instanceItems =
        buildInstanceItems(instanceRecord.Id, templateItems);
      if (!instanceItems.isEmpty()) {
        snapshotItemParentId = instanceRecord.Id;
        systemDmlGateway()
          .doInsert(asSObjects(instanceItems), CKR_DmlMode.ALL_OR_NONE);
      }
    } catch (Exception failure) {
      Database.rollback(checkpoint);
      throw failure;
    } finally {
      Database.releaseSavepoint(checkpoint);
      snapshotKey = previousKey;
      snapshotItemParentId = previousItemParentId;
    }
  }

  private String validateParent(
    CKR_ChecklistInstanceCreateRequest request,
    String parentObjectApiName
  ) {
    if (parentObjectApiName != request.parentObjectApiName) {
      return 'The parent record does not match the requested object.';
    }
    CKR_ISupportedObjectSelector supportedObjects =
      (CKR_ISupportedObjectSelector) CKR_AppFactory.getInstance(
        CKR_ISupportedObjectSelector.class
      );
    if (
      !supportedObjects.selectActiveByObjectApiName(
          new Set<String>{ parentObjectApiName }
        )
        .containsKey(parentObjectApiName)
    ) {
      return 'The parent object is not actively supported by CheckR.';
    }
    CKR_ParentAccess access =
      parentAccessGateway()
        .loadParentAccess(new Set<Id>{ request.parentRecordId })
        .get(request.parentRecordId);
    if (access == null || !access.hasEditAccess) {
      return 'You need edit access to the parent record to create a checklist.';
    }
    return null;
  }

  private static List<String> validateCreateRequest(
    CKR_ChecklistInstanceCreateRequest request
  ) {
    List<String> messages = new List<String>();
    if (request == null) {
      messages.add('A checklist creation request is required.');
      return messages;
    }

    if (request.parentRecordId == null) {
      messages.add('A parent record is required.');
    }

    if (String.isBlank(request.parentObjectApiName)) {
      messages.add('A parent object API name is required.');
    }

    if (request.templateId == null && request.templateVersionId == null) {
      messages.add(
        'A checklist template or published template version is required.'
      );
    }

    return messages;
  }

  private static CKR_ChecklistTemplateVersion__c selectTemplateVersion(
    CKR_IChecklistInstanceSelector selector,
    CKR_ChecklistInstanceCreateRequest request
  ) {
    return request.templateVersionId != null
    ? selector.selectTemplateVersionById(request.templateVersionId)
    : selector.selectCurrentPublishedTemplateVersion(request.templateId);
  }

  private static Integer countRequiredItems(
    List<CKR_ChecklistTemplateItem__c> templateItems
  ) {
    Integer requiredItemCount = 0;
    for (CKR_ChecklistTemplateItem__c templateItem : templateItems) {
      if (templateItem.CKR_Required__c) {
        requiredItemCount++;
      }
    }
    return requiredItemCount;
  }

  private static List<CKR_ChecklistInstanceItem__c> buildInstanceItems(
    Id checklistInstanceId,
    List<CKR_ChecklistTemplateItem__c> templateItems
  ) {
    List<CKR_ChecklistInstanceItem__c> instanceItems =
      new List<CKR_ChecklistInstanceItem__c>();
    for (CKR_ChecklistTemplateItem__c templateItem : templateItems) {
      instanceItems.add(
        new CKR_ChecklistInstanceItem__c(
          CKR_ChecklistInstance__c = checklistInstanceId,
          CKR_ChecklistTemplateItem__c = templateItem.Id,
          CKR_SourceType__c = 'Template',
          CKR_LockedFromTemplate__c = true,
          CKR_Label__c = templateItem.CKR_Label__c,
          CKR_Required__c = templateItem.CKR_Required__c,
          CKR_ExplanationRequired__c = templateItem.CKR_ExplanationRequired__c,
          CKR_ExplanationInputType__c =
            CKR_ChecklistItemMutation.normalizeExplanationInputType(
              templateItem.CKR_ExplanationInputType__c
            ),
          CKR_ExplanationPicklistValues__c =
            templateItem.CKR_ExplanationInputType__c == 'Picklist'
            ? templateItem.CKR_ExplanationPicklistValues__c
            : null,
          CKR_AssigneeUser__c = templateItem.CKR_AssigneeUser__c,
          CKR_SortOrder__c = templateItem.CKR_SortOrder__c,
          CKR_Completed__c = false,
          CKR_CheckboxValue__c = false
        )
      );
    }
    return instanceItems;
  }

  private static List<SObject> asSObjects(
    List<CKR_ChecklistInstanceItem__c> records
  ) {
    List<SObject> converted = new List<SObject>();
    converted.addAll(records);
    return converted;
  }

  private static String buildUniqueKey(Id parentRecordId, Id templateId) {
    return String.join(
      new List<String>{
        String.valueOf(parentRecordId),
        String.valueOf(templateId)
      },
      '|'
    );
  }
}
