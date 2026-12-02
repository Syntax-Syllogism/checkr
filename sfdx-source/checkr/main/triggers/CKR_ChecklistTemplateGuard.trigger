trigger CKR_ChecklistTemplateGuard on CKR_ChecklistTemplate__c(
  before update,
  before delete
) {
  CKR_DefaultTemplateVersionService.validateTemplateChange(
    Trigger.operationType,
    Trigger.new,
    Trigger.oldMap
  );
}
