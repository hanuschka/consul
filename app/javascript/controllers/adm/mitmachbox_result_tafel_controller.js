import { Controller } from "@hotwired/stimulus"

// The result board form: a fourth key figure row waits hidden until
// „Kennzahl hinzufügen“; the select below a row copies one of the released
// key figures into it. Empty rows are dropped on the server.
export default class extends Controller {
  static targets = ["row", "add"]

  add() {
    const next = this.rowTargets.find((row) => row.hidden)
    if (next) {
      next.hidden = false
      next.querySelector("input")?.focus()
    }
    if (this.hasAddTarget) this.addTarget.hidden = !this.rowTargets.some((row) => row.hidden)
  }

  takeOver(event) {
    const select = event.currentTarget
    const option = select.selectedOptions[0]
    if (!option || option.value === "") return

    const inputs = select.closest("[data-result-tafel-row]").querySelectorAll("input")
    if (inputs[0]) inputs[0].value = option.dataset.value || ""
    if (inputs[1]) inputs[1].value = option.dataset.label || ""
    select.value = ""
  }
}
