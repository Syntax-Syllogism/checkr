import { LightningElement, api } from "lwc";

export default class CkrChecklistItemRow extends LightningElement {
  @api item;

  handleCheckboxChange(event) {
    this.changeItem({ checkboxValue: event.target.checked });
  }

  handleExplanationPicklistChange(event) {
    this.changeItem({ explanation: event.detail.value });
  }

  handleExplanationBlur(event) {
    if (event.target.value !== (this.item.explanation ?? "")) {
      this.changeItem({ explanation: event.target.value });
    }
  }

  handleOpenItemDetails() {
    this.dispatchEvent(
      new CustomEvent("opendetails", { detail: this.item.checklistItemId })
    );
  }

  handleRemoveAdHocItem() {
    this.dispatchEvent(
      new CustomEvent("removeitem", { detail: this.item.checklistItemId })
    );
  }

  changeItem(changes) {
    if (!this.item.isDisabled) {
      this.dispatchEvent(
        new CustomEvent("itemchange", {
          detail: { itemId: this.item.checklistItemId, changes }
        })
      );
    }
  }
}
