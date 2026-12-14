import { Controller } from "@hotwired/stimulus"

// The duplicate protection form: shows each dependent part (the stage under
// "Bestätigung", the counting of unconfirmed answers) only while one of the
// levels in its data-show-for is chosen.
export default class extends Controller {
  static targets = ["dependent"]

  connect() {
    this.toggle()
  }

  toggle() {
    const level = this.element.querySelector("input[name=duplicate_protection]:checked")?.value

    this.dependentTargets.forEach((element) => {
      element.hidden = !element.dataset.showFor.split(" ").includes(level)
    })
  }
}
