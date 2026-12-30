import { LightningElement, api, wire } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getRecordChecklists from "@salesforce/apex/CKR_ChecklistViewerController.getRecordChecklists";
import updateChecklistItem from "@salesforce/apex/CKR_ChecklistViewerController.updateChecklistItem";
import addAdHocItem from "@salesforce/apex/CKR_ChecklistViewerController.addAdHocItem";
import removeAdHocItem from "@salesforce/apex/CKR_ChecklistViewerController.removeAdHocItem";
import { refreshApex } from "@salesforce/apex";

/**
 * Record-page component that renders checklist instances and item work controls.
 */
export default class CkrChecklistViewer extends LightningElement {
  @api recordId;
  @api title = "CheckR Checklist Viewer";
  // Retained for existing Lightning page configurations.
  @api useMockData = false;
  @api showMockDataToggle = false;
  @api mockDataEnabled = false;

  checklists = [];
  isLoading = true;
  loadErrorMessage;
  savingItemIds = {};
  savingChecklistIds = {};
  collapsedChecklistIds = {};
  wiredChecklistsResult;
  selectedItem;
  activeAdHocChecklistId;
  /**
   * Loads checklist data from Apex.
   *
   * @param {object} result wire result from getRecordChecklists
   */
  @wire(getRecordChecklists, { recordId: "$recordId" })
  wiredResponse(result) {
    this.wiredChecklistsResult = result;

    const { data, error } = result;
    this.isLoading = false;

    if (data) {
      this.loadErrorMessage = null;
      this.checklists = this.normalizeChecklists(data.checklists || []);
      return;
    }

    if (error) {
      this.checklists = [];
      this.loadErrorMessage =
        error?.body?.message ||
        error?.message ||
        "Unable to load checklists for this record.";
    }
  }

  /**
   * @returns {string} title shown in the component header
   */
  get cardTitle() {
    return this.title;
  }

  /**
   * @returns {boolean} true when normalized checklist data is available
   */
  get hasChecklists() {
    return this.checklists.length > 0;
  }

  /**
   * @returns {boolean} true when the Apex load failed
   */
  get hasLoadError() {
    return Boolean(this.loadErrorMessage);
  }

  /**
   * @returns {boolean} true when an item details panel should be shown
   */
  get hasSelectedItem() {
    return Boolean(this.selectedItem);
  }

  get selectedItemCompletionStatus() {
    return this.selectedItem.completed ? "Complete" : "Incomplete";
  }

  /**
   * @returns {string} selected item panel title
   */
  get selectedItemTitle() {
    return this.selectedItem?.label || "Checklist Item Details";
  }

  get activeAdHocChecklistSaving() {
    return this.isChecklistSaving(this.activeAdHocChecklistId);
  }

  /**
   * Adds view-only UI state to checklist records returned by Apex.
   *
   * @param {Array<object>} checklists raw checklist summaries
   * @returns {Array<object>} checklist summaries enriched for rendering
   */
  normalizeChecklists(checklists) {
    return checklists.map((checklist) => {
      const checklistIsSaving = this.isChecklistSaving(
        checklist.checklistInstanceId
      );
      const items = checklist.items || [];
      const metrics = this.calculateChecklistMetrics(items);
      return {
        ...checklist,
        contentId: `checklist-content-${checklist.checklistInstanceId}`,
        isOpen: !this.isChecklistCollapsed(checklist.checklistInstanceId),
        toggleIconName: this.isChecklistCollapsed(checklist.checklistInstanceId)
          ? "utility:chevronright"
          : "utility:chevrondown",
        requiredCompletionCountLabel: `${metrics.requiredCompletedCount}/${metrics.requiredItemCount} required`,
        totalCompletionCountLabel: `${metrics.totalCompletedCount}/${metrics.totalItemCount} total`,
        canEditItems: checklist.canEditItems === true,
        isSaving: checklistIsSaving,
        items: items.map((item) => {
          const itemIsSaving = this.isItemSaving(item.checklistItemId);
          const itemIsComplete = this.isItemCompleteForDisplay(item);
          const itemIsDisabled =
            item.canEdit !== true || checklistIsSaving || itemIsSaving;
          const itemCanDelete = item.canDelete === true && !itemIsDisabled;
          const explanationInputType =
            item.explanationInputType === "Picklist" ? "Picklist" : "Text";
          return {
            ...item,
            checkboxValue: this.isItemChecked(item),
            explanationInputType,
            isSaving: itemIsSaving,
            saveStatusText: itemIsSaving ? "Saving changes..." : null,
            isAdHoc: item.isAdHoc === true,
            canEdit: item.canEdit === true,
            isDisabled: itemIsDisabled,
            requiredLabel: item.required ? "REQUIRED" : "OPTIONAL",
            showStatusIcon: itemIsComplete,
            missingExplanation:
              item.checkboxValue === true &&
              item.explanationRequired === true &&
              !item.explanation?.trim(),
            statusIconName: "utility:success",
            statusIconVariant: "success",
            deleteShadeClass: itemCanDelete
              ? "checklist-item__delete-shade"
              : "checklist-item__delete-shade checklist-item__delete-shade_disabled",
            deleteButtonClass: itemCanDelete
              ? "checklist-item__remove"
              : "checklist-item__remove checklist-item__remove_disabled",
            deleteButtonVariant: itemCanDelete
              ? "bare-inverse"
              : "border-filled",
            deleteDisabled: !itemCanDelete,
            deleteTitle: itemCanDelete
              ? "Delete item"
              : item.isAdHoc && item.canDelete !== true
                ? "CheckR Audit Maintenance and item delete access are required"
                : "Delete is disabled on this item",
            rowClass: `checklist-item${itemIsComplete ? " checklist-item_complete" : ""}`,
            labelClass: `checklist-item__label${itemIsComplete ? " checklist-item__label_complete" : ""}`,
            explanationRequired: item.explanationRequired === true,
            explanationPlaceholder: "Enter details...",
            usesTextExplanation: explanationInputType === "Text",
            usesPicklistExplanation: explanationInputType === "Picklist",
            explanationPicklistOptions: this.parsePicklistOptions(
              item.explanationPicklistValues
            )
          };
        })
      };
    });
  }

  /**
   * Calculates visible completion counters for a checklist.
   *
   * @param {Array<object>} items checklist items
   * @returns {object} total and required completion counts
   */
  calculateChecklistMetrics(items) {
    const totalItemCount = items.length;
    const totalCompletedCount = items.filter((item) =>
      this.isItemCompleteForDisplay(item)
    ).length;
    const requiredItems = items.filter((item) => item.required === true);
    const requiredItemCount = requiredItems.length;
    const requiredCompletedCount = requiredItems.filter((item) =>
      this.isItemCompleteForDisplay(item)
    ).length;

    return {
      totalItemCount,
      totalCompletedCount,
      requiredItemCount,
      requiredCompletedCount
    };
  }

  /**
   * Checks whether an item should render as checked.
   *
   * @param {object} item checklist item summary
   * @returns {boolean} true when the checkbox is checked
   */
  isItemChecked(item) {
    return item.checkboxValue === true;
  }

  /**
   * Checks whether an item should render with completed styling.
   *
   * @param {object} item checklist item summary
   * @returns {boolean} true when the item is complete for display purposes
   */
  isItemCompleteForDisplay(item) {
    return item.completed === true;
  }

  /**
   * Checks whether an item currently has a save request in progress.
   *
   * @param {string} itemId checklist item id
   * @returns {boolean} true when the item is saving
   */
  isItemSaving(itemId) {
    return this.savingItemIds[itemId] === true;
  }

  /**
   * Checks whether a checklist currently has an add-item request in progress.
   *
   * @param {string} checklistId checklist instance id
   * @returns {boolean} true when the checklist is saving
   */
  isChecklistSaving(checklistId) {
    return this.savingChecklistIds[checklistId] === true;
  }

  /**
   * Checks whether a checklist section is collapsed.
   *
   * @param {string} checklistId checklist instance id
   * @returns {boolean} true when the checklist is collapsed
   */
  isChecklistCollapsed(checklistId) {
    return this.collapsedChecklistIds[checklistId] === true;
  }

  /**
   * Converts a delimited picklist value string into lightning-combobox options.
   *
   * @param {string} values newline, comma, or semicolon-delimited values
   * @returns {Array<object>} combobox options
   */
  parsePicklistOptions(values) {
    return (values || "")
      .split(/[,\n;]+/)
      .map((value) => value.trim())
      .filter((value) => value)
      .map((value) => ({ label: value, value }));
  }

  /**
   * Finds a checklist item in the currently rendered checklist state.
   *
   * @param {string} itemId checklist item id
   * @returns {object|null} matching item, if present
   */
  findItem(itemId) {
    for (const checklist of this.checklists) {
      const item = (checklist.items || []).find(
        (checklistItem) => checklistItem.checklistItemId === itemId
      );
      if (item) {
        return item;
      }
    }
    return null;
  }

  /**
   * Rebuilds derived UI fields for the current checklist state.
   */
  syncChecklistState() {
    this.checklists = this.normalizeChecklists(this.checklists);
  }

  /**
   * Expands or collapses a checklist section.
   *
   * @param {CustomEvent} event section header click event
   */
  handleToggleChecklistSection(event) {
    const checklistId = event.currentTarget.dataset.checklistId;
    if (!checklistId) {
      return;
    }

    this.collapsedChecklistIds = {
      ...this.collapsedChecklistIds,
      [checklistId]: !this.isChecklistCollapsed(checklistId)
    };
    this.syncChecklistState();
  }

  handleItemChange(event) {
    const { itemId, changes } = event.detail;
    const item = this.findItem(itemId);
    if (item) {
      this.saveChecklistItem({ ...item, ...changes });
    }
  }

  handleOpenItemDetails(event) {
    const item = this.findItem(event.detail);
    if (item) {
      this.selectedItem = { ...item };
    }
  }

  /**
   * Closes the item details quick-action panel.
   */
  handleCloseItemDetails() {
    this.selectedItem = null;
  }

  get detailsDisabled() {
    return (
      this.selectedItem?.canEdit !== true ||
      this.isItemSaving(this.selectedItem.checklistItemId)
    );
  }

  handleDetailsCheckboxChange(event) {
    this.selectedItem = {
      ...this.selectedItem,
      checkboxValue: event.target.checked
    };
  }

  handleDetailsAssigneeChange(event) {
    this.selectedItem = {
      ...this.selectedItem,
      assigneeUserId: event.detail.recordId
    };
  }

  async handleSaveItemDetails() {
    const draft = this.selectedItem;
    if ((await this.saveChecklistItem(draft)) && this.selectedItem === draft) {
      this.selectedItem = null;
    }
  }

  handleCancelAdHoc() {
    this.activeAdHocChecklistId = null;
  }

  /**
   * Opens the ad hoc item composer for a checklist.
   *
   * @param {CustomEvent} event open composer event
   */
  handleOpenAdHocComposer(event) {
    const checklistId =
      event.currentTarget?.dataset?.checklistId ||
      event.target.dataset.checklistId;
    if (!checklistId) {
      return;
    }

    this.activeAdHocChecklistId = checklistId;
  }

  /**
   * Creates an ad hoc checklist item from the active draft.
   *
   * @param {CustomEvent} event add item button event
   * @returns {Promise<void>}
   */
  async handleAddAdHocItem(event) {
    const checklistId = this.activeAdHocChecklistId;
    if (!checklistId || this.isChecklistSaving(checklistId)) {
      return;
    }
    const draft = event.detail;
    if (!draft.label || !draft.label.trim()) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Item Required",
          message: "Enter a label before adding the item.",
          variant: "error"
        })
      );
      return;
    }

    this.savingChecklistIds = {
      ...this.savingChecklistIds,
      [checklistId]: true
    };
    this.syncChecklistState();

    try {
      await addAdHocItem({
        request: {
          checklistInstanceId: checklistId,
          label: draft.label,
          explanationInputType: draft.explanationInputType,
          explanationPicklistValues: draft.explanationPicklistValues || null,
          explanationRequired: draft.explanationRequired === true,
          assigneeUserId: null
        }
      });
      this.activeAdHocChecklistId = null;
      await refreshApex(this.wiredChecklistsResult);
    } catch (error) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Add Item Failed",
          message:
            error?.body?.message || error?.message || "Unable to add the item.",
          variant: "error"
        })
      );
    } finally {
      this.savingChecklistIds = {
        ...this.savingChecklistIds,
        [checklistId]: false
      };
      this.syncChecklistState();
    }
  }

  /**
   * Removes an editable ad hoc checklist item.
   *
   * @param {CustomEvent} event remove item button event
   * @returns {Promise<void>}
   */
  async handleRemoveAdHocItem(event) {
    const itemId = event.detail;
    const item = this.findItem(itemId);
    if (!item || item.canDelete !== true) {
      return;
    }

    this.savingItemIds = {
      ...this.savingItemIds,
      [item.checklistItemId]: true
    };
    this.syncChecklistState();

    try {
      await removeAdHocItem({ checklistItemId: item.checklistItemId });
      await refreshApex(this.wiredChecklistsResult);
    } catch (error) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Remove Item Failed",
          message:
            error?.body?.message ||
            error?.message ||
            "Unable to remove the item.",
          variant: "error"
        })
      );
    } finally {
      this.savingItemIds = {
        ...this.savingItemIds,
        [item.checklistItemId]: false
      };
      this.syncChecklistState();
    }
  }

  /**
   * Persists checklist item answer, explanation, and ad hoc metadata changes.
   *
   * @param {object} item checklist item summary
   * @returns {Promise<void>}
   */
  async saveChecklistItem(item) {
    if (
      !item ||
      item.canEdit !== true ||
      this.isItemSaving(item.checklistItemId)
    ) {
      return false;
    }

    this.savingItemIds = {
      ...this.savingItemIds,
      [item.checklistItemId]: true
    };
    const previous = this.findItem(item.checklistItemId);
    this.replaceItem(item);

    try {
      await updateChecklistItem({
        request: {
          checklistItemId: item.checklistItemId,
          lastModifiedDate: item.lastModifiedDate || null,
          checkboxValue: item.checkboxValue || false,
          explanation: item.explanation || null,
          label: item.isAdHoc ? item.label || null : null,
          explanationInputType: item.isAdHoc
            ? item.explanationInputType || "Text"
            : null,
          explanationPicklistValues:
            item.isAdHoc && item.explanationInputType === "Picklist"
              ? item.explanationPicklistValues || null
              : null,
          explanationRequired: item.isAdHoc
            ? item.explanationRequired === true
            : false,
          assigneeUserId: item.assigneeUserId || null
        }
      });
      await refreshApex(this.wiredChecklistsResult);
      return true;
    } catch (error) {
      if (previous) {
        this.replaceItem(previous);
      }
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Checklist Update Failed",
          message:
            error?.body?.message ||
            error?.message ||
            "Unable to save checklist item.",
          variant: "error"
        })
      );
      return false;
    } finally {
      this.savingItemIds = {
        ...this.savingItemIds,
        [item.checklistItemId]: false
      };
      this.syncChecklistState();
    }
  }

  replaceItem(updatedItem) {
    this.checklists = this.normalizeChecklists(
      this.checklists.map((checklist) => ({
        ...checklist,
        items: checklist.items.map((item) => {
          return item.checklistItemId === updatedItem.checklistItemId
            ? updatedItem
            : item;
        })
      }))
    );
  }
}
