import { Controller } from "@hotwired/stimulus"

const WINDOW_MARGIN = 8;

export default class extends Controller {
  static values = { column: String, keepEmpty: Boolean }
  static targets = [ "filterMenu", "searchInput", "dateFromInput", "dateToInput" ]

  connect() {
    this.frame = this.element.closest("turbo-frame");
    this.url = new URL(this.frame?.src || window.location, window.location.origin);
  }

  disconnect() {
    this.stopFollowingHeader();
  }

  toggleFilterMenu(event) {
    event.stopPropagation();
    event.preventDefault();

    const closed = this.filterMenuTarget.classList.toggle("d-none");

    if (closed) {
      this.stopFollowingHeader();
    } else {
      this.placeFilterMenu();
      window.addEventListener("scroll", this.placeFilterMenu, { capture: true, passive: true });
      window.addEventListener("resize", this.placeFilterMenu);
    }
  }

  // The table scrolls sideways and would cut the menu off. Fixed to the window it lies above
  // the table, follows its column and stays inside the window as long as the column is in view.
  placeFilterMenu = () => {
    const menu = this.filterMenuTarget;
    const header = this.element.getBoundingClientRect();
    menu.style.position = "fixed";
    menu.style.maxHeight = `calc(100vh - ${2 * WINDOW_MARGIN}px)`;
    menu.style.overflowY = "auto";

    const { clientWidth, clientHeight } = document.documentElement;
    const furthestLeft = Math.max(WINDOW_MARGIN, clientWidth - menu.offsetWidth - WINDOW_MARGIN);
    const furthestDown = Math.max(WINDOW_MARGIN, clientHeight - menu.offsetHeight - WINDOW_MARGIN);
    menu.style.left = `${Math.min(Math.max(WINDOW_MARGIN, header.left), furthestLeft)}px`;
    menu.style.top = `${Math.min(header.bottom, furthestDown)}px`;
  }

  stopFollowingHeader() {
    window.removeEventListener("scroll", this.placeFilterMenu, { capture: true });
    window.removeEventListener("resize", this.placeFilterMenu);
  }

  selectFilterOption(event) {
    const paramName = `${this.columnValue}[]`;

    const selectedOptions = Array.from(
      this.element.querySelectorAll(`input:checked`)
    ).map(input => input.value);

    this.url.searchParams.delete(paramName);
    selectedOptions.forEach(value => {
      this.url.searchParams.append(paramName, value);
    });
    if (selectedOptions.length === 0 && this.keepEmptyValue) {
      this.url.searchParams.append(paramName, "");
    }
  }

  applyFilter() {
    if (this.hasSearchInputTarget) {
      this.setOrDeleteParam(this.searchInputTarget.name, this.searchInputTarget.value.trim());
    }

    if (this.hasDateFromInputTarget) {
      this.setOrDeleteParam(this.dateFromInputTarget.name, this.dateFromInputTarget.value);
    }

    if (this.hasDateToInputTarget) {
      this.setOrDeleteParam(this.dateToInputTarget.name, this.dateToInputTarget.value);
    }

    if (this.frame) {
      this.frame.src = this.url.toString();
    } else {
      window.location.href = this.url.toString();
    }
  }

  setOrDeleteParam(name, value) {
    if (value && value !== "") {
      this.url.searchParams.set(name, value);
    } else {
      this.url.searchParams.delete(name);
    }
  }
}
