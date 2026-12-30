/**
 * Write contract for checklist item edits.
 */
public interface CKR_IChecklistItemService {
  /**
   * Updates the item answer and assignee, records changes, and refreshes progress.
   * @param request request from the caller
   */
  void updateChecklistItem(CKR_ChecklistItemUpdateRequest request);

  /**
   * Appends an optional ad hoc item to the checklist and records its creation.
   * @param request request from the caller
   */
  void addAdHocItem(CKR_AdHocItemRequest request);

  /**
   * Audits and removes an ad hoc item from an editable checklist.
   * @param checklistItemId ID of the checklist item
   */
  void removeAdHocItem(Id checklistItemId);

  /**
   * Recalculates derived completion and progress for a checklist instance.
   * @param checklistInstanceId ID of the checklist instance
   */
  void updateChecklistInstanceRollup(Id checklistInstanceId);

  /**
   * Checks maintenance permission and object access for item deletion.
   * @return true when the current user can delete checklist items
   */
  Boolean canDeleteItems();
}
