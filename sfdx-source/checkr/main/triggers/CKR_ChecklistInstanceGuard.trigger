trigger CKR_ChecklistInstanceGuard on CKR_ChecklistInstance__c(
  before insert,
  before update,
  before delete
) {
  CKR_ChecklistInstanceTriggerHandler.handle(
    Trigger.operationType,
    Trigger.new,
    Trigger.oldMap
  );
}
