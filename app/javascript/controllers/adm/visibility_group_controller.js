import { Controller } from "@hotwired/stimulus"

const SUBGROUP_SELECTOR = ".evaluation-visibility-subgroup"
const CHECKBOX_SELECTOR = "[data-adm--visibility-group-target='checkbox']"
const NO_CHOICE_SELECTOR = "[data-adm--visibility-group-target='choice'][value='none']"

export default class extends Controller {
  static targets = ["checkbox", "bulk", "groupBulk"]

  connect() {
    this.updateLabels()
  }

  updateLabels() {
    if (this.hasBulkTarget) {
      this.applyLabel(this.bulkTarget, this.checkboxTargets)
    }

    this.groupBulkTargets.forEach((button) => {
      this.applyLabel(button, this.groupCheckboxes(button))
    })
  }

  toggleAll(event) {
    event.preventDefault()
    this.switchAll(this.element, this.checkboxTargets)
  }

  toggleGroup(event) {
    event.preventDefault()
    this.switchAll(event.currentTarget.closest(SUBGROUP_SELECTOR), this.groupCheckboxes(event.currentTarget))
  }

  switchAll(container, checkboxes) {
    const turnAllOn = !this.allChecked(checkboxes)

    this.setChecked(checkboxes, turnAllOn)
    if (!turnAllOn) this.clearChoices(container)
  }

  // Which version visitors see is chosen by hand, but switching everything off
  // leaves nothing of it public.
  clearChoices(container) {
    container?.querySelectorAll(NO_CHOICE_SELECTOR).forEach((radio) => {
      if (radio.checked) return

      radio.checked = true
      radio.dispatchEvent(new Event("change", { bubbles: true }))
    })
  }

  setChecked(checkboxes, turnAllOn) {
    checkboxes.forEach((checkbox) => {
      if (checkbox.checked === turnAllOn) return
      if (turnAllOn && this.hasOwnSwitch(checkbox)) return

      checkbox.checked = turnAllOn
      checkbox.dispatchEvent(new Event("change", { bubbles: true }))
    })
    this.updateLabels()
  }

  applyLabel(button, checkboxes) {
    button.textContent = this.allChecked(checkboxes) ? button.dataset.onLabel : button.dataset.offLabel
  }

  groupCheckboxes(button) {
    const subgroup = button.closest(SUBGROUP_SELECTOR)
    if (!subgroup) return []

    return Array.from(subgroup.querySelectorAll(CHECKBOX_SELECTOR))
  }

  allChecked(checkboxes) {
    const together = checkboxes.filter((checkbox) => !this.hasOwnSwitch(checkbox))

    return together.length > 0 && together.every((checkbox) => checkbox.checked)
  }

  // Published only by its own switch, but switched off together with the others.
  hasOwnSwitch(checkbox) {
    return checkbox.hasAttribute("data-adm--visibility-group-own-switch")
  }
}
