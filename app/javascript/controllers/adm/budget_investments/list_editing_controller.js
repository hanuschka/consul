import { Controller } from "@hotwired/stimulus"

// Changing proposals in the list of budget proposals: keeps the ticked proposals while staff move
// through the pages of the list, and shows the form of one row or of the selection in a dialog.
export default class extends Controller {
  static targets = ["box", "pageBox", "bar", "count", "all", "dialog", "form"]
  static values = { countText: String, allText: String }

  initialize() {
    this.selected = new Set()
    this.allQuery = null
  }

  disconnect() {
    if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close()
  }

  // The list comes in a Turbo Frame, so every page, search or filter brings new boxes.
  boxTargetConnected(box) {
    box.checked = this.allSelected || this.selected.has(box.value)
    this.scheduleRender()
  }

  // "All results" only holds for the search and filters it was chosen for.
  pageBoxTargetConnected() {
    if (this.allSelected && this.allQuery !== this.listQuery()) this.clear()
    this.scheduleRender()
  }

  toggle({ target }) {
    if (this.allSelected) {
      this.allQuery = null
      this.boxTargets.forEach((box) => this.remember(box))
    } else {
      this.remember(target)
    }
    this.render()
  }

  togglePage({ target }) {
    this.allQuery = null
    this.boxTargets.forEach((box) => {
      box.checked = target.checked
      this.remember(box)
    })
    this.render()
  }

  selectAll() {
    this.selected.clear()
    this.allQuery = this.listQuery()
    this.boxTargets.forEach((box) => { box.checked = true })
    this.render()
  }

  clear() {
    this.selected.clear()
    this.allQuery = null
    this.boxTargets.forEach((box) => { box.checked = false })
    this.render()
  }

  remember(box) {
    if (box.checked) {
      this.selected.add(box.value)
    } else {
      this.selected.delete(box.value)
    }
  }

  // The button says which form the selection is for.
  editSelection({ params: { url } }) {
    const query = new URLSearchParams(this.allSelected ? this.allQuery : "")

    if (this.allSelected) {
      query.set("all", "1")
    } else {
      query.set("investment_ids", [...this.selected].join(","))
    }
    query.set("shown_ids", this.boxTargets.map((box) => box.value).join(","))

    this.bulk = true
    this.formTarget.src = `${url}?${query}`
  }

  show() {
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
  }

  // The editor puts its link and image panels at the end of the page, where an open dialog covers them.
  moveEditorPanels() {
    const panels = document.querySelector("body > .ck-body-wrapper")
    if (panels && this.hasEditor) this.dialogTarget.append(panels)
  }

  submitted({ detail }) {
    if (!detail.success) return

    const bulk = this.bulk
    this.close()
    if (!bulk) return

    this.clear()
    if (this.hasPageBoxTarget) this.pageBoxTarget.focus()
  }

  close() {
    this.dialogTarget.close()
  }

  // A click beside the dialog must not throw away a text somebody is writing.
  backdrop({ target }) {
    if (target === this.dialogTarget && !this.hasEditor) this.close()
  }

  // Emptied, so that the same row can be opened again and never shows an old state.
  reset() {
    this.bulk = false
    this.formTarget.removeAttribute("src")
    this.formTarget.replaceChildren()
  }

  get hasEditor() {
    return this.formTarget.querySelector("[data-controller~='ckeditor']") !== null
  }

  get allSelected() {
    return this.allQuery !== null
  }

  get total() {
    return this.hasPageBoxTarget ? Number(this.pageBoxTarget.dataset.total) : 0
  }

  listQuery() {
    const frame = this.hasPageBoxTarget ? this.pageBoxTarget.closest("turbo-frame") : null
    const url = new URL((frame && frame.src) || window.location.href, window.location.origin)
    url.searchParams.delete("page")

    return url.searchParams.toString()
  }

  scheduleRender() {
    if (this.renderScheduled) return

    this.renderScheduled = true
    queueMicrotask(() => {
      this.renderScheduled = false
      this.render()
    })
  }

  render() {
    const boxes = this.boxTargets
    const checked = boxes.filter((box) => box.checked).length
    const count = this.allSelected ? this.total : this.selected.size

    if (this.hasPageBoxTarget) {
      this.pageBoxTarget.checked = boxes.length > 0 && checked === boxes.length
      this.pageBoxTarget.indeterminate = checked > 0 && checked < boxes.length
      this.pageBoxTarget.disabled = boxes.length === 0
    }

    this.barTarget.hidden = count === 0
    this.countTarget.textContent = this.countTextValue.replace("%{count}", count)
    this.allTarget.textContent = this.allTextValue.replace("%{count}", this.total)
    this.allTarget.hidden = this.allSelected || checked < boxes.length || this.total <= boxes.length
  }
}
