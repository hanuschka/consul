(function() {
  "use strict";

  // A map to draw on, on the redesigned pages: every control stands in one column at the
  // right edge, in the order in which the keyboard walks through it. The tools for drawing
  // and the tools for changing what was drawn fold into one knob each; the knob opens them
  // as a row towards the middle of the map. Searching for an address is a field at the top
  // centre; on a narrow map it folds into a knob beside the larger view. While a tool
  // with a way out is in use, a bar at the foot of the map says what is going on and
  // holds what the tool offers ("Fertig", "Abbrechen"). The edge along the column belongs
  // to the knobs: a press beside or between them sets nothing on the map, and the marker
  // that follows the pointer rests while the pointer is on a control.
  //
  // The map itself is set up in maps/leaflet.js, which calls this once its tools exist.
  // A map of another library gets the same column through custom/map_knobs.js.
  // The look lives in custom_new_design/components/map_controls.scss.

  // Where the knobs of the redesigned pages are in use: on the pages of the citizens and
  // in the backend (/adm, which loads them through adm_map_controls.js).
  const PAGES = ".custom-new-design, .kern-light";
  const SEARCH_LABEL = "Adresse suchen";
  const SEARCH_CLOSE_LABEL = "Suche schließen";
  const SEARCH_RESET_LABEL = "Suche zurücksetzen";
  const BAR_LABEL = "Laufendes Werkzeug";

  // What the tool in use asks for: with a mouse, with a finger.
  const HINTS = {
    "leaflet-pm-icon-polyline": ["Punkte auf der Karte anklicken", "Punkte antippen"],
    "leaflet-pm-icon-polygon": ["Eckpunkte auf der Karte anklicken", "Eckpunkte antippen"],
    "leaflet-pm-icon-rectangle": ["Zwei Ecken auf der Karte anklicken", "Zwei Ecken antippen"],
    "leaflet-pm-icon-circle": ["Mittelpunkt anklicken, dann den Rand", "Mittelpunkt antippen, dann den Rand"],
    "leaflet-pm-icon-edit": ["Punkte der Form verschieben", "Punkte der Form verschieben"],
    "leaflet-pm-icon-cut": ["Ausschnitt Punkt für Punkt umranden", "Ausschnitt Punkt für Punkt umranden"],
    "leaflet-pm-icon-rotate": ["Form an einer Ecke drehen", "Form an einer Ecke drehen"]
  };

  // What a tool offers, in the words of the bar. The one that completes stands last.
  const ACTIONS = {
    "action-finish": { label: "Fertig", main: true },
    "action-finishMode": { label: "Fertig", main: true },
    "action-removeLastVertex": { label: "Punkt zurück" },
    "action-cancel": { label: "Abbrechen" }
  };

  let count = 0;

  // A press on a control must not reach the map below it. Leaflet hears the presses on
  // the whole map and has to be told; on a map of another library (custom/map_knobs.js)
  // the controls stand beside what that library listens to.
  const shield = (element) => {
    if (!window.L) return;

    L.DomEvent.disableClickPropagation(element);
    L.DomEvent.disableScrollPropagation(element);
  };

  // The name of a tool. custom/map_hints.js moves the titles of the controls into an
  // attribute of its own, so the name is looked up in both places.
  const nameOf = (element) => {
    return element.getAttribute("title") || element.getAttribute("data-dt-hint") || "";
  };

  // Larger view, first view, zooming, finding oneself, drawing, editing: one below the
  // other, and in that order in the page as well. A map to look at has no tools and gets
  // the rest in the same places.
  const arrange = (element, corner) => {
    const find = (selector) => element.querySelector(selector);
    const control = (selector) => {
      const inner = find(selector);

      return inner ? inner.closest(".leaflet-control") : null;
    };
    const ordered = [
      control(".js-map-expand-toggle"),
      control(".control-container .fa-home"),
      find(".leaflet-control-zoom"),
      find(".leaflet-control-locate"),
      find(".leaflet-pm-toolbar.leaflet-pm-draw"),
      find(".leaflet-pm-toolbar.leaflet-pm-edit")
    ].filter(Boolean);
    const others = Array.from(corner.children).filter((child) => !ordered.includes(child));

    ordered.concat(others).forEach((child) => corner.appendChild(child));
  };

  class MapToolColumn {
    constructor(controller) {
      this.controller = controller;
      this.element = controller.element;
      this.corner = this.element.querySelector(".leaflet-top.leaflet-right");
      this.groups = [];
      this.narrow = false;
      this.searchOpen = false;

      this.arrange();
      this.fold("draw", "Zeichenwerkzeuge");
      this.fold("edit", "Bearbeiten");
      this.setupSearch();
      this.setupBar();
      this.setupRail();
      this.bindClosing();

      this.element.classList.add("dt-map-one-column");
    }

    arrange() {
      arrange(this.element, this.corner);
    }

    // A group with more than one tool gets a knob of its own; the tools open beside it.
    fold(kind, label) {
      const toolbar = Array.from(this.corner.children).find((child) => {
        return child.classList.contains("leaflet-pm-toolbar") && child.classList.contains("leaflet-pm-" + kind);
      });

      if (!toolbar || toolbar.querySelectorAll(".button-container").length < 2) return;

      const wrapper = document.createElement("div");
      const toggle = document.createElement("button");
      const sign = document.createElement("span");
      const icon = document.createElement("span");

      count += 1;
      toolbar.id = toolbar.id || "dt-map-tools-" + kind + "-" + count;

      wrapper.className = "dt-map-tools -" + kind + " leaflet-control";
      toggle.type = "button";
      toggle.className = "dt-map-tools-toggle";
      toggle.setAttribute("aria-expanded", "false");
      toggle.setAttribute("aria-controls", toolbar.id);
      // The pictures of the drawing tools only show below this class of the map library.
      sign.className = "dt-map-tools-sign leaflet-pm-toolbar";
      sign.setAttribute("aria-hidden", "true");
      sign.appendChild(icon);
      toggle.appendChild(sign);

      this.corner.insertBefore(wrapper, toolbar);
      wrapper.appendChild(toggle);
      wrapper.appendChild(toolbar);

      // A click on the knob must not set a marker on the map below it.
      shield(wrapper);

      const group = { kind, label, wrapper, toggle, toolbar, icon, shown: null };

      this.groups.push(group);

      toggle.addEventListener("click", () => {
        if (this.isOpen(group)) {
          this.close(group);
        } else {
          this.open(group);
        }
      });

      // Choosing a tool closes the row. The tool gets its click first.
      toolbar.addEventListener("click", (event) => {
        if (event.target.closest(".leaflet-buttons-control-button")) {
          window.setTimeout(() => this.close(group, true), 0);
        }
      }, true);

      // Esc closes the row and nothing else: neither the larger view nor a drawing.
      wrapper.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && this.isOpen(group)) {
          event.stopPropagation();
          this.close(group);
          toggle.focus();
        }
      });

      new MutationObserver(() => this.sync(group)).observe(toolbar, {
        attributes: true, attributeFilter: ["class"], subtree: true
      });

      this.sync(group);
    }

    // The knob tells which tool is in use: by its tint, by its name, and the knob for
    // drawing by the picture of that tool.
    sync(group) {
      const active = group.toolbar.querySelector(".button-container.active");
      const name = active ? nameOf(active) : null;
      const label = name ? group.label + ", aktiv: " + name : group.label;

      group.wrapper.classList.toggle("-active", Boolean(active));

      if (group.kind === "draw") {
        group.shown = active || group.shown || group.toolbar.querySelector(".button-container");

        const picture = group.shown.querySelector(".control-icon");

        if (picture && group.icon.className !== picture.className) {
          group.icon.className = picture.className;
        }
      }

      if (group.toggle.getAttribute("aria-label") !== label) {
        group.toggle.setAttribute("aria-label", label);
        group.toggle.title = label;
      }
    }

    isOpen(group) {
      return group.wrapper.classList.contains("-open");
    }

    open(group) {
      this.groups.forEach((other) => {
        if (other !== group) this.close(other);
      });

      group.wrapper.classList.add("-open");
      group.toggle.setAttribute("aria-expanded", "true");
    }

    // A tool that had the focus is gone with the row: the focus goes back to the knob.
    close(group, refocus) {
      if (!this.isOpen(group)) return;

      const focused = document.activeElement;
      const onTool = Boolean(focused && group.toolbar.contains(focused) &&
        focused.classList.contains("leaflet-buttons-control-button"));

      group.wrapper.classList.remove("-open");
      group.toggle.setAttribute("aria-expanded", "false");

      if (refocus && onTool) {
        group.toggle.focus();
      }
    }

    setupSearch() {
      this.searchBar = this.element.querySelector(".leaflet-control-container > .leaflet-geosearch-bar");

      if (!this.searchBar) return;

      const container = document.createElement("div");
      const button = document.createElement("button");

      container.className = "control-container leaflet-control dt-map-search-knob";
      button.type = "button";
      button.className = "control-button js-map-search-toggle";
      button.innerHTML = '<i class="dt-map-search-sign" aria-hidden="true"></i>';
      button.title = SEARCH_LABEL;
      button.setAttribute("aria-label", SEARCH_LABEL);
      button.setAttribute("aria-expanded", "false");
      container.appendChild(button);
      shield(container);
      this.corner.insertBefore(container, this.corner.firstChild);

      this.searchKnob = button;
      this.searchInput = this.searchBar.querySelector("input");
      // The cross of the field: of the search of Leaflet, or of the search of Mapbox.
      this.searchReset = this.searchBar.querySelector("button.reset, .mapboxgl-ctrl-geocoder--button");

      // An address is no text to proofread.
      if (this.searchInput) {
        this.searchInput.spellcheck = false;
      }

      button.addEventListener("click", () => this.openSearch());

      // On a narrow map the cross of the field also puts the field away again.
      if (this.searchReset) {
        this.searchReset.addEventListener("click", () => this.closeSearch(true));
      }

      this.searchBar.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && this.searchOpen) {
          event.stopPropagation();
          this.closeSearch(true);
        }
      });

      this.controller.map.on("geosearch/showlocation", () => this.closeSearch(true));
    }

    openSearch() {
      if (!this.narrow) return;

      this.searchOpen = true;
      this.renderSearch();

      if (this.searchInput) {
        this.searchInput.focus();
      }
    }

    closeSearch(refocus) {
      if (!this.searchOpen) return;

      const inside = this.searchBar.contains(document.activeElement);

      this.searchOpen = false;
      this.renderSearch();

      if (refocus && inside) {
        this.searchKnob.focus();
      }
    }

    // maps/leaflet.js tells whenever the map changes its width.
    fit(narrow) {
      this.narrow = narrow;

      if (!narrow) {
        this.searchOpen = false;
      }

      this.element.classList.toggle("dt-map-narrow", narrow);
      this.renderSearch();
    }

    renderSearch() {
      if (!this.searchBar) return;

      const open = this.narrow && this.searchOpen;
      const resetLabel = this.narrow ? SEARCH_CLOSE_LABEL : SEARCH_RESET_LABEL;

      this.searchBar.style.display = this.narrow && !open ? "none" : "";
      this.element.classList.toggle("dt-map-search-open", open);
      this.searchKnob.setAttribute("aria-expanded", String(open));

      if (this.searchReset) {
        this.searchReset.title = resetLabel;
        this.searchReset.setAttribute("aria-label", resetLabel);
      }
    }

    // The bar stands in the page right after the column, so the keyboard reaches it next.
    // What it says is also announced, in a line of its own that is always there.
    setupBar() {
      const element = document.createElement("div");
      const status = document.createElement("p");

      element.className = "dt-map-bar";
      element.hidden = true;
      element.setAttribute("role", "group");
      element.setAttribute("aria-label", BAR_LABEL);
      element.innerHTML = '<p class="dt-map-bar-what">' +
        '<span class="dt-map-bar-sign leaflet-pm-toolbar" aria-hidden="true"><span></span></span>' +
        '<strong></strong><span class="dt-map-bar-hint"></span></p>' +
        '<div class="dt-map-bar-actions"></div>';
      status.className = "dt-sr";
      status.setAttribute("role", "status");

      this.corner.parentNode.insertBefore(element, this.corner.nextSibling);
      element.parentNode.insertBefore(status, element.nextSibling);

      // A click on the bar must not set a point on the map below it.
      shield(element);

      this.bar = {
        element,
        status,
        tool: null,
        origin: null,
        sign: element.querySelector(".dt-map-bar-sign > span"),
        name: element.querySelector("strong"),
        hint: element.querySelector(".dt-map-bar-hint"),
        actions: element.querySelector(".dt-map-bar-actions")
      };

      new MutationObserver(() => this.renderBar()).observe(this.corner, {
        attributes: true, attributeFilter: ["class"], subtree: true
      });

      this.renderBar();
    }

    // The bar is there for a tool in use that offers a way out. Setting a marker is on
    // from the start and offers none: it gets no bar.
    renderBar() {
      const bar = this.bar;
      const tool = Array.from(this.corner.querySelectorAll(".button-container.active")).find((container) => {
        return container.querySelector(".leaflet-pm-action");
      }) || null;

      if (tool === bar.tool) return;

      const hadFocus = bar.element.contains(document.activeElement);

      bar.tool = tool;

      if (!tool) {
        bar.element.hidden = true;
        bar.status.textContent = "";
        this.element.classList.remove("dt-map-drawing");

        // The button that was pressed is gone with the bar.
        if (hadFocus && bar.origin && document.contains(bar.origin)) {
          bar.origin.focus();
        }

        return;
      }

      const group = this.groups.find((candidate) => candidate.toolbar.contains(tool));
      const picture = tool.querySelector(".control-icon");
      const name = nameOf(tool);
      const kind = Object.keys(HINTS).find((key) => picture && picture.classList.contains(key));
      const coarse = Boolean(window.matchMedia && window.matchMedia("(pointer: coarse)").matches);
      const hint = kind ? HINTS[kind][coarse ? 1 : 0] : "";

      bar.origin = group ? group.toggle : tool.querySelector(".leaflet-buttons-control-button");
      bar.sign.className = picture ? picture.className : "";
      bar.name.textContent = name;
      bar.hint.textContent = hint;
      bar.actions.innerHTML = "";
      this.barButtons(tool).forEach((button) => bar.actions.appendChild(button));

      bar.element.hidden = false;
      bar.status.textContent = hint ? name + ". " + hint + "." : name + ".";
      this.element.classList.add("dt-map-drawing");

      // The bar and the open credits of the map would stand in each other's way.
      if (this.controller.credit) {
        this.controller.credit.close();
      }
    }

    // One button per offer of the tool. A press is handed on to the tool's own button,
    // which stays in the page out of sight: what happens then is the tool's business.
    barButtons(tool) {
      const buttons = Array.from(tool.querySelectorAll(".leaflet-pm-action")).map((action) => {
        const key = Object.keys(ACTIONS).find((name) => action.classList.contains(name));
        const known = key ? ACTIONS[key] : {};
        const button = document.createElement("button");

        button.type = "button";
        button.className = "dt-map-bar-action" + (known.main ? " -main" : "");
        button.textContent = known.label || action.textContent.trim();
        button.addEventListener("click", () => action.click());

        return button;
      });

      return buttons.filter((button) => !button.classList.contains("-main"))
        .concat(buttons.filter((button) => button.classList.contains("-main")));
    }

    // The edge along the column: a strip below the knobs that keeps presses from the map,
    // so that a press that misses a knob sets no marker. While the pointer is on the strip
    // or on any control, the marker that follows it is out of sight: it would stand in
    // front of what is to be pressed.
    setupRail() {
      const container = this.corner.parentNode;
      const rail = document.createElement("div");

      rail.className = "dt-map-rail";
      container.insertBefore(rail, container.firstChild);
      // A press there sets nothing; a Leaflet map can still be moved from there.
      if (window.L) {
        L.DomEvent.on(rail, "click dblclick contextmenu", L.DomEvent.stopPropagation);
      }

      this.pointerOnControls = false;

      container.addEventListener("mouseover", () => this.restPointerMarker(true));
      container.addEventListener("mouseout", (event) => {
        if (!event.relatedTarget || !container.contains(event.relatedTarget)) {
          this.restPointerMarker(false);
        }
      });

      // A tool chosen in the column brings a marker of its own.
      this.controller.map.on("pm:drawstart", () => this.restPointerMarker(this.pointerOnControls));
    }

    restPointerMarker(rest) {
      const draw = this.controller.map.pm && this.controller.map.pm.Draw;

      this.pointerOnControls = rest;

      if (!draw || !Array.isArray(draw.shapes)) return;

      draw.shapes.forEach((shape) => {
        const marker = draw[shape] && draw[shape]._hintMarker;

        if (marker && marker._icon) {
          marker._icon.classList.toggle("dt-map-pointer-rests", rest);
        }
      });
    }

    // A press anywhere else puts an open row and the open search away. The controls keep
    // their presses from the map, so the page only hears them on the way down.
    bindClosing() {
      const onPress = (event) => {
        if (!document.contains(this.element)) {
          document.removeEventListener("pointerdown", onPress, true);
          return;
        }

        this.groups.forEach((group) => {
          if (!group.wrapper.contains(event.target)) this.close(group);
        });

        if (this.searchOpen && !this.searchBar.contains(event.target)) {
          this.closeSearch();
        }
      };

      document.addEventListener("pointerdown", onPress, true);
      this.onPress = onPress;
    }

    // The map is taken down while its element stays in the page: the backend changes
    // the map library in place.
    release() {
      document.removeEventListener("pointerdown", this.onPress, true);
    }
  }

  App.MapToolColumn = {
    applies(controller) {
      return Boolean(controller.editable) &&
        document.body.matches(PAGES) &&
        controller.element.classList.contains("map_location");
    },

    setup(controller) {
      return new MapToolColumn(controller);
    },

    // A map to look at: its knobs stand in the same column, in the same order, for the
    // eye and for the keyboard. It has no tools to fold and nothing to draw.
    arrangeView(controller) {
      const corner = controller.element.querySelector(".leaflet-top.leaflet-right");

      if (controller.editable || !corner || !document.body.matches(PAGES) ||
          !controller.element.classList.contains("map_location")) {
        return;
      }

      arrange(controller.element, corner);
    }
  };
}).call(this);
