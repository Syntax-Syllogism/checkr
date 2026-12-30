/**
 * Edits a checklist answer, assignee, and editable ad hoc metadata.
 * Members are properties because Aura only binds @AuraEnabled properties
 * when deserializing LWC arguments.
 */
public class CKR_ChecklistItemUpdateRequest {
  /**
   * Identifies the checklist item to update.
   */
  @AuraEnabled
  public Id checklistItemId { get; set; }
  /**
   * Carries the item's modification time when the editor opened it.
   */
  @AuraEnabled
  public String lastModifiedDate { get; set; }
  /**
   * Carries the updated checked state.
   */
  @AuraEnabled
  public Boolean checkboxValue { get; set; }
  /**
   * Carries the explanation entered for the checklist item.
   */
  @AuraEnabled
  public String explanation { get; set; }
  /**
   * Sets the display label for an ad hoc item.
   */
  @AuraEnabled
  public String label { get; set; }
  /**
   * Selects the input type for an ad hoc item explanation.
   */
  @AuraEnabled
  public String explanationInputType { get; set; }
  /**
   * Supplies the choices for an ad hoc item explanation picklist.
   */
  @AuraEnabled
  public String explanationPicklistValues { get; set; }
  /**
   * Indicates whether an ad hoc item requires an explanation.
   */
  @AuraEnabled
  public Boolean explanationRequired { get; set; }
  /**
   * Identifies the user assigned to the item, if any.
   */
  @AuraEnabled
  public Id assigneeUserId { get; set; }
}
