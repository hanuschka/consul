import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "inputWrapper", "preview", "previewImage", "actions", "destroy", "creditsInput"]
  static values = { autoSubmit: Boolean }

  triggerInput() {
    this.inputTarget.click()
  }

  change() {
    const file = this.inputTarget.files[0]
    if (!file) return

    if (this.hasDestroyTarget) {
      this.destroyTarget.value = "false"
    }

    if (!this.previewTarget.classList.contains("d-none")) this.clearCredits()

    if (this.autoSubmitValue) {
      this.element.closest("form").requestSubmit()
      return
    }

    const reader = new FileReader()
    reader.onload = (e) => {
      this.previewImageTarget.src = e.target.result
      this.previewTarget.classList.remove("d-none")
      this.inputWrapperTarget.classList.add("d-none")
    }
    reader.readAsDataURL(file)
  }

  remove() {
    if (this.hasDestroyTarget) {
      this.destroyTarget.value = "1"
    }
    this.inputTarget.value = ""
    this.clearCredits()
    this.previewTarget.classList.add("d-none")
    this.inputWrapperTarget.classList.remove("d-none")

    if (this.autoSubmitValue) {
      this.element.closest("form").requestSubmit()
    }
  }

  // A credit names the author of one picture, so it does not move on to the next one.
  clearCredits() {
    if (this.hasCreditsInputTarget) this.creditsInputTarget.value = ""
  }
}
