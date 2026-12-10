(function() {
  "use strict";

  // The head of a list (Resources::List::ToolbarComponent): the switch of the map above
  // the list, the chosen filters in the bar and, on a phone, the filter box of the page
  // as a sheet from the bottom. What is chosen stays in the filter box
  // (Sidebar::FilterBoxComponent): the head only shows it and presses its controls.
  var PHONE = "(max-width: 750px)";
  var IN_SHEET = "-in-sheet";
  var SHEET_OPEN = "-open";
  var PAGE_LOCK = "-list-filter-sheet-open";
  var STUCK_GAP = 8;
  var STUCK = "-stuck";
  var BOX_ID = "list-filter-box";
  var MORE_ITEM = "js-list-filter-more-item";
  var CHOSEN = ".js-sidebar-checkbox-filter:checked, .js-sidebar-radio-filter:checked";

  App.ListToolbar = {
    initialized: false,
    phone: null,
    sheetOpen: false,
    // The list came anew while the sheet was open.
    changedInSheet: false,
    chipFocus: null,
    stuckFrame: null,
    fitFrame: null,

    initialize: function() {
      if (!this.initialized) {
        $(document).on("click", ".js-list-map-switch", this.switchMap.bind(this));
        $(document).on("click", ".js-list-filter-chip", this.removeFilter.bind(this));
        $(document).on("click", ".js-list-filter-more", this.showFilters.bind(this));
        $(document).on("click", ".js-list-filter-reset", this.resetFilters.bind(this));
        $(document).on("click", ".js-list-filter-button", this.openSheet.bind(this));
        $(document).on("click", ".js-list-filter-sheet-close, .js-list-filter-backdrop", this.closeSheet.bind(this));
        $(document).on("keydown", this.handleKeydown.bind(this));
        // Turbolinks keeps a copy of the page: without the open sheet.
        $(document).on("turbolinks:before-cache", this.dropSheet.bind(this));

        this.phone = window.matchMedia(PHONE);

        if (this.phone.addEventListener) {
          this.phone.addEventListener("change", this.refresh.bind(this));
        } else if (this.phone.addListener) {
          this.phone.addListener(this.refresh.bind(this));
        }

        window.addEventListener("scroll", this.markStuckSoon.bind(this), { passive: true });
        window.addEventListener("resize", this.markStuckSoon.bind(this));
        window.addEventListener("resize", this.fitChipsSoon.bind(this));

        // The chips are measured in the font of the page, which may come after them.
        if (document.fonts && document.fonts.ready) {
          document.fonts.ready.then(this.fitChipsSoon.bind(this));
        }

        this.initialized = true;
      }

      this.refresh();
    },

    // After the page, the list or a phase tab came anew.
    refresh: function() {
      var self = this;
      var sheetBox = null;

      document.querySelectorAll(".js-list-head").forEach(function(head) {
        var box = self.filterBox(head);

        self.writeChips(head, box);
        self.offerSheet(head, box);
        sheetBox = sheetBox || box;
      });

      if (this.sheetOpen && sheetBox && this.phone.matches) {
        this.changedInSheet = true;
        this.showSheet(sheetBox);
      } else {
        this.dropSheet();
      }

      this.markStuck();

      // A bar at the bottom of a phone that came with a phase tab.
      App.MobileFixedBottomActionComponentCustom.initialize();
    },

    markStuckSoon: function() {
      if (!this.stuckFrame) {
        this.stuckFrame = window.requestAnimationFrame(this.markStuck.bind(this));
      }
    },

    // Marks the heads whose bar has reached the place where it stays in view: a bar that
    // hangs on the head of a phase is a card of its own from there on (_phase_head.scss).
    markStuck: function() {
      var self = this;

      this.stuckFrame = null;

      document.querySelectorAll(".js-list-head").forEach(function(head) {
        var bar = self.stickyBar(head);
        var place = bar ? parseFloat(window.getComputedStyle(bar).top) : NaN;

        head.classList.toggle(STUCK, !isNaN(place) && bar.getBoundingClientRect().top <= place + 0.5);
      });
    },

    // The filter box that belongs to the list of this head: in the columns the head stands
    // in, or in the columns that follow it.
    filterBox: function(head) {
      var row = head.closest(".flex-layout") || head.parentElement;

      return row ? row.querySelector(".sidebar .filter-box") : null;
    },

    // [{ name, control }, ...]: what is chosen in the box, and the control that takes the
    // choice back (the ticked box itself, or the row "all" of a dot list).
    chosen: function(box) {
      var choices = [];

      box.querySelectorAll(CHOSEN)
        .forEach(function(input) {
          if (input.type !== "radio") {
            choices.push({ name: App.ListToolbar.nameOf(input), control: input });
            return;
          }

          var group = input.closest("[data-identifier]");
          var allValue = group && group.getAttribute("data-all-value");

          if (allValue === null || input.value === allValue) {
            return;
          }

          var all = Array.prototype.filter.call(group.querySelectorAll(".js-sidebar-radio-filter"), function(radio) {
            return radio.value === allValue;
          })[0];

          if (all) {
            choices.push({ name: App.ListToolbar.nameOf(input), control: all });
          }
        });

      return choices;
    },

    nameOf: function(input) {
      var label = input.labels && input.labels[0];

      if (!label) {
        return input.value;
      }

      var text = label.querySelector(".filter-chip--text, .filter-check--text, .filter-toggle--text");

      return (text || label).textContent.replace(/\s+/g, " ").trim();
    },

    writeChips: function(head, box) {
      var list = head.querySelector(".js-list-filter-chips");
      var reset = head.querySelector(".js-list-filter-reset");

      if (!list || !reset) {
        return;
      }

      var choices = box ? this.chosen(box) : [];

      list.textContent = "";

      choices.forEach(function(choice) {
        var item = document.createElement("li");
        var chip = document.createElement("button");
        var name = document.createElement("span");
        var cross = document.createElement("i");

        chip.type = "button";
        chip.className = "list-toolbar--chip js-list-filter-chip";
        chip.setAttribute("aria-label", list.getAttribute("data-remove-label").replace("{name}", choice.name));
        chip.listFilterControl = choice.control;
        name.textContent = choice.name;
        cross.className = "fas fa-times";
        cross.setAttribute("aria-hidden", "true");

        chip.appendChild(name);
        chip.appendChild(cross);
        item.appendChild(chip);
        list.appendChild(item);
      });

      list.hidden = choices.length === 0;
      reset.hidden = !(box && box.querySelector(".filter-box--reset"));
      this.fitChips(head);

      if (this.chipFocus !== null) {
        this.focusAfterChip(head, this.chipFocus);
        this.chipFocus = null;
      }
    },

    fitChipsSoon: function() {
      if (!this.fitFrame) {
        this.fitFrame = window.requestAnimationFrame(this.fitAllChips.bind(this));
      }
    },

    fitAllChips: function() {
      this.fitFrame = null;
      document.querySelectorAll(".js-list-head").forEach(this.fitChips.bind(this));
    },

    // The chosen filters share one line with the search: the chips that fit there as a
    // whole are shown, a last chip says how many more are chosen and leads to the filter
    // box. On a phone the chips have a line of their own and wrap, all of them stay.
    fitChips: function(head) {
      var list = head.querySelector(".js-list-filter-chips");

      if (!list) {
        return;
      }

      var more = list.querySelector("." + MORE_ITEM);

      if (more) {
        more.remove();
      }

      var items = Array.prototype.slice.call(list.children);

      items.forEach(function(item) {
        item.hidden = false;
      });

      // A list without a size stands in a part of the page that is not shown.
      if (!items.length || this.phone.matches || !list.clientWidth || this.chipsFit(list)) {
        return;
      }

      more = this.moreChip(list);
      list.appendChild(more);

      for (var shown = items.length - 1; shown >= 0; shown--) {
        items[shown].hidden = true;
        this.writeMoreChip(list, more.firstChild, items.length - shown, shown === 0);

        if (this.chipsFit(list)) {
          break;
        }
      }
    },

    chipsFit: function(list) {
      return list.scrollWidth <= list.clientWidth + 1;
    },

    moreChip: function(list) {
      var item = document.createElement("li");
      var chip = document.createElement("button");
      var box = this.filterBox(list.closest(".js-list-head"));

      item.className = MORE_ITEM;
      chip.type = "button";
      chip.className = "list-toolbar--chip list-toolbar--more js-list-filter-more";

      if (box && box.id) {
        chip.setAttribute("aria-controls", box.id);
      }

      item.appendChild(chip);

      return item;
    },

    // "+2 weitere" after the chips that are shown, "5 Filter" where not one of them fits.
    writeMoreChip: function(list, chip, count, alone) {
      var text = list.getAttribute(alone ? "data-all-label" : (count === 1 ? "data-more-label-one" : "data-more-label"));
      var hint = list.getAttribute(alone ? "data-all-hint" : (count === 1 ? "data-more-hint-one" : "data-more-hint"));

      chip.textContent = (text || "").replace("{count}", count);
      chip.setAttribute("aria-label", (hint || "").replace("{count}", count));
    },

    // The chip "+2 weitere": to the filter box of the page, where everything chosen is
    // ticked. The box opens where its card is folded, comes into view below the menu and
    // takes the keyboard on its first chosen filter.
    showFilters: function(event) {
      var head = event.currentTarget.closest(".js-list-head");
      var box = this.filterBox(head);

      if (!box) {
        return;
      }

      if (this.phone.matches) {
        this.openSheet(event);
        return;
      }

      var title = box.querySelector(".js-sidebar-card--title");

      if (title && title.getAttribute("aria-expanded") === "false") {
        title.click();
      }

      var menu = parseFloat(window.getComputedStyle(document.body).getPropertyValue("--dt-menu-height")) || 0;
      var top = box.getBoundingClientRect().top;

      if (top < menu || top > window.innerHeight / 2) {
        var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

        window.scrollTo({
          top: Math.max(top + window.pageYOffset - menu - STUCK_GAP, 0),
          behavior: calm ? "auto" : "smooth"
        });
      }

      var target = box.querySelector(CHOSEN);

      if (!target) {
        target = box;
        box.setAttribute("tabindex", "-1");
      }

      target.focus({ preventScroll: true });
    },

    // The keyboard stays with the chosen filters after one of them went: on the chip that
    // took its place, or on the line with the number of entries. After the scripts that
    // exchange the list, which return the keyboard to the control that asked.
    focusAfterChip: function(head, index) {
      window.setTimeout(function() {
        // The chips that are shown, then the chip that stands for the others.
        var chips = head.querySelectorAll(".js-list-filter-chips li:not([hidden]) > button");
        var target = chips[Math.min(index, chips.length - 1)] || head.querySelector(".list-toolbar--meta");

        if (!target || !target.isConnected) {
          return;
        }

        if (!target.matches("button")) {
          target.setAttribute("tabindex", "-1");
        }

        target.focus({ preventScroll: true });
      }, 0);
    },

    removeFilter: function(event) {
      var chip = event.currentTarget;
      var control = chip.listFilterControl;

      if (!control || !control.isConnected) {
        return;
      }

      this.chipFocus = Array.prototype.indexOf.call(
        chip.closest(".js-list-filter-chips").querySelectorAll(".js-list-filter-chip"), chip
      );

      control.click();
    },

    resetFilters: function(event) {
      var box = this.filterBox(event.currentTarget.closest(".js-list-head"));
      var reset = box && box.querySelector(".filter-box--reset");

      if (reset) {
        this.chipFocus = 0;
        reset.click();
      }
    },

    // Phone: the button "Filter" is there for a page with a filter box, and says how many
    // filters are in use. The box leaves the page and waits as a sheet.
    offerSheet: function(head, box) {
      var button = head.querySelector(".js-list-filter-button");

      if (!button) {
        return;
      }

      button.hidden = !box;

      if (!box) {
        return;
      }

      box.classList.add(IN_SHEET);
      box.id = box.id || BOX_ID;
      button.setAttribute("aria-controls", box.id);

      if (!button.hasAttribute("aria-expanded")) {
        button.setAttribute("aria-expanded", "false");
      }

      var groups = box.querySelector(".filter-box--groups");
      var count = groups ? parseInt(groups.getAttribute("data-selected-count"), 10) || 0 : 0;
      var badge = button.querySelector(".js-list-filter-badge");

      if (badge) {
        badge.textContent = count > 0 ? count : "";
        badge.hidden = count === 0;
      }
    },

    openSheet: function(event) {
      var box = this.filterBox(event.currentTarget.closest(".js-list-head"));

      if (!box) {
        return;
      }

      this.sheetOpen = true;
      this.changedInSheet = false;
      this.showSheet(box);
      box.querySelector(".js-list-filter-sheet-close").focus();
    },

    showSheet: function(box) {
      var button = document.querySelector(".js-list-filter-button:not([hidden])");
      var title = box.querySelector(".js-sidebar-card--title");
      var titleText = box.querySelector(".sidebar-card--title-text");

      box.classList.add(SHEET_OPEN);
      box.setAttribute("role", "dialog");
      box.setAttribute("aria-modal", "true");

      if (titleText) {
        box.setAttribute("aria-label", titleText.textContent.replace(/\s+/g, " ").trim());
      }

      // The title of the card is no switch in the sheet.
      if (title) {
        title.removeAttribute("role");
        title.removeAttribute("tabindex");
        title.removeAttribute("aria-expanded");
      }

      if (!box.querySelector(".js-list-filter-sheet-close")) {
        var close = document.createElement("button");
        var cross = document.createElement("i");
        var done = document.createElement("button");

        close.type = "button";
        close.className = "list-filter-sheet--close js-list-filter-sheet-close";
        close.setAttribute("aria-label", button ? button.getAttribute("data-close-label") : "");
        cross.className = "fas fa-times";
        cross.setAttribute("aria-hidden", "true");
        close.appendChild(cross);

        done.type = "button";
        done.className = "button list-filter-sheet--done js-list-filter-sheet-close";
        done.textContent = button ? button.getAttribute("data-done-label") : "";

        box.insertBefore(close, box.firstChild);
        box.appendChild(done);
      }

      if (!document.querySelector(".js-list-filter-backdrop")) {
        var backdrop = document.createElement("div");

        backdrop.className = "list-filter-backdrop js-list-filter-backdrop";
        document.body.appendChild(backdrop);
      }

      if (button) {
        button.setAttribute("aria-expanded", "true");
      }

      document.documentElement.classList.add(PAGE_LOCK);
    },

    // The visitor closes the sheet: the keyboard returns to the button that opened it.
    closeSheet: function() {
      if (!this.sheetOpen) {
        return;
      }

      this.sheetOpen = false;
      this.hideSheet();

      var button = document.querySelector(".js-list-filter-button:not([hidden])");

      if (this.changedInSheet && button) {
        this.showResult(button.closest(".js-list-head"));
      }

      this.changedInSheet = false;

      if (button) {
        button.focus({ preventScroll: true });
      }
    },

    // The list changed behind the sheet and may have become shorter than the place the
    // visitor stood at: the number of entries and the start of the list come into view,
    // below the bar that stays.
    showResult: function(head) {
      var meta = head && head.querySelector(".list-toolbar--meta");

      if (!meta) {
        return;
      }

      var menu = parseFloat(window.getComputedStyle(document.body).getPropertyValue("--dt-menu-height")) || 0;
      var offset = menu + this.stuckHeight(head);
      var top = meta.getBoundingClientRect().top;

      if (top >= offset && top < window.innerHeight / 2) {
        return;
      }

      var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

      window.scrollTo({ top: Math.max(top + window.pageYOffset - offset, 0), behavior: calm ? "auto" : "smooth" });
    },

    // The sheet goes without a word: the page or the width of the window changed.
    dropSheet: function() {
      this.sheetOpen = false;
      this.changedInSheet = false;
      this.hideSheet();
    },

    hideSheet: function() {
      var changed = false;

      document.querySelectorAll(".filter-box." + SHEET_OPEN).forEach(function(box) {
        box.classList.remove(SHEET_OPEN);
        box.removeAttribute("role");
        box.removeAttribute("aria-modal");
        box.removeAttribute("aria-label");

        box.querySelectorAll(".js-list-filter-sheet-close").forEach(function(control) {
          control.remove();
        });

        changed = true;
      });

      document.querySelectorAll(".js-list-filter-backdrop").forEach(function(backdrop) {
        backdrop.remove();
      });

      document.querySelectorAll(".js-list-filter-button[aria-expanded]").forEach(function(button) {
        button.setAttribute("aria-expanded", "false");
      });

      document.documentElement.classList.remove(PAGE_LOCK);

      if (changed) {
        App.SidebarCardComponent.updateTitlesInteractivity();
      }
    },

    // Escape closes the sheet, the tab key stays inside it.
    handleKeydown: function(event) {
      var box = this.sheetOpen && document.querySelector(".filter-box." + SHEET_OPEN);

      if (!box) {
        return;
      }

      if (event.key === "Escape") {
        event.preventDefault();
        this.closeSheet();
        return;
      }

      if (event.key !== "Tab") {
        return;
      }

      var controls = App.FocusTrap.getFocusableElements(box);

      if (!controls.length) {
        return;
      }

      var first = controls[0];
      var last = controls[controls.length - 1];

      if (!box.contains(document.activeElement)) {
        event.preventDefault();
        first.focus();
      } else if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    },

    // The switch "Karte": shows or hides the map above the list
    // (Resources::List::MapPanelComponent) and keeps the choice in a cookie.
    switchMap: function(event) {
      var button = event.currentTarget;
      var panel = document.getElementById(button.getAttribute("aria-controls"));

      if (!panel) {
        return;
      }

      var show = panel.hidden;

      panel.hidden = !show;
      button.setAttribute("aria-pressed", show ? "true" : "false");

      if (button.dataset.cookie) {
        document.cookie = button.dataset.cookie + "=" + (show ? "false" : "true") +
          "; path=/; max-age=31536000; SameSite=Lax";
      }

      if (show) {
        this.drawMaps(panel);
      }
    },

    // A hidden map is not drawn: it has no size. The first showing draws it, as does a
    // showing after the selection changed. A map that was drawn before gets its size again.
    drawMaps: function(panel) {
      App.ListRefresh.mapKinds().forEach(function(kind) {
        panel.querySelectorAll(kind.selector).forEach(function(element) {
          var map = kind.map(element);

          if (!map || element.listMapStale) {
            element.listMapStale = false;
            kind.redraw(element);
          } else if (typeof map.invalidateSize === "function") {
            map.invalidateSize();
          } else if (typeof map.resize === "function") {
            map.resize();
          }
        });
      });
    },

    // The part of the head that stays in view, if any: on a phone search and "Filter" only.
    stickyBar: function(head) {
      var bar = head.querySelector(this.phone && this.phone.matches ? ".list-toolbar--main" : ".list-toolbar");

      return bar && window.getComputedStyle(bar).position === "sticky" ? bar : null;
    },

    // How much of the window the bar takes below the menu while it stays in view.
    stuckHeight: function(head) {
      var bar = this.stickyBar(head);

      return bar ? bar.offsetHeight + STUCK_GAP : 0;
    }
  };
}).call(this);
