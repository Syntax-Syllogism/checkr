import { LightningElement, api } from "lwc";

const explanationTypes = [
  { label: "Text", value: "Text" },
  { label: "Picklist", value: "Picklist" }
];

export default class CkrAdHocComposer extends LightningElement {
  @api saving = false;

  label = "";
  explanationInputType = "Text";
  explanationRequired = false;
  picklistOptions = [];
  picklistOptionDraft = "";
  explanationTypes = explanationTypes;

  get showPicklistOptions() {
    return this.explanationInputType === "Picklist";
  }

  get addButtonLabel() {
    return this.saving ? "Adding..." : "Add Item";
  }

  handleAdHocDraftChange(event) {
    const field = event.currentTarget.dataset.fieldName;
    this[field] =
      field === "explanationRequired"
        ? event.target.checked
        : (event.detail?.value ?? event.target.value);
  }

  handlePicklistOptionKeydown(event) {
    if (event.key === "Enter") {
      event.preventDefault();
      this.handleAddPicklistOption();
    }
  }

  handleAddPicklistOption() {
    const value = this.picklistOptionDraft.trim();
    if (!value) {
      return;
    }
    if (
      !this.picklistOptions.some(
        (option) => option.toLowerCase() === value.toLowerCase()
      )
    ) {
      this.picklistOptions = [...this.picklistOptions, value];
    }
    this.picklistOptionDraft = "";
  }

  handleRemovePicklistOption(event) {
    this.picklistOptions = this.picklistOptions.filter(
      (option) => option !== event.target.name
    );
  }

  handleCancelAdHoc() {
    this.dispatchEvent(new CustomEvent("cancel"));
  }

  handleAddAdHocItem() {
    this.dispatchEvent(
      new CustomEvent("additem", {
        detail: {
          label: this.label,
          explanationInputType: this.explanationInputType,
          explanationPicklistValues: this.showPicklistOptions
            ? this.picklistOptions.join("\n")
            : null,
          explanationRequired: this.explanationRequired
        }
      })
    );
  }
}
