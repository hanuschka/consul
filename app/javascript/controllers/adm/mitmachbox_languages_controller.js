import { Controller } from "@hotwired/stimulus"

// The page to change the languages of a Mitmachbox survey: the chosen ones in
// the order of their keys (2 to 5, German is key 1), the others to add. The
// buttons move a row within or between the two tables; each chosen row sends
// its hidden languages[] field, so the form sends the languages in key order.
// The focus stays on the moved language and a status line says what happened.
export default class extends Controller {
  static targets = ["chosen", "available", "full", "status"]

  static values = { max: Number, moved: String, removed: String }

  up(event) {
    const row = this.row(event)
    const previous = row.previousElementSibling
    if (previous) previous.before(row)
    this.done(row, "up", "down")
  }

  down(event) {
    const row = this.row(event)
    const next = row.nextElementSibling
    if (next) next.after(row)
    this.done(row, "down", "up")
  }

  add(event) {
    const row = this.row(event)
    if (this.chosenRows().length >= this.maxValue) return

    this.chosenTarget.append(row)
    this.done(row, "remove")
  }

  remove(event) {
    const row = this.row(event)
    const position = Number(row.dataset.position)
    const later = this.availableRows().find((other) => Number(other.dataset.position) > position)
    if (later) later.before(row)
    else this.availableTarget.append(row)

    this.refresh()
    this.focus(row, "add")
    this.announce(this.removedValue.replace("%{language}", row.dataset.name))
  }

  // After a move or an add: renumber, keep the focus on the row (on the same
  // button, else the other one where the row hit the top or bottom).
  done(row, ...roles) {
    this.refresh()
    this.focus(row, ...roles)
    this.announce(this.movedValue.replace("%{language}", row.dataset.name)
      .replace("%{key}", this.chosenRows().indexOf(row) + 2))
  }

  refresh() {
    const chosen = this.chosenRows()
    const full = chosen.length >= this.maxValue

    chosen.forEach((row, index) => {
      this.key(row).textContent = index + 2
      this.setChosen(row, true)
      this.button(row, "up").disabled = index === 0
      this.button(row, "down").disabled = index === chosen.length - 1
    })
    this.availableRows().forEach((row) => {
      this.key(row).textContent = ""
      this.setChosen(row, false)
      this.button(row, "add").disabled = full
    })
    this.fullTarget.hidden = !full
  }

  setChosen(row, chosen) {
    this.key(row).hidden = !chosen
    row.querySelector("input[name='languages[]']").disabled = !chosen
    ;["up", "down", "remove"].forEach((role) => { this.button(row, role).hidden = !chosen })
    this.button(row, "add").hidden = chosen
  }

  focus(row, ...roles) {
    const usable = (button) => !button.disabled && !button.hidden
    roles.map((role) => this.button(row, role)).find(usable)?.focus()
  }

  announce(text) {
    this.statusTarget.textContent = text
  }

  row(event) {
    return event.currentTarget.closest("tr")
  }

  key(row) {
    return row.querySelector(".mmb-language-key")
  }

  button(row, role) {
    return row.querySelector(`[data-role='${role}']`)
  }

  chosenRows() {
    return Array.from(this.chosenTarget.rows)
  }

  availableRows() {
    return Array.from(this.availableTarget.rows)
  }
}
