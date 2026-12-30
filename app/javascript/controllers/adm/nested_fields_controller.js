import { Controller } from "@hotwired/stimulus"

// Adds and removes nested records in /adm forms. Where the entries carry a position
// (a hidden input marked data-nested-field-position), they can also be moved up and down,
// and the position inputs follow the order on screen.
export default class extends Controller {
  static targets = ["container", "template", "status"]
  static values = { prepend: Boolean, movedMessage: String }

  connect() {
    this.updateMoveButtons()
  }

  add(event) {
    event.preventDefault()

    const content = this.templateTarget.innerHTML
    const time = new Date().getTime()
    const newContent = content.replace(/NEW_RECORD/g, time)

    this.containerTarget.insertAdjacentHTML(this.prependValue ? "afterbegin" : "beforeend", newContent)

    const entries = this.entries()
    const added = this.prependValue ? entries[0] : entries[entries.length - 1]
    this.renumber()
    this.updateMoveButtons()
    added?.querySelector("input:not([type='hidden']), textarea, select")?.focus()
  }

  remove(event) {
    event.preventDefault()

    const wrapper = event.currentTarget.closest("[data-nested-field]")
    if (!wrapper) return
    if (event.params.confirm && !window.confirm(event.params.confirm)) return

    const destroyInput = wrapper.querySelector("input[name*='_destroy']")

    if (destroyInput) {
      destroyInput.value = "1"
      wrapper.classList.add("d-none")
    } else {
      wrapper.remove()
    }

    this.updateMoveButtons()
  }

  moveUp(event) {
    this.move(event, -1)
  }

  moveDown(event) {
    this.move(event, 1)
  }

  move(event, step) {
    event.preventDefault()

    const wrapper = event.currentTarget.closest("[data-nested-field]")
    const entries = this.visibleEntries()
    const index = entries.indexOf(wrapper)
    const neighbour = entries[index + step]
    if (index < 0 || !neighbour) return

    if (step < 0) {
      neighbour.before(wrapper)
    } else {
      neighbour.after(wrapper)
    }

    this.renumber()
    this.updateMoveButtons()
    this.keepFocus(wrapper, step < 0 ? "up" : "down")
    this.announce(index + step + 1, entries.length)
  }

  // Positions start at 1 in the order on screen, removed entries included, so no two
  // entries share a position. Forms without position inputs are left alone.
  renumber() {
    this.entries().forEach((entry, index) => {
      const input = entry.querySelector("[data-nested-field-position]")
      if (input) input.value = index + 1
    })
  }

  updateMoveButtons() {
    const entries = this.visibleEntries()

    entries.forEach((entry, index) => {
      const up = entry.querySelector("[data-nested-field-move='up']")
      const down = entry.querySelector("[data-nested-field-move='down']")
      if (up) up.disabled = index === 0
      if (down) down.disabled = index === entries.length - 1
    })
  }

  // The pressed button may just have become disabled (first or last place): focus then moves
  // to the other arrow of the same entry, so keyboard users stay where they were.
  keepFocus(wrapper, direction) {
    const opposite = direction === "up" ? "down" : "up"
    const same = wrapper.querySelector(`[data-nested-field-move='${direction}']`)
    const other = wrapper.querySelector(`[data-nested-field-move='${opposite}']`)
    const target = same && !same.disabled ? same : other

    target?.focus()
  }

  announce(position, count) {
    if (!this.hasStatusTarget || !this.movedMessageValue) return

    this.statusTarget.textContent = this.movedMessageValue
      .replace("%{position}", position)
      .replace("%{total}", count)
  }

  entries() {
    return Array.from(this.containerTarget.querySelectorAll(":scope > [data-nested-field]"))
  }

  visibleEntries() {
    return this.entries().filter((entry) => !entry.classList.contains("d-none"))
  }
}
