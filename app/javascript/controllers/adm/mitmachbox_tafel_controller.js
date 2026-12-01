import { Controller } from "@hotwired/stimulus"

// The style cards of the board form: only some styles have room for a picture,
// so the picture choice gives way to a note for the others. The collapsed
// style section names the chosen style.
export default class extends Controller {
  static targets = ["style", "pictureField", "noPicture", "styleLabel"]

  connect() {
    this.togglePicture()
  }

  togglePicture() {
    const selected = this.styleTargets.find((radio) => radio.checked)
    const allowed = selected?.dataset.picture === "true"

    this.pictureFieldTargets.forEach((element) => { element.hidden = !allowed })
    this.noPictureTargets.forEach((element) => { element.hidden = allowed })
    if (selected?.dataset.label) {
      this.styleLabelTargets.forEach((element) => { element.textContent = selected.dataset.label })
    }
  }
}
