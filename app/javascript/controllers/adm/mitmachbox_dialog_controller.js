import { Controller } from "@hotwired/stimulus"

// Native <dialog> that hosts the Mitmachbox test run (a lazy Turbo Frame).
// The element itself carries the controller, so the trigger button lives
// elsewhere on the page and is found through aria-controls.
export default class extends Controller {
  static targets = ["frame"]

  connect() {
    this.initialSrc = this.hasFrameTarget ? this.frameTarget.getAttribute("src") : null
    this.open = this.open.bind(this)
    this.triggers = this.element.id
      ? Array.from(document.querySelectorAll(`[aria-controls="${this.element.id}"]`))
      : []

    this.triggers.forEach((trigger) => trigger.addEventListener("click", this.open))
  }

  disconnect() {
    this.triggers.forEach((trigger) => trigger.removeEventListener("click", this.open))
    this.triggers = []
  }

  open() {
    if (!this.element.open) this.element.showModal()
  }

  close() {
    this.element.close()
  }

  // A click on the backdrop targets the <dialog> itself; clicks on its content
  // target a descendant.
  backdrop(event) {
    if (event.target === this.element) this.close()
  }

  // Next time the dialog opens, the test run starts from its welcome screen
  // again: stepping inside the frame moved its src away from the initial URL.
  reset() {
    if (this.hasFrameTarget && this.initialSrc) this.frameTarget.src = this.initialSrc
  }
}
