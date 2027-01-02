import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { answerId: String, message: String }

  confirm(event) {
    if (this.answerUnsaved() && !window.confirm(this.messageValue)) event.preventDefault()
  }

  answerUnsaved() {
    const answer = document.getElementById(this.answerIdValue)
    if (!answer) return false

    const fileChosen = Array.from(answer.querySelectorAll("input[type=file]")).some((input) => input.files.length > 0)

    return fileChosen || Array.from(answer.querySelectorAll("textarea[id]")).some((field) => this.textChanged(field))
  }

  textChanged(field) {
    const editor = window.App?.HTMLEditor?.instances?.[field.id]
    if (!editor) return false

    return this.plainText(editor.getData()) !== this.plainText(field.defaultValue)
  }

  plainText(html) {
    return new DOMParser().parseFromString(html, "text/html").body.textContent.replace(/\s+/g, "")
  }
}
