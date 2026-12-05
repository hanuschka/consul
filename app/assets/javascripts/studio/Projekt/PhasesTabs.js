// The phase bar of a project page in the studio: behind the button on each tab stands the menu
// of the phase (Pages::Projekts::PhaseMenuComponent) with what a manager does with it: hide or
// show, make it the phase the page opens with, notify, edit, move, delete. The menus stand in
// the bar beside the line of tabs, so a menu finds its tab through the id of the phase.
// A tab is dragged to its new place; the entries "move left" and "move right" in the menu do the
// same without a mouse.
App.Studio.Projekt.PhasesTabs = {
  initialized: false,
  justDragged: false,
  initialize() {
    if (!this.initialized) {
      this.initEventListeners();
      this.initialized = true;
    }

    this.initSortable();
  },

  // --- Dragging a tab (Tobias, 05.12.2026: "ziehen bitte") ---

  initSortable() {
    const $list = $(".js-phase-tabs.-with-admin-controls .js-phases-list");

    if ($list.length === 0 || $list.data("ui-sortable")) return;

    const list = $list[0];

    $list.sortable({
      axis: "x",
      items: "> .js-projekt-phase-tab",
      cancel: ".js-phase-menu-button",
      distance: 6,
      tolerance: "pointer",
      forcePlaceholderSize: true,
      placeholder: "phase-tab--placeholder",
      scrollSensitivity: 60,
      scrollSpeed: 20,
      start: () => {
        this.closeMenu();
        list.classList.add("-dragging");
      },
      stop: () => {
        list.classList.remove("-dragging");
        this.justDragged = true;
      },
      update: () => {
        this.saveOrder(list);
        if (App.PhaseTabs) App.PhaseTabs.update();
      }
    });

    list.addEventListener("mousedown", () => {
      this.justDragged = false;
      // The user view of the studio shows the page as a citizen sees it: nothing moves there.
      $list.sortable("option", "disabled", document.body.classList.contains("-preview-mode"));
    }, true);

    // The click that ends a drag opens no phase.
    list.addEventListener("click", (e) => {
      if (!this.justDragged) return;

      this.justDragged = false;
      e.preventDefault();
      e.stopPropagation();
    }, true);
  },

  initEventListeners() {
    const $document = $(document);

    $document.on("click", ".js-phase-menu-button", this.toggleMenu.bind(this));
    $document.on("keydown", ".js-phase-menu-button", this.openMenuWithArrow.bind(this));
    $document.on("keydown", ".js-phase-menu", this.handleMenuKeydown.bind(this));
    $document.on("click", ".js-phase-menu-link", () => this.closeMenu());
    $document.on("click", this.closeMenuOnOutsideClick.bind(this));
    $(window).on("resize", () => this.closeMenu());
    // The line of tabs scrolls sideways: the menu follows its button.
    document.addEventListener("scroll", (e) => {
      if (e.target.classList && e.target.classList.contains("js-phases-list")) this.positionMenu();
    }, true);

    $document.on("click", ".js-toggle-projekt-phase-visibility-button", this.toggleProjektPhaseActiveState.bind(this));
    $document.on("click", ".js-toggle-projekt-phase-default", this.toggleProjektPhaseDefaultState.bind(this));
    $document.on("click", ".js-move-projekt-phase", this.moveProjektPhase.bind(this));
    $document.on("click", ".js-delete-projekt-phase", this.deleteProjektPhase.bind(this));
    $document.on("click", ".js-send-notifications-for-projekt-phase", this.sendNotificationsForProjektPhase.bind(this));
  },

  // --- The menu ---

  openedMenu() {
    return document.querySelector(".js-phase-menu:not([hidden])");
  },

  buttonOf(menu) {
    return document.getElementById(menu.getAttribute("aria-labelledby"));
  },

  tabOf(menu) {
    return document.getElementById(`filter-subnav-${menu.dataset.projektPhaseId}`);
  },

  menuItems(menu) {
    return Array.from(menu.querySelectorAll(".js-phase-menu-item"));
  },

  disabled(item) {
    return item.getAttribute("aria-disabled") === "true";
  },

  toggleMenu(e) {
    const button = e.currentTarget;

    if (button.getAttribute("aria-expanded") === "true") {
      this.closeMenu();
    } else {
      this.openMenu(button);
    }
  },

  openMenuWithArrow(e) {
    if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;

    e.preventDefault();
    this.openMenu(e.currentTarget, e.key === "ArrowUp");
  },

  openMenu(button, fromEnd = false) {
    const menu = document.getElementById(button.getAttribute("aria-controls"));

    this.closeMenu();

    if (!menu) return;

    menu.hidden = false;
    button.setAttribute("aria-expanded", "true");
    this.updateMoveItems(menu);
    this.positionMenu();

    const items = this.menuItems(menu);
    items[fromEnd ? items.length - 1 : 0].focus();
  },

  closeMenu(returnFocus = false) {
    const menu = this.openedMenu();

    if (!menu) return;

    const button = this.buttonOf(menu);

    menu.hidden = true;

    if (button) {
      button.setAttribute("aria-expanded", "false");
      if (returnFocus) button.focus();
    }
  },

  closeMenuOnOutsideClick(e) {
    if (!this.openedMenu() || e.target.closest(".js-phase-menu, .js-phase-menu-button")) return;

    this.closeMenu();
  },

  // Below its button, inside the bar. A button scrolled out of the line takes its menu along.
  positionMenu() {
    const menu = this.openedMenu();

    if (!menu) return;

    const button = this.buttonOf(menu);
    const bar = menu.closest(".js-phase-tabs");
    const list = bar.querySelector(".js-phases-list").getBoundingClientRect();
    const box = button.getBoundingClientRect();

    if (box.right < list.left || box.left > list.right) {
      this.closeMenu();
      return;
    }

    const barBox = bar.getBoundingClientRect();
    const left = Math.min(box.right - barBox.left - menu.offsetWidth, barBox.width - menu.offsetWidth);

    menu.style.left = `${Math.max(left, 0)}px`;
  },

  // Arrow keys, Home and End move from entry to entry, Escape closes and returns to the button.
  handleMenuKeydown(e) {
    const menu = e.currentTarget;
    const items = this.menuItems(menu);
    const index = items.indexOf(document.activeElement);
    let target = null;

    if (e.key === "ArrowDown") {
      target = items[(index + 1) % items.length];
    } else if (e.key === "ArrowUp") {
      target = items[(index - 1 + items.length) % items.length];
    } else if (e.key === "Home") {
      target = items[0];
    } else if (e.key === "End") {
      target = items[items.length - 1];
    } else if (e.key === "Escape") {
      e.preventDefault();
      this.closeMenu(true);
      return;
    } else if (e.key === "Tab") {
      this.closeMenu();
      return;
    } else {
      return;
    }

    e.preventDefault();
    target.focus();
  },

  setLabel(item, text) {
    item.querySelector(".js-phase-menu-label").textContent = text;
  },

  // --- What the entries do ---

  toggleProjektPhaseActiveState(e) {
    const item = e.currentTarget;
    const tab = this.tabOf(item.closest(".js-phase-menu"));

    tab.classList.toggle("-deactivated");

    const active = !tab.classList.contains("-deactivated");
    const icon = item.querySelector("i");

    icon.classList.toggle("fa-eye", !active);
    icon.classList.toggle("fa-eye-slash", active);
    this.setLabel(item, active ? item.dataset.hideTitle : item.dataset.showTitle);
    this.closeMenu(true);

    $.ajax({
      url: `/adm/projekts/phases/${tab.dataset.projektPhaseId}/toggle_active`,
      type: "PATCH",
      dataType: "json"
    });
  },

  showDefaultState(item, isDefault) {
    const icon = item.querySelector("i");

    icon.classList.toggle("fa-thumbtack", !isDefault);
    icon.classList.toggle("fa-gem", isDefault);
    this.setLabel(item, isDefault ? item.dataset.unsetDefaultTitle : item.dataset.makeDefaultTitle);
  },

  toggleProjektPhaseDefaultState(e) {
    const item = e.currentTarget;
    const tab = this.tabOf(item.closest(".js-phase-menu"));
    const phaseId = tab.dataset.projektPhaseId;

    tab.classList.toggle("-default-phase");

    const isDefault = tab.classList.contains("-default-phase");

    // Only one phase opens the page.
    document.querySelectorAll(".js-projekt-phase-tab.-default-phase").forEach((other) => {
      if (other !== tab) other.classList.remove("-default-phase");
    });
    document.querySelectorAll(".js-toggle-projekt-phase-default").forEach((other) => {
      this.showDefaultState(other, other === item && isDefault);
    });
    this.closeMenu(true);

    $.ajax({
      url: `/adm/projekts/${App.Studio.Projekt.getCurrentProjektId()}/update_default_phase`,
      type: "PATCH",
      dataType: "json",
      data: {
        projekt_phase_id: phaseId,
        projekt_phase: {
          default_phase: isDefault
        }
      }
    });
  },

  // The first phase cannot move further left, the last one not further right.
  updateMoveItems(menu) {
    const tab = this.tabOf(menu);

    menu.querySelectorAll(".js-move-projekt-phase").forEach((item) => {
      const neighbour = Number(item.dataset.direction) < 0 ? tab.previousElementSibling : tab.nextElementSibling;

      if (neighbour) {
        item.removeAttribute("aria-disabled");
      } else {
        item.setAttribute("aria-disabled", "true");
      }
    });
  },

  // One place per click; the menu stays open, so a phase moves several places in a row.
  moveProjektPhase(e) {
    const item = e.currentTarget;

    if (this.disabled(item)) return;

    const menu = item.closest(".js-phase-menu");
    const tab = this.tabOf(menu);
    const list = tab.parentElement;

    if (Number(item.dataset.direction) < 0) {
      tab.previousElementSibling.before(tab);
    } else {
      tab.nextElementSibling.after(tab);
    }

    this.saveOrder(list);
    this.showTab(list, tab);
    this.updateMoveItems(menu);
    this.positionMenu();

    if (this.disabled(item)) {
      menu.querySelector(".js-move-projekt-phase:not([aria-disabled])").focus();
    }
  },

  showTab(list, tab) {
    const margin = 48;
    const listBox = list.getBoundingClientRect();
    const tabBox = tab.getBoundingClientRect();

    if (tabBox.left < listBox.left + margin) {
      list.scrollLeft -= listBox.left + margin - tabBox.left;
    } else if (tabBox.right > listBox.right - margin) {
      list.scrollLeft += tabBox.right - (listBox.right - margin);
    }

    if (App.PhaseTabs) App.PhaseTabs.update();
  },

  saveOrder(list) {
    const ids = Array.from(list.querySelectorAll(".js-projekt-phase-tab")).map((tab) => tab.dataset.projektPhaseId);

    $.ajax({
      url: `/adm/projekts/${App.Studio.Projekt.getCurrentProjektId()}/phases/reorder`,
      type: "PATCH",
      dataType: "json",
      contentType: "application/json",
      data: JSON.stringify({
        tree: ids.map((id) => ({ id }))
      })
    });
  },

  deleteProjektPhase(e) {
    const item = e.currentTarget;

    if (this.disabled(item)) return;

    const menu = item.closest(".js-phase-menu");
    const tab = this.tabOf(menu);
    const phaseName = tab.querySelector(".js-projekt-phase-title").innerText;
    const deleteConfirmed = confirm(`Möchten Sie die Phase ${phaseName} wirklich löschen?`)

    if (!deleteConfirmed) return;

    this.closeMenu();
    tab.remove();
    menu.remove();

    if (App.PhaseTabs) App.PhaseTabs.update();

    $.ajax({
      url: `/adm/projekts/phases/${menu.dataset.projektPhaseId}`,
      type: "DELETE",
      dataType: "json"
    });
  },

  sendNotificationsForProjektPhase(e) {
    const menu = e.currentTarget.closest(".js-phase-menu");
    const phaseName = this.tabOf(menu).querySelector(".js-projekt-phase-title").innerText;
    const sendConfirmed = confirm(`Möchten Sie wirklich Benachrichtigungen für die Phase ${phaseName} senden?`)

    this.closeMenu(true);

    if (!sendConfirmed) return;

    $.ajax({
      url: `/adm/projekts/phases/${menu.dataset.projektPhaseId}/send_notifications`,
      type: "POST",
      dataType: "json"
    });
  },
};
