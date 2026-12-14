import { Controller } from "@hotwired/stimulus"

// A form whose request the platform answers only after a paid or slow step
// (the DHL return label: a second request would buy a second label). Once the
// form is sent, the submit button is disabled and shows the busy text. The form
// posts without Turbo, so data-turbo-submits-with does not apply. A refusal
// comes back as a freshly rendered page with the button enabled; a page restored
// from the back/forward cache is enabled again here.
export default class extends Controller {
  static targets = ["submit"]

  static values = { busyText: String }

  connect() {
    this.restore = (event) => {
      if (event.persisted) this.enable()
    }
    window.addEventListener("pageshow", this.restore)
  }

  disconnect() {
    window.removeEventListener("pageshow", this.restore)
  }

  // The submit event fires only once the browser's own checks passed. Disabling
  // the button here does not stop this submission, only a second one.
  disable() {
    this.submitTargets.forEach((button) => {
      const label = button.querySelector(".kern-label:not(.material-symbols-outlined)")

      if (label && this.busyTextValue) {
        button.dataset.idleText = label.textContent
        label.textContent = this.busyTextValue
      }
      button.disabled = true
      button.setAttribute("aria-busy", "true")
    })
  }

  enable() {
    this.submitTargets.forEach((button) => {
      const label = button.querySelector(".kern-label:not(.material-symbols-outlined)")

      if (label && button.dataset.idleText !== undefined) {
        label.textContent = button.dataset.idleText
        delete button.dataset.idleText
      }
      button.disabled = false
      button.removeAttribute("aria-busy")
    })
  }
}
