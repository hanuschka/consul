import { Controller } from "@hotwired/stimulus"
import { BoxScreen } from "../../lib/mitmachbox/box_screen"

export default class extends Controller {
  static targets = ["screen", "input", "key"]

  static values = {
    fontsUrl: String,
    screen: String,
    question: Object,
    step: Number,
    total: Number,
    missing: Boolean,
    // The box's language of this run: the version's language codes (German
    // first), the code shown, the platform's screen texts per language
    // ({ lang: { key: text } }). The question carries its current texts per
    // language (prompts / labels). Changing the language reloads the run, so
    // the controller only draws the one it is given.
    languages: Array,
    language: { type: String, default: "de" },
    uiTexts: Object,
    // The closing screen's second line in the test run, which saves nothing.
    thanksNote: String
  }

  connect() {
    this.box = new BoxScreen({
      canvas: this.screenTarget,
      fontsUrl: this.fontsUrlValue,
      language: this.languageValue,
      languages: this.hasLanguagesValue ? this.languagesValue : null,
      uiTexts: this.uiTextsValue
    })
    this.updateKeys()

    if (this.screenValue === "welcome") {
      this.box.welcome()
    } else if (this.screenValue === "thanks") {
      this.box.thanks(this.thanksNoteValue || null)
    } else {
      this.box.question({
        question: this.questionValue,
        step: this.stepValue,
        total: this.totalValue,
        selection: this.currentSelection(),
        missing: this.missingValue
      })
    }
  }

  disconnect() {
    this.box?.destroy()
  }

  select() {
    this.updateKeys()
    this.box.select(this.currentSelection())
  }

  focus() {
    this.inputTargets.forEach((input, i) => {
      const focused = input === document.activeElement && input.matches(":focus-visible")
      this.keyTargets[i]?.classList.toggle("is-focused", focused)
    })
  }

  currentSelection() {
    return this.inputTargets.map((input) => input.checked)
  }

  updateKeys() {
    const selection = this.currentSelection()
    this.keyTargets.forEach((key, i) => key.classList.toggle("is-down", !!selection[i]))
  }
}
