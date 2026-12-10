import { Controller } from "@hotwired/stimulus"

// Asks before a page with unsaved changes of one form is left: a link, another
// form of the page (draft, upload, a choice that saves at once), a reload or
// closing the tab. The form's fields may sit outside it (form attribute), so a
// field counts by the form it belongs to. A page rendered with values the
// server does not have yet (a draft, a refused save) starts as changed.
export default class extends Controller {
  static values = { form: String, dirty: Boolean, message: String }

  change(event) {
    if (event.target.form?.id === this.formValue) this.dirtyValue = true
  }

  submit(event) {
    if (!this.dirtyValue || event.defaultPrevented) return

    if (event.target.id === this.formValue) {
      this.dirtyValue = false
    } else if (!window.confirm(this.messageValue)) {
      event.preventDefault()
      event.stopImmediatePropagation()
    } else {
      this.dirtyValue = false
    }
  }

  visit(event) {
    if (!this.dirtyValue) return

    if (window.confirm(this.messageValue)) {
      this.dirtyValue = false
    } else {
      event.preventDefault()
    }
  }

  leave(event) {
    if (!this.dirtyValue) return

    event.preventDefault()
    event.returnValue = ""
  }
}
