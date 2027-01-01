import { Controller } from "@hotwired/stimulus"

// Changing proposals in the list of budget proposals: keeps the ticked proposals while staff move
// through the pages of the list, and opens the form for the selection in the dialog of the list.
export default class extends Controller {
  static targets = ["box", "pageBox", "bar", "count", "all", "form"]
  static values = { countText: String, allText: String }

  initialize() {
    this.selected = new Set()
    this.allQuery = null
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

  submitted({ detail }) {
    if (!detail.success || !this.bulk) return

    this.bulk = false
    this.clear()
    if (this.hasPageBoxTarget) this.pageBoxTarget.focus()
  }

  dialogClosed() {
    this.bulk = false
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
