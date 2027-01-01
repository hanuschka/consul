import { Controller } from "@hotwired/stimulus"

// Says below a group of radio buttons what the chosen one leads to, taken from its data-hint.
export default class extends Controller {
  static targets = ["text"]

  connect() {
    this.refresh()
  }

  refresh() {
    const chosen = this.element.querySelector("input[type=radio]:checked")

    this.textTarget.textContent = (chosen && chosen.dataset.hint) || ""
  }
}
