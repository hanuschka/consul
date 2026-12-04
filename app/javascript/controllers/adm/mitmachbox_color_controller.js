import { Controller } from "@hotwired/stimulus"

// A colour picker next to the hex field it fills. The hex field is the one
// that is sent; a value the picker cannot show is left to the platform.
// Without a colour a hatched "keine" (empty target) stands in for the picker,
// which would show black; a click on it opens the picker.
const HEX = /^#[0-9a-f]{6}$/i

export default class extends Controller {
  static targets = ["picker", "text", "empty"]

  pick() {
    this.textTarget.value = this.pickerTarget.value
    this.textTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  type() {
    const value = this.textTarget.value.trim()

    if (value === "") {
      this.show(false)
    } else if (HEX.test(value)) {
      this.pickerTarget.value = value.toLowerCase()
      this.show(true)
    }
  }

  choose() {
    this.show(true)
    try {
      this.pickerTarget.showPicker()
    } catch {
      this.pickerTarget.click()
    }
  }

  show(set) {
    if (!this.hasEmptyTarget) return

    this.pickerTarget.hidden = !set
    this.emptyTarget.hidden = set
  }
}
