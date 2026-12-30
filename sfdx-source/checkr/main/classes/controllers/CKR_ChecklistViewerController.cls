/**
 * Loads checklist summaries for the record-page viewer and delegates item
 * writes to the checklist item service.
 */
public with sharing class CKR_ChecklistViewerController {
  /**
   * Groups all visible checklist instances for the requested parent record.
   */
  public class ChecklistViewerResponse {
    @AuraEnabled
    public List<ChecklistSummary> checklists = new List<ChecklistSummary>();
  }

  /**
   * Carries instance identity, edit permission, and ordered checklist items.
   */
  public class ChecklistSummary {
    @AuraEnabled
    public String checklistInstanceId;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public Boolean isOverdue;
    @AuraEnabled
    public Boolean canEditItems;
    @AuraEnabled
    public String permissionMessage;
    @AuraEnabled
    public List<ChecklistItemSummary> items = new List<ChecklistItemSummary>();
  }

  /**
   * Carries an item’s current answer and explanation settings to the viewer.
   */
  public class ChecklistItemSummary {
    @AuraEnabled
    public String checklistItemId;
    @AuraEnabled
    public String label;
    @AuraEnabled
    public Boolean required;
    @AuraEnabled
    public Boolean completed;
    @AuraEnabled
    public Boolean checkboxValue;
    @AuraEnabled
    public String explanation;
    @AuraEnabled
    public String explanationInputType;
    @AuraEnabled
    public String explanationPicklistValues;
    @AuraEnabled
    public String assigneeUserId;
    @AuraEnabled
    public Boolean canEdit;
    @AuraEnabled
    public Boolean canDelete;
    @AuraEnabled
    public Boolean isAdHoc;
    @AuraEnabled
    public Boolean explanationRequired;
    @AuraEnabled
    public String lastModifiedDate;
  }

  private static CKR_IChecklistViewerSelector viewerSelector() {
    return (CKR_IChecklistViewerSelector) CKR_AppFactory.getInstance(
      CKR_IChecklistViewerSelector.class
    );
  }

  private static CKR_IChecklistPermissionService permissionService() {
    return (CKR_IChecklistPermissionService) CKR_AppFactory.getInstance(
      CKR_IChecklistPermissionService.class
    );
  }

  private static CKR_IChecklistItemService itemService() {
    return (CKR_IChecklistItemService) CKR_AppFactory.getInstance(
      CKR_IChecklistItemService.class
    );
  }

  /**
   * Loads visible instances and items and computes edit permissions in bulk.
   * @param recordId parent record ID
   * @return checklist summaries for the parent record
   */
  @AuraEnabled(cacheable=true)
  public static ChecklistViewerResponse getRecordChecklists(Id recordId) {
    ChecklistViewerResponse response = new ChecklistViewerResponse();
    if (recordId == null) {
      return response;
    }

    CKR_IChecklistViewerSelector selector = viewerSelector();
    List<CKR_ChecklistInstance__c> instanceRecords =
      selector.selectInstancesByParentRecordId(String.valueOf(recordId));

    Map<Id, Boolean> canEditByInstanceId =
      permissionService().canUpdateChecklistInstances(instanceRecords);

    Map<Id, ChecklistSummary> summariesById = new Map<Id, ChecklistSummary>();
    for (CKR_ChecklistInstance__c instanceRecord : instanceRecords) {
      ChecklistSummary summary =
        toChecklistSummary(instanceRecord, canEditByInstanceId);
      response.checklists.add(summary);
      summariesById.put(instanceRecord.Id, summary);
    }

    if (summariesById.isEmpty()) {
      return response;
    }

    Boolean canDeleteItems = itemService().canDeleteItems();
    for (CKR_ChecklistInstanceItem__c itemRecord : selector.selectItemsByChecklistInstanceIds(
      summariesById.keySet()
    )) {
      ChecklistSummary summary =
        summariesById.get(itemRecord.CKR_ChecklistInstance__c);
      if (summary == null) {
        continue;
      }

      summary.items.add(
          toChecklistItemSummary(itemRecord, summary, canDeleteItems)
        );
    }

    return response;
  }

  /**
   * Updates the item answer and assignee, records changes, and refreshes progress.
   * @param request request from the caller
   */
  @AuraEnabled
  public static void updateChecklistItem(
    CKR_ChecklistItemUpdateRequest request
  ) {
    itemService().updateChecklistItem(request);
  }

  /**
   * Appends an optional item to the checklist and records its creation.
   * @param request request from the caller
   */
  @AuraEnabled
  public static void addAdHocItem(CKR_AdHocItemRequest request) {
    itemService().addAdHocItem(request);
  }

  /**
   * Audits and removes an ad hoc item from an editable checklist.
   * @param checklistItemId ID of the checklist item
   */
  @AuraEnabled
  public static void removeAdHocItem(Id checklistItemId) {
    itemService().removeAdHocItem(checklistItemId);
  }

  private static ChecklistSummary toChecklistSummary(
    CKR_ChecklistInstance__c instanceRecord,
    Map<Id, Boolean> canEditByInstanceId
  ) {
    ChecklistSummary summary = new ChecklistSummary();
    summary.checklistInstanceId = String.valueOf(instanceRecord.Id);
    summary.name =
      instanceRecord.CKR_ChecklistTemplate__r == null
      ? instanceRecord.Name
      : instanceRecord.CKR_ChecklistTemplate__r.Name;
    summary.isOverdue = instanceRecord.CKR_Overdue__c;
    summary.canEditItems = canEditByInstanceId.get(instanceRecord.Id) == true;
    summary.permissionMessage =
      summary.canEditItems
      ? null
      : 'You do not have permission to update checklist items for this checklist.';
    return summary;
  }

  private static ChecklistItemSummary toChecklistItemSummary(
    CKR_ChecklistInstanceItem__c itemRecord,
    ChecklistSummary summary,
    Boolean canDeleteItems
  ) {
    ChecklistItemSummary item = new ChecklistItemSummary();
    item.checklistItemId = String.valueOf(itemRecord.Id);
    item.label = itemRecord.CKR_Label__c;
    item.required = itemRecord.CKR_Required__c;
    item.completed = itemRecord.CKR_Completed__c;
    item.checkboxValue = itemRecord.CKR_CheckboxValue__c;
    item.explanation = itemRecord.CKR_Explanation__c;
    item.explanationInputType =
      CKR_ChecklistItemText.normalizeExplanationInputType(
        itemRecord.CKR_ExplanationInputType__c
      );
    item.explanationPicklistValues =
      itemRecord.CKR_ExplanationPicklistValues__c;
    item.assigneeUserId =
      itemRecord.CKR_AssigneeUser__c == null
      ? null
      : String.valueOf(itemRecord.CKR_AssigneeUser__c);
    item.canEdit = summary.canEditItems;
    item.isAdHoc = itemRecord.CKR_SourceType__c == 'AdHoc';
    item.canDelete = item.isAdHoc && item.canEdit && canDeleteItems;
    item.explanationRequired = itemRecord.CKR_ExplanationRequired__c;
    item.lastModifiedDate =
      CKR_ChecklistViewerItemTimestamp.formatLastModifiedDate(
        itemRecord.LastModifiedDate
      );
    return item;
  }
}
