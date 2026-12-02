// In-memory fixture test with no database access.
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class CKR_TestDataFactoryTest {
  @IsTest
  static void unsetInstanceCheckboxesAreFalseBeforeInsert() {
    CKR_TestDataFactory.ChecklistInstanceSpec spec =
      new CKR_TestDataFactory.ChecklistInstanceSpec();
    CKR_TestDataFactory.TemplateFixture templateFixture =
      new CKR_TestDataFactory.TemplateFixture();
    CKR_ChecklistInstance__c instanceRecord =
      CKR_TestDataFactory.buildAccountChecklistInstance(
        spec,
        null,
        templateFixture
      );
    // AER reads a null checkbox as false through the field accessor.
    Map<String, Object> assignedFields =
      instanceRecord.getPopulatedFieldsAsMap();
    Assert.areEqual(false, assignedFields.get('CKR_IsComplete__c'));
    Assert.areEqual(false, assignedFields.get('CKR_IsOverdue__c'));
  }
}
