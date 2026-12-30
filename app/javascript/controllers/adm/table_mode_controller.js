import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "adm-table-mode"
const MODE_CLASS = "adm-table-mode"

// Gives the lists in /adm the full width of the window. The class sits on <html>, which Turbo keeps
// between pages; the layout sets it before the first paint. What it changes is in _table_mode.scss.
export default class extends Controller {
  toggle() {
    const active = document.documentElement.classList.toggle(MODE_CLASS)

    try {
      localStorage.setItem(STORAGE_KEY, active ? "on" : "off")
    } catch (e) {
      // Without storage the mode lasts until the page is reloaded.
    }
  }
}
