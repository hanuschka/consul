import { Controller } from "@hotwired/stimulus"

// The print order dialog: shows the net total for the chosen quantity. The unit
// price is the platform's (in cents); the platform's answer is the price that
// counts, this is only the preview of it.
export default class extends Controller {
  static targets = ["quantity", "total"]

  static values = { unitPrice: Number, template: String }

  connect() {
    this.update()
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
}
