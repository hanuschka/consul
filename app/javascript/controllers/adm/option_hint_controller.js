import { Controller } from "@hotwired/stimulus"

// Says below a select what the chosen option leads to, taken from the data-hint of the option.
export default class extends Controller {
  static targets = ["select", "text"]

  connect() {
    this.refresh()
  }

  refresh() {
    const [option] = this.selectTarget.selectedOptions

    this.textTarget.textContent = (option && option.dataset.hint) || ""
  }
}
