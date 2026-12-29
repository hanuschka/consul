import { Controller } from "@hotwired/stimulus"

// The cross tab picker: the feature to split by never offers the question
// that is being split. The full list of features is kept on connect; every
// change of the question rebuilds the list without it, keeping the chosen
// feature while it is still on offer and falling back to the first one (the
// place) otherwise. Options are removed rather than hidden, so every browser
// leaves them out.
export default class extends Controller {
  static targets = ["question", "by"]

  connect() {
    this.features = Array.from(this.byTarget.options).map((option) => [option.text, option.value])
    this.update()
  }

  update() {
    const chosen = this.byTarget.value
    const offered = this.features.filter(([, value]) => value !== this.questionTarget.value)

    this.byTarget.replaceChildren(...offered.map(([text, value]) => new Option(text, value)))
    this.byTarget.value = offered.some(([, value]) => value === chosen) ? chosen : offered[0]?.[1] ?? ""
  }
}
