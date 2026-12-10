import { Controller } from "@hotwired/stimulus"

// The key figures card: rows beyond the filled ones wait hidden; „Zahl
// hinzufügen“ shows the next one, „Entfernen“ empties a row and hides it.
// Empty rows are dropped on the server, so a hidden row sends nothing.
export default class extends Controller {
  static targets = ["row", "add"]

  add() {
    const next = this.rowTargets.find((row) => row.hidden)
    if (next) {
      next.hidden = false
      next.querySelector("input")?.focus()
    }
    this.toggleAdd()
  }

  remove(event) {
    const row = event.currentTarget.closest("[data-mitmachbox-insights-row]")
    row.querySelectorAll("input").forEach((input) => { input.value = "" })
    if (this.rowTargets.filter((element) => !element.hidden).length > 1) row.hidden = true
    this.toggleAdd()
  }

  toggleAdd() {
    if (this.hasAddTarget) this.addTarget.hidden = !this.rowTargets.some((row) => row.hidden)
  }
}
