import { Controller } from "@hotwired/stimulus"

// A rating scale is never shuffled: random answers hide, and untick, as soon
// as the question type turns into a rating.
export default class extends Controller {
  static targets = ["type", "randomOptions"]

  connect() {
    this.toggle()
  }

  toggle() {
    if (!this.hasTypeTarget || !this.hasRandomOptionsTarget) return

    const rating = this.typeTarget.value === "rating"
    this.randomOptionsTarget.hidden = rating
    if (!rating) return

    this.randomOptionsTarget.querySelectorAll("input[type=checkbox]").forEach(checkbox => {
      checkbox.checked = false
    })
  }
}
