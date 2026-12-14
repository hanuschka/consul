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

  // „Aus ‚Zahlen für Grafiken und Texte‘ übernehmen“: fills the board's
  // fields with the figures saved on the press page. Nothing is saved; the
  // header stays, the press page has none.
  fromPress(event) {
    let press
    try {
      press = JSON.parse(event.currentTarget.dataset.press || "{}")
    } catch {
      return
    }

    const form = this.element
    const setField = (name, value) => {
      const field = form.querySelector(`[name="result_tafel[${name}]"]`)
      if (field && typeof value === "string") field.value = value
    }
    setField("headline", press.headline)
    setField("dank", press.dank)
    setField("naechste_schritte", press.naechste_schritte)

    const figures = Array.isArray(press.kennzahlen) ? press.kennzahlen : []
    this.rowTargets.forEach((row, index) => {
      const figure = figures[index] || {}
      const inputs = row.querySelectorAll("input")
      if (inputs[0]) inputs[0].value = figure.value || ""
      if (inputs[1]) inputs[1].value = figure.label || ""
      if (index < figures.length) row.hidden = false
    })
    if (this.hasAddTarget) this.addTarget.hidden = !this.rowTargets.some((row) => row.hidden)

    form.querySelector('[name="result_tafel[headline]"]')?.focus()
  }
}
