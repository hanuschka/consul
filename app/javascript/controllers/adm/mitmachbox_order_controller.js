import { Controller } from "@hotwired/stimulus"

// The print order dialog: shows the net total for the chosen quantity. The unit
// price is the platform's (in cents); the platform's answer is the price that
// counts, this is only the preview of it.
//
// The platform renders the print file before it answers, so the order takes a
// while: the submit button is disabled once the form is sent (the form posts
// without Turbo, so data-turbo-submits-with does not apply). A refusal comes
// back as a freshly rendered page with the button enabled; a page restored from
// the back/forward cache is enabled again here.
export default class extends Controller {
  static targets = ["quantity", "total", "submit"]

  static values = { unitPrice: Number, template: String }

  connect() {
    this.update()
    this.restore = (event) => {
      if (event.persisted) this.enable()
    }
    window.addEventListener("pageshow", this.restore)
  }

  disconnect() {
    window.removeEventListener("pageshow", this.restore)
  }

  update() {
    if (!this.hasTotalTarget) return

    const quantity = Number.parseInt(this.quantityTarget.value, 10)
    if (!(quantity >= 1 && quantity <= 10)) {
      this.totalTarget.textContent = ""
      return
    }

    const formatter = new Intl.NumberFormat("de-DE", { style: "currency", currency: "EUR" })
    const amount = formatter.format((quantity * this.unitPriceValue) / 100)

    this.totalTarget.textContent = this.templateValue.replace("%{amount}", amount)
  }

  // The submit event fires only once the browser's own checks passed. Disabling
  // the button here does not stop this submission, only a second one.
  disable() {
    this.submitTargets.forEach((button) => {
      button.disabled = true
      button.setAttribute("aria-busy", "true")
    })
  }

  enable() {
    this.submitTargets.forEach((button) => {
      button.disabled = false
      button.removeAttribute("aria-busy")
    })
  }
}
