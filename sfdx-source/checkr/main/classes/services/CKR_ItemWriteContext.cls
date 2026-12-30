/**
 * Holds transaction-scoped authorization flags for checklist item writes.
 */
public inherited sharing class CKR_ItemWriteContext {
  private static Id snapshotItemParentId;
  private static Id adHocItemParentId;
  private static Id editorWriteItemId;

  /**
   * Marks the checklist instance receiving snapshot item inserts.
   * @param instanceId item parent being inserted
   * @return previous snapshot item parent context
   */
  public static Id setSnapshotItemInsert(Id instanceId) {
    Id previousInstanceId = snapshotItemParentId;
    snapshotItemParentId = instanceId;
    return previousInstanceId;
  }

  /**
   * Restores the previous snapshot item insert context.
   * @param previousInstanceId prior context returned by setSnapshotItemInsert
   */
  public static void clearSnapshotItemInsert(Id previousInstanceId) {
    snapshotItemParentId = previousInstanceId;
  }

  /**
   * Checks whether item inserts are authorized for this snapshot instance.
   * @param instanceId item parent
   * @return true while snapshot items are being inserted for this instance
   */
  public static Boolean isSnapshotItemInsert(Id instanceId) {
    return snapshotItemParentId != null && snapshotItemParentId == instanceId;
  }

  /**
   * Marks the checklist instance receiving an authorized ad hoc item.
   * @param instanceId item parent being inserted
   * @return previous ad hoc insert context
   */
  public static Id setAdHocItemInsert(Id instanceId) {
    Id previousInstanceId = adHocItemParentId;
    adHocItemParentId = instanceId;
    return previousInstanceId;
  }

  /**
   * Restores the previous ad hoc insert context.
   * @param previousInstanceId prior context returned by setAdHocItemInsert
   */
  public static void clearAdHocItemInsert(Id previousInstanceId) {
    adHocItemParentId = previousInstanceId;
  }

  /**
   * Checks whether an ad hoc item insert is authorized for this instance.
   * @param instanceId item parent
   * @return true while an authorized add is in progress
   */
  public static Boolean isAdHocItemInsert(Id instanceId) {
    return adHocItemParentId != null && adHocItemParentId == instanceId;
  }

  /**
   * Marks the item currently being written by the authorized editor.
   * @param itemId item ID from the before-update trigger
   * @return previous editor write context
   */
  public static Id setItemEditorWrite(Id itemId) {
    Id previousItemId = editorWriteItemId;
    editorWriteItemId = itemId;
    return previousItemId;
  }

  /**
   * Restores the previous editor write context.
   * @param previousItemId prior context returned by setItemEditorWrite
   */
  public static void clearItemEditorWrite(Id previousItemId) {
    editorWriteItemId = previousItemId;
  }

  /**
   * Checks whether the item is currently being written by the editor.
   * @param itemId item ID from the before-update trigger
   * @return true while the editor is writing this item
   */
  public static Boolean isItemEditorWrite(Id itemId) {
    return editorWriteItemId != null && editorWriteItemId == itemId;
  }
}
