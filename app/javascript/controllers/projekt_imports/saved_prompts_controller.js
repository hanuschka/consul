import { Controller } from "@hotwired/stimulus"

// Saved import prompts. Picking one copies its text into the instructions field
// (fill) or into the chat message at the caret (insert); being a copy, editing
// the field never changes the saved prompt, and deleting the prompt leaves the
// imports that used it as they were. Saving goes over fetch so the half-filled
// import form around the field is not thrown away by a page load.
//
// The pickers list names only and fetch the text of the prompt picked, so an
// import page does not carry the text of every saved prompt.
export default class extends Controller {
  static targets = [
    "select", "field", "dialog", "nameField", "nameInput", "error", "errorText", "status",
    "saveButton", "undoButton"
  ]

  static values = {
    createUrl: String,
    csrf: String,
    savedMessage: String,
    emptyBodyMessage: String,
    requestFailedMessage: String,
    appliedMessage: String,
    restoredMessage: String,
    loadFailedMessage: String
  }

  connect() {
    this.bodies = new Map()
    this.pickCount = 0
  }

  async fill() {
    const option = this.selectedOption()

    if (!option) {
      this.cancelPendingPick()
      return
    }

    const body = await this.bodyFor(option)

    if (body === null) return

    const previousValue = this.fieldTarget.value
    this.fieldTarget.value = body
    this.announceFieldChange()
    this.offerUndo(previousValue, option.textContent)
  }

  async insert() {
    const option = this.selectedOption()
    this.selectTarget.value = ""

    if (!option) return

    const body = await this.bodyFor(option)

    if (body === null) return

    const field = this.fieldTarget
    field.focus()
    field.setRangeText(body, field.selectionStart, field.selectionEnd, "end")
    this.announceFieldChange()
  }

  undoFill() {
    this.fieldTarget.value = this.previousValue
    this.selectTarget.value = ""
    this.announceFieldChange()
    this.showStatus(this.restoredMessageValue)
    this.fieldTarget.focus()
  }

  // Typing makes the offered undo stale: it would throw the new text away.
  fieldEdited(event) {
    if (event.target !== this.fieldTarget) return

    this.showStatus("")
  }

  openSaveDialog() {
    this.showStatus("")

    if (this.fieldTarget.value.trim() === "") {
      this.showStatus(this.emptyBodyMessageValue)
      this.fieldTarget.focus()
      return
    }

    this.showError("")
    this.nameInputTarget.value = ""
    this.dialogTarget.showModal()
    this.nameInputTarget.focus()
  }

  closeSaveDialog() {
    this.dialogTarget.close()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.closeSaveDialog()
  }

  // The field sits inside the import form, so Enter would submit the import.
  // An Enter that confirms an input method's candidate is still typing.
  nameKeydown(event) {
    if (event.key !== "Enter" || event.isComposing) return

    event.preventDefault()
    this.save()
  }

  async save() {
    if (this.saving) return

    this.saving = true
    this.saveButtonTarget.disabled = true
    this.showError("")

    try {
      const response = await fetch(this.createUrlValue, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-CSRF-Token": this.csrfValue
        },
        body: JSON.stringify({
          projekt_import_prompt: {
            name: this.nameInputTarget.value,
            body: this.fieldTarget.value
          }
        })
      })
      const data = await response.json().catch(() => ({}))

      // A request without access is redirected to an HTML page, which fetch
      // follows and reports as ok.
      if (!response.ok || response.redirected) {
        this.showError((data.errors || []).join(" ") || this.requestFailedMessageValue)
        this.nameInputTarget.focus()
        return
      }

      this.addOption(data)
      this.dialogTarget.close()
      this.showStatus(this.savedMessageValue.replace("%{name}", () => data.name))
    } catch (_error) {
      this.showError(this.requestFailedMessageValue)
    } finally {
      this.saving = false
      this.saveButtonTarget.disabled = false
    }
  }

  selectedOption() {
    const option = this.selectTarget.selectedOptions[0]

    if (!option || option.value === "") return null

    return option
  }

  // Resolves to null when a later pick overtook this one, so a slow answer
  // never overwrites the prompt the admin picked last.
  async bodyFor(option) {
    const pick = ++this.pickCount
    const url = option.dataset.url

    if (this.bodies.has(url)) {
      this.setLoading(false)
      return this.bodies.get(url)
    }

    this.setLoading(true)

    try {
      const body = await this.fetchBody(url)
      this.bodies.set(url, body)

      return pick === this.pickCount ? body : null
    } catch (_error) {
      if (pick === this.pickCount) this.loadFailed()

      return null
    } finally {
      if (pick === this.pickCount) this.setLoading(false)
    }
  }

  // Picking "no prompt" while a text is on its way must not let it land.
  cancelPendingPick() {
    this.pickCount += 1
    this.setLoading(false)
  }

  async fetchBody(url) {
    const response = await fetch(url, {
      credentials: "same-origin",
      headers: { Accept: "application/json" }
    })

    if (!response.ok) throw new Error(`Loading the prompt failed with ${response.status}`)

    const data = await response.json()

    return data.body
  }

  loadFailed() {
    this.selectTarget.value = ""
    this.showStatus(this.loadFailedMessageValue)
  }

  // Read-only while the text is on its way, so nothing typed meanwhile is
  // overwritten when it lands.
  setLoading(loading) {
    this.fieldTarget.readOnly = loading
    this.fieldTarget.setAttribute("aria-busy", loading ? "true" : "false")
  }

  addOption(prompt) {
    const option = document.createElement("option")
    option.value = prompt.id
    option.textContent = prompt.name
    option.dataset.url = prompt.url

    this.bodies.set(prompt.url, prompt.body)
    this.selectTarget.append(option)
    this.selectTarget.value = String(prompt.id)
  }

  offerUndo(previousValue, name) {
    this.showStatus(this.appliedMessageValue.replace("%{name}", () => name))

    if (previousValue.trim() === "" || previousValue === this.fieldTarget.value) return

    this.previousValue = previousValue
    this.undoButtonTarget.hidden = false
  }

  // Lets listeners on the field (the chat's auto-resize) react to the change.
  announceFieldChange() {
    this.fieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  showStatus(message) {
    if (this.hasStatusTarget) this.statusTarget.textContent = message
    if (this.hasUndoButtonTarget) this.undoButtonTarget.hidden = true
  }

  showError(message) {
    const invalid = message !== ""

    this.errorTextTarget.textContent = message
    this.errorTarget.hidden = !invalid
    this.nameFieldTarget.classList.toggle("kern-form-input--error", invalid)
    this.nameInputTarget.classList.toggle("kern-form-input__input--error", invalid)
    this.nameInputTarget.setAttribute("aria-invalid", invalid ? "true" : "false")
  }
}
