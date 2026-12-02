/**
 * Enforces instance identity and deletion rules for all write entry points.
 */
public inherited sharing class CKR_ChecklistInstanceTriggerHandler {
  /**
   * Validates inserts, updates and deletes before they change a snapshot.
   * @param operation current trigger operation
   * @param records incoming instances
   * @param oldMap previous instance state
   */
  public static void handle(
    System.TriggerOperation operation,
    List<CKR_ChecklistInstance__c> records,
    Map<Id, CKR_ChecklistInstance__c> oldMap
  ) {
    switch on operation {
      when BEFORE_INSERT {
        for (CKR_ChecklistInstance__c record : records) {
          if (!CKR_DefaultChecklistInstanceService.isSnapshotInsert(record)) {
            record.addError(
              'Create checklists through the CheckR create action.'
            );
          }
        }
      }
      when BEFORE_UPDATE {
        for (CKR_ChecklistInstance__c record : records) {
          CKR_ChecklistInstance__c previous = oldMap.get(record.Id);
          if (
            record.CKR_ChecklistTemplate__c != previous.CKR_ChecklistTemplate__c
            || record.CKR_ChecklistTemplateVersion__c
              != previous.CKR_ChecklistTemplateVersion__c
            || !previous.CKR_ParentRecordId__c.equals(
                record.CKR_ParentRecordId__c
              )
            || !previous.CKR_ParentObjectApiName__c.equals(
                record.CKR_ParentObjectApiName__c
              )
            || uniqueKeyChanged(
              previous.CKR_UniqueKey__c,
              record.CKR_UniqueKey__c
            )
          ) {
            record.addError(
              'Checklist template, version, parent and unique key cannot be changed.'
            );
          }
        }
      }
      when BEFORE_DELETE {
        CKR_AuditRecordGuard.validateInstanceDeletes(oldMap.values());
      }
    }
  }

  private static Boolean uniqueKeyChanged(String previous, String current) {
    return previous == null ? current != null : !previous.equals(current);
  }
}
