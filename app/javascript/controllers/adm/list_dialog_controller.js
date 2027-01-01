import { Controller } from "@hotwired/stimulus"

// The dialog of a list in which rows are changed. An edit link loads its form into the Turbo Frame
// inside, which opens the dialog; a saved form closes it. The list stays as it is behind it.
export default class extends Controller {
  static targets = ["form"]

  disconnect() {
    if (this.element.open) this.element.close()
  }

  show() {
    if (!this.element.open) this.element.showModal()
  }

  // The editor puts its link and image panels at the end of the page, where an open dialog covers them.
  moveEditorPanels() {
    const panels = document.querySelector("body > .ck-body-wrapper")
    if (panels && this.hasEditor) this.element.append(panels)
  }

  submitted({ detail }) {
    if (detail.success) this.close()
  }

  close() {
    this.element.close()
  }

  // A click beside the dialog must not throw away a text somebody is writing.
  backdrop({ target }) {
    if (target === this.element && !this.hasEditor) this.close()
  }

  // Emptied, so that the same row can be opened again and never shows an old state.
  reset() {
    this.formTarget.removeAttribute("src")
    this.formTarget.replaceChildren()
  }

  get hasEditor() {
    return this.formTarget.querySelector("[data-controller~='ckeditor']") !== null
  }
}
