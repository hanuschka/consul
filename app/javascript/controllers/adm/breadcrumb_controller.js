import { Controller } from "@hotwired/stimulus"

// Keeps the breadcrumb of /adm on one line, with every visible entry readable.
// Entries that do not fit move into the "…" menu: first the middle ones from
// the left. When a visible entry would still become too narrow to read, the
// current page is kept for screen readers only (the page title right below
// names it), then the first entry moves into the menu. The direct parent
// always stays.
export default class extends Controller {
  static targets = ["item", "overflow", "menuItem"]

  // Narrower than this, a shortened label no longer reads as a name.
  static minimumLabelWidth = 80

  connect() {
    this.fit = this.fit.bind(this)
    this.observer = new ResizeObserver(() => this.scheduleFit())
    this.observer.observe(this.element)
    if (document.fonts) document.fonts.ready.then(() => this.scheduleFit())
    this.fit()
  }

  disconnect() {
    if (this.observer) this.observer.disconnect()
    cancelAnimationFrame(this.frame)
  }

  scheduleFit() {
    cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(this.fit)
  }

  fit() {
    this.reset()

    // Middle entries go first, measured at their full width.
    this.element.classList.add("is-measuring")
    for (const item of this.itemsWithRole("middle")) {
      if (!this.overflows()) break

      this.collapse(item)
    }
    this.element.classList.remove("is-measuring")

    // First entry, parent and current page may now shrink. Once one of them
    // gets too narrow to read, the current page leaves the visible line (the
    // page title right below names it), then the first entry moves into the
    // menu. If that frees enough room, the current page comes back.
    const current = this.itemsWithRole("current")[0]
    const canHideCurrent = current && this.itemsWithRole("parent").length > 0
    if (canHideCurrent && this.cramped()) current.classList.add("is-sr-only")

    this.itemsWithRole("first").forEach((item) => {
      if (this.cramped()) this.collapse(item)
    })

    if (canHideCurrent && current.classList.contains("is-sr-only")) {
      current.classList.remove("is-sr-only")
      if (this.cramped()) current.classList.add("is-sr-only")
    }

    this.markShortenedLabels()
  }

  cramped() {
    const shrinking = ["first", "parent", "current"]
      .flatMap((role) => this.itemsWithRole(role))
      .filter((item) => !item.hidden && !item.classList.contains("is-sr-only"))

    return this.overflows() || shrinking.some((item) => this.tooNarrow(item))
  }

  reset() {
    this.itemTargets.forEach((item) => {
      item.hidden = false
      item.classList.remove("is-sr-only")
    })
    this.menuItemTargets.forEach((entry) => { entry.hidden = true })
    if (this.hasOverflowTarget) this.overflowTarget.hidden = true
  }

  collapse(item) {
    item.hidden = true
    this.overflowTarget.hidden = false
    this.menuItemTargets
      .filter((entry) => entry.dataset.breadcrumbIndex === item.dataset.breadcrumbIndex)
      .forEach((entry) => { entry.hidden = false })
  }

  itemsWithRole(role) {
    return this.itemTargets.filter((item) => item.dataset.breadcrumbRole === role)
  }

  overflows() {
    const visible = [...this.element.children].filter((child) => {
      return !child.hidden && !child.classList.contains("is-sr-only")
    })
    const last = visible[visible.length - 1]
    if (!last) return false

    return last.getBoundingClientRect().right > this.element.getBoundingClientRect().right + 1
  }

  tooNarrow(item) {
    const label = item.querySelector(".breadcrumb-label")
    if (!label) return false

    return this.isShortened(label) && label.clientWidth < this.constructor.minimumLabelWidth
  }

  isShortened(label) {
    return label.scrollWidth > label.clientWidth + 1
  }

  // A shortened entry shows its full name on hover and keyboard focus.
  markShortenedLabels() {
    this.itemTargets.forEach((item) => {
      const label = item.querySelector(".breadcrumb-label")
      if (!label) return

      const entry = label.parentElement
      if (!item.hidden && this.isShortened(label)) {
        entry.dataset.fullName = label.textContent.trim()
      } else {
        delete entry.dataset.fullName
      }
    })
  }
}
