/**
 * Formats and validates checklist item modification timestamps for the viewer.
 */
public inherited sharing class CKR_ChecklistViewerItemTimestamp {
  /**
   * Formats a record modification time as a stable GMT ISO-8601 timestamp.
   * @param lastModified stored modification time
   * @return ISO-8601 timestamp with milliseconds, or null when absent
   */
  public static String formatLastModifiedDate(Datetime lastModified) {
    return lastModified == null
    ? null
    : lastModified.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
  }

  /**
   * Rejects updates based on a missing or outdated record modification time.
   * @param itemRecord stored item carrying the current modification time
   * @param requestedLastModifiedDate timestamp supplied by the editor
   */
  public static void validateLastModifiedDate(
    CKR_ChecklistInstanceItem__c itemRecord,
    String requestedLastModifiedDate
  ) {
    String currentLastModifiedDate =
      formatLastModifiedDate(itemRecord.LastModifiedDate);
    if (
      String.isBlank(requestedLastModifiedDate)
      || currentLastModifiedDate == null
      || !currentLastModifiedDate.equals(requestedLastModifiedDate)
    ) {
      String message =
        'This item changed since you opened it. Refresh the page and try again.';
      AuraHandledException failure = new AuraHandledException(message);
      failure.setMessage(message);
      throw failure;
    }
  }
}
