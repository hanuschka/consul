import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dropdownFields", "emailFields", "confirmationFields"]

  connect() {
    this.toggle()
  }

  toggle() {
    const kind = this.element.querySelector("select").value

    // Dropdown and multiple choice (checkbox) both take their choices from the same input.
    const withChoices = kind === "dropdown" || kind === "checkbox"

    this.dropdownFieldsTarget.style.display = withChoices ? "block" : "none"
    this.emailFieldsTarget.style.display = kind === "email" ? "block" : "none"
  }

  toggleConfirmation(event) {
    this.confirmationFieldsTarget.style.display = event.target.checked ? "block" : "none"
  }
}
