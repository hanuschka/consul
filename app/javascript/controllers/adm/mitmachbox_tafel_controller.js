import { Controller } from "@hotwired/stimulus"

// The style cards of the board form: only some styles have room for a picture,
// so the picture choice gives way to a note for the others. The collapsed
// style section names the chosen style. The platform draws every card in a
// browser of its own, so the cards load one after another once the section is
// open, not all at once.
export default class extends Controller {
  static targets = ["style", "pictureField", "noPicture", "styleLabel", "card"]

  connect() {
    this.togglePicture()
    this.loadCards()
  }

  async loadCards() {
    if (this.loadingCards || !this.cardTargets[0]?.closest("details")?.open) return

    this.loadingCards = true
    for (const image of this.cardTargets) {
      if (image.getAttribute("src")) continue

      const loaded = await this.loadCard(image, image.dataset.src) ||
        await this.loadCard(image, `${image.dataset.src}&retry=1`)
      if (!loaded) {
        image.hidden = true
        if (image.nextElementSibling) image.nextElementSibling.hidden = false
      }
    }
    this.loadingCards = false
  }

  loadCard(image, src) {
    return new Promise((resolve) => {
      image.onload = () => resolve(true)
      image.onerror = () => resolve(false)
      image.src = src
    })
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
