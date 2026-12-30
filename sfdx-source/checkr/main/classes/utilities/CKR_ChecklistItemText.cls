/**
 * Shared text comparison and explanation type helpers for checklist items.
 */
public inherited sharing class CKR_ChecklistItemText {
  /**
   * Compares item text case-sensitively, including missing values.
   * @param previous stored text
   * @param current incoming text
   * @return true when the text changed
   */
  public static Boolean textChanged(String previous, String current) {
    return previous == null ? current != null : !previous.equals(current);
  }

  /**
   * Normalizes missing and unknown explanation types to text.
   * @param explanationInputType type value supplied by the item or request
   * @return Picklist for picklist items, or Text otherwise
   */
  public static String normalizeExplanationInputType(
    String explanationInputType
  ) {
    return explanationInputType == 'Picklist' ? 'Picklist' : 'Text';
  }
}
