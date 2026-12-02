/**
 * Request DTO for creating a checklist instance from a template or template version.
 * Members are properties because Aura only binds @AuraEnabled properties
 * when deserializing LWC arguments.
 */
public class CKR_ChecklistInstanceCreateRequest {
  /**
   * Identifies the template whose published version to use.
   */
  @AuraEnabled
  public Id templateId { get; set; }
  /**
   * Identifies the template version to use when supplied.
   */
  @AuraEnabled
  public Id templateVersionId { get; set; }
  /**
   * Identifies the record that will receive the checklist.
   */
  @AuraEnabled
  public Id parentRecordId { get; set; }
  /**
   * Names the Salesforce object of the parent record.
   */
  @AuraEnabled
  public String parentObjectApiName { get; set; }
  /**
   * Carries the optional due date for the new checklist.
   */
  @AuraEnabled
  public Date dueDate { get; set; }
}
