/**
 * Captures editable metadata for a new ad hoc checklist item.
 * Members are properties because Aura only binds @AuraEnabled properties
 * when deserializing LWC arguments.
 */
public class CKR_AdHocItemRequest {
  /**
   * Identifies the checklist that will receive the ad hoc item.
   */
  @AuraEnabled
  public Id checklistInstanceId { get; set; }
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
