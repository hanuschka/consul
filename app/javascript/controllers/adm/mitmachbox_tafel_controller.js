import { Controller } from "@hotwired/stimulus"

// The style cards of the board form: only some styles have room for a picture,
// so the picture choice gives way to a note for the others. The collapsed
// style section names the chosen style. The platform draws every card in a
// browser of its own, so the cards load one after another once the section is
// open, not all at once. A chosen but unsaved style shows its card in the
// preview until the saved style is chosen again. A tab rendered by a POST
// (draft, refusal) carries the tab's own address, which replaces the POST's in
// the address bar.
export default class extends Controller {
  static targets = ["style", "pictureField", "noPicture", "styleLabel", "card", "preview", "previewNote"]
  static values = { url: String }

  connect() {
    if (this.urlValue) window.history.replaceState(window.history.state, "", this.urlValue)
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
    this.showStyleInPreview(selected)
  }

  showStyleInPreview(selected) {
    if (!this.hasPreviewTarget || !selected) return

    const preview = this.previewTarget
    preview.dataset.savedSrc ||= preview.getAttribute("src")
    const card = selected.closest(".kern-form-check")?.querySelector("img[data-src]")
    const unsaved = !selected.defaultChecked && card
    const src = unsaved ? (card.getAttribute("src") || card.dataset.src) : preview.dataset.savedSrc

    if (preview.getAttribute("src") !== src) {
      preview.parentElement.hidden = false
      preview.parentElement.nextElementSibling.hidden = true
      preview.src = src
    }
    this.previewNoteTargets.forEach((note) => { note.hidden = !unsaved })
  }
}
