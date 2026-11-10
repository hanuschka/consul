import { Controller } from "@hotwired/stimulus"

// A colour picker next to the hex field it fills. The hex field is the one
// that is sent; a value the picker cannot show is left to the platform.
const HEX = /^#[0-9a-f]{6}$/i

export default class extends Controller {
  static targets = ["picker", "text"]

  pick() {
    this.textTarget.value = this.pickerTarget.value
  }

  type() {
    const value = this.textTarget.value.trim()

    if (HEX.test(value)) this.pickerTarget.value = value.toLowerCase()
  }
}
