import { Controller } from "@hotwired/stimulus"

// Live "n von m Zeichen" counter for a board text. The limit is the platform's
// (rendered from content_limits); going over it is shown, never blocked: the
// platform's preview and print check say what does not fit.
export default class extends Controller {
  static targets = ["input", "output"]

  static values = { max: Number, template: String }

  connect() {
    this.update()
  }

  update() {
    if (!this.hasOutputTarget) return

    // Characters, as the platform counts them (not UTF-16 units).
    const count = Array.from(this.inputTarget.value).length

    this.outputTarget.textContent = this.templateValue
      .replace("%{count}", count)
      .replace("%{max}", this.maxValue)
    this.outputTarget.style.color = count > this.maxValue ? "var(--kern-color-feedback-danger)" : ""
  }
}
