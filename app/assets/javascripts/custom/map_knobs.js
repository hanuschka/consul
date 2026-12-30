(function() {
  "use strict";

  // The knobs of the redesigned pages on a map that Leaflet does not draw (Mapbox,
  // VirtualCity). Such a map brings controls of its own, in the look of its library.
  // Here it gets the knobs of a Leaflet map instead: in the same places and in the same
  // markup, so the look (custom_new_design/components/map_controls.scss) and what goes
  // with the knobs are the very same: one column on a map to draw on
  // (custom/map_tool_column.js), the credits (custom/map_credit.js) and the hint cards
  // (custom/map_hints.js).
  //
  // The controls of the library stay in the page, out of sight. A press on a knob is
  // handed on to the control it stands for, and what that control shows as in use, the
  // knob shows: how the map draws, zooms and finds somebody stays the map's business.
  //
  // Called by maps/mapbox.js and maps/virtualcity.js once their controls exist, and in
  // the backend by the adapters in app/javascript/lib/map_adapters (which get this file
  // through adm_map_controls.js).

  const PAGES = ".custom-new-design, .kern-light";
  const NARROW = 700;
  const EXPAND_LABEL = "Karte vergrößern";
  const COLLAPSE_LABEL = "Karte verkleinern";
  const RESET_VIEW_LABEL = "Ansicht zurücksetzen";
  const ZOOM_IN_LABEL = "Hineinzoomen";
  const ZOOM_OUT_LABEL = "Herauszoomen";
  const LOCATE_LABEL = "Meine Position anzeigen";
  const SET_CENTER_LABEL = "Kartenmitte per Klick setzen";
  const LAYERS_LABEL = "Kartenebenen";
  const SEARCH_LABEL = "Nach Adresse suchen";

  // What a tool offers while it is in use, in the classes the bar of the tool column
  // reads them by.
  const ACTIONS = [
    ["finish", "action-finish", "Fertig"],
    ["cancel", "action-cancel", "Abbrechen"]
  ];

  const make = (tag, className, parent) => {
    const element = document.createElement(tag);

    if (className) element.className = className;
    if (parent) parent.appendChild(element);

    return element;
  };

  const name = (element, label) => {
    element.title = label;
    element.setAttribute("aria-label", label);
  };

  // A link that is a button, as Leaflet writes its own.
  const pressable = (link, onPress) => {
    link.href = "#";
    link.setAttribute("role", "button");
    link.addEventListener("click", (event) => {
      event.preventDefault();
      onPress();
    });
  };

  class MapKnobs {
    constructor(spec) {
      this.spec = spec;
      this.element = spec.element;
      this.editable = Boolean(spec.editable);
      this.observers = [];
      this.toolColumn = null;

      this.clear();
      this.build();
      this.dress();
      this.watchWidth();
      this.bindEscape();
    }

    // The element of a map outlives the map: the map is set up anew when its tab opens,
    // and the backend changes the map library in place.
    clear() {
      this.element.querySelectorAll(":scope > .dt-map-knobs, :scope > .dt-map-hint").forEach((old) => old.remove());
    }

    // In the order in which the keyboard walks through the knobs.
    build() {
      const spec = this.spec;

      this.root = make("div", "leaflet-control-container dt-map-knobs");
      this.left = make("div", "leaflet-top leaflet-left", this.root);
      this.right = make("div", "leaflet-top leaflet-right", this.root);
      make("div", "leaflet-bottom leaflet-left", this.root);
      this.foot = make("div", "leaflet-bottom leaflet-right", this.root);

      this.addLargerView();
      this.addHome();
      this.addSetCenter();
      this.addZoom();
      this.addLocate();
      this.addTools("draw", spec.draw);
      this.addTools("edit", spec.edit);
      this.addLayers();
      this.addSearch();
      this.addCredit();

      (spec.natives || []).forEach((selector) => {
        this.element.querySelectorAll(selector).forEach((native) => native.classList.add("dt-map-native"));
      });

      this.element.appendChild(this.root);
      this.element.classList.add("dt-map-knobbed");
    }

    // A round knob with a sign of Font Awesome.
    knob(className, sign, label, native) {
      const container = make("div", "control-container leaflet-control", this.right);
      const button = make("button", "control-button " + className, container);

      button.type = "button";
      button.innerHTML = '<i class="fas ' + sign + '" aria-hidden="true"></i>';
      name(button, label);
      button.addEventListener("click", () => native.click());

      return button;
    }

    // What the control of the library shows, the knob shows: looked at now and whenever
    // the control changes.
    mirror(native, render) {
      const observer = new MutationObserver(() => render());

      observer.observe(native, { attributes: true, attributeFilter: ["class", "disabled"] });
      this.observers.push(observer);
      render();
    }

    addLargerView() {
      const native = this.spec.expand;

      if (!native) return;

      const button = this.knob("js-map-expand-toggle", "fa-expand", EXPAND_LABEL, native);

      this.mirror(this.element, () => {
        const expanded = this.element.classList.contains("expanded");
        const label = expanded ? COLLAPSE_LABEL : EXPAND_LABEL;

        if (button.getAttribute("aria-label") === label) return;

        button.innerHTML = '<i class="fas ' + (expanded ? "fa-compress" : "fa-expand") + '" aria-hidden="true"></i>';
        name(button, label);
      });
    }

    addHome() {
      if (this.spec.home) {
        this.homeKnob = this.knob("leaflet-control-reset-view", "fa-home", RESET_VIEW_LABEL, this.spec.home);
      }
    }

    // Only on the maps of the backend that set the middle of a map.
    addSetCenter() {
      const native = this.spec.setCenter;

      if (!native) return;

      const button = this.knob("leaflet-control-set-center", "fa-crosshairs", SET_CENTER_LABEL, native);

      button.parentNode.classList.add("leaflet-set-center-control");
      this.setCenterKnob = button;
      this.mirror(native, () => {
        button.setAttribute("aria-pressed", String(native.classList.contains("active")));
      });
    }

    addZoom() {
      const spec = this.spec;

      if (!spec.zoomIn || !spec.zoomOut) return;

      const bar = make("div", "leaflet-control-zoom leaflet-bar leaflet-control", this.left);
      const add = (className, label, sign, native) => {
        const link = make("a", className, bar);

        link.innerHTML = '<span aria-hidden="true">' + sign + "</span>";
        name(link, label);
        pressable(link, () => native.click());
        this.mirror(native, () => {
          link.classList.toggle("leaflet-disabled", Boolean(native.disabled));
          link.setAttribute("aria-disabled", String(Boolean(native.disabled)));
        });
      };

      add("leaflet-control-zoom-in", ZOOM_IN_LABEL, "+", spec.zoomIn);
      add("leaflet-control-zoom-out", ZOOM_OUT_LABEL, "−", spec.zoomOut);
    }

    addLocate() {
      const native = this.spec.locate;

      if (!native) return;

      const bar = make("div", "leaflet-control-locate leaflet-bar leaflet-control", this.left);
      const link = make("a", "leaflet-bar-part leaflet-bar-part-single", bar);

      link.innerHTML = '<span class="fa fa-map-marker" aria-hidden="true"></span>';
      name(link, LOCATE_LABEL);
      pressable(link, () => native.click());

      this.locateBar = bar;
      this.mirror(native, () => {
        bar.classList.toggle("active", native.classList.contains(this.spec.locateActive || "active"));
      });
    }

    // The tools for drawing and the tools for what was drawn, in the markup of the tools
    // of a Leaflet map. A tool with a way out (finish, cancel) carries it along; the
    // tool column shows it in its bar.
    addTools(kind, tools) {
      const list = (tools || []).filter((tool) => tool && tool.native);

      if (!list.length) return;

      const bar = make("div", "leaflet-pm-toolbar leaflet-pm-" + kind + " leaflet-bar leaflet-control", this.right);

      list.forEach((tool) => {
        const container = make("div", "button-container pos-right", bar);
        const link = make("a", "leaflet-buttons-control-button", container);
        const actions = make("div", "leaflet-pm-actions-container pos-right", container);

        container.title = tool.label;
        link.tabIndex = 0;
        name(link, tool.label);
        make("div", "control-icon " + tool.sign, link);
        pressable(link, () => tool.native.click());

        ACTIONS.forEach((action) => {
          const way = tool[action[0]];

          if (!way) return;

          const offer = make("a", "leaflet-pm-action pos-right " + action[1], actions);

          offer.tabIndex = 0;
          offer.textContent = action[2];
          pressable(offer, () => way());
        });

        this.mirror(tool.native, () => {
          container.classList.toggle("active", tool.native.classList.contains("active"));
        });
      });
    }

    // The choice of layers of the library, as a knob that opens its list.
    addLayers() {
      const layers = this.spec.layers;

      if (!layers) return;

      const button = layers.querySelector("button");
      const list = button ? button.nextElementSibling : null;

      layers.classList.remove("mapboxgl-ctrl", "mapboxgl-ctrl-group");
      layers.classList.add("control-container", "leaflet-control", "dt-map-layers");
      this.right.appendChild(layers);
      this.layers = layers;

      if (!button) return;

      button.classList.add("control-button");
      button.innerHTML = '<i class="fas fa-layer-group" aria-hidden="true"></i>';
      name(button, LAYERS_LABEL);

      if (!list) return;

      const render = () => button.setAttribute("aria-expanded", String(list.style.display !== "none"));
      const observer = new MutationObserver(render);

      observer.observe(list, { attributes: true, attributeFilter: ["style"] });
      this.observers.push(observer);
      render();

      // Esc puts the list away and nothing else: not the larger view of the map.
      layers.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && list.style.display !== "none") {
          event.stopPropagation();
          list.style.display = "none";
          button.focus();
        }
      });
    }

    // The address search of the library, in the place and the shape of the search of a
    // Leaflet map.
    addSearch() {
      const search = this.spec.search;

      if (!search || !search.element) return;

      const bar = make("div", "leaflet-control leaflet-control-geosearch leaflet-geosearch-bar dt-map-geocoder", this.root);
      const input = search.element.querySelector("input");

      search.element.classList.remove("mapboxgl-ctrl");
      bar.appendChild(search.element);
      this.searchBar = bar;

      if (input) {
        input.removeAttribute("title");
        input.setAttribute("aria-label", SEARCH_LABEL);
      }
    }

    // The credits of the library, as the line that custom/map_credit.js folds into a knob.
    addCredit() {
      const credit = this.spec.credit;

      if (!credit) return;

      this.creditLine = make("div", "leaflet-control-attribution leaflet-control", this.foot);
      this.creditLine.appendChild(credit);
    }

    // What the tool column, the credits and the hint cards ask of a Leaflet map.
    mapFor() {
      const search = this.spec.search;
      const line = this.creditLine;

      return {
        on(event, handler) {
          if (event === "geosearch/showlocation" && search && search.onFound) {
            search.onFound(handler);
          }
        },
        attributionControl: line ? { getContainer: () => line, setPrefix: () => {} } : null
      };
    }

    dress() {
      const controller = { element: this.element, editable: this.editable, map: this.mapFor() };

      if (App.MapToolColumn && App.MapToolColumn.applies(controller)) {
        this.toolColumn = App.MapToolColumn.setup(controller);

        // Setting the middle of the map stands with the knobs for the view.
        if (this.setCenterKnob && this.homeKnob) {
          this.homeKnob.parentNode.insertAdjacentElement("afterend", this.setCenterKnob.parentNode);
        }
      } else if (App.MapToolColumn) {
        App.MapToolColumn.arrangeView(controller);
      }

      if (App.MapCredit && App.MapCredit.applies(controller)) {
        controller.credit = App.MapCredit.setup(controller);
      }

      if (App.MapHints && App.MapHints.applies(controller)) {
        App.MapHints.setup(controller);
      }
    }

    // A narrow map keeps what it needs most. A map to draw on folds the address search
    // into a knob; a map to look at goes without it and without "Meine Position".
    fit() {
      const width = this.element.offsetWidth;

      if (!width) return;

      const narrow = width < NARROW;
      const hidden = this.toolColumn ? [this.layers] : [this.layers, this.locateBar, this.searchBar];

      hidden.forEach((control) => {
        if (control) control.style.display = narrow ? "none" : "";
      });

      if (this.toolColumn) this.toolColumn.fit(narrow);
    }

    // A map in a tab or a folded section is set up before it has a width.
    watchWidth() {
      this.fit();

      if (typeof ResizeObserver === "undefined") return;

      this.widthObserver = new ResizeObserver(() => this.fit());
      this.widthObserver.observe(this.element);
    }

    // Esc leaves the larger view. On the pages of the citizens map.js sees to that.
    bindEscape() {
      if (!this.spec.expand || (App.Map && App.Map.bindEscToCollapseExpanded)) return;

      this.onEscape = (event) => {
        if (event.key === "Escape" && this.element.classList.contains("expanded")) {
          this.spec.expand.click();
        }
      };

      document.addEventListener("keydown", this.onEscape);
    }

    // The map is taken down while its element stays in the page.
    release() {
      this.observers.forEach((observer) => observer.disconnect());
      this.observers = [];

      if (this.widthObserver) this.widthObserver.disconnect();
      if (this.onEscape) document.removeEventListener("keydown", this.onEscape);
      if (this.onDrawEscape) this.element.removeEventListener("keydown", this.onDrawEscape);
      if (this.toolColumn) this.toolColumn.release();

      this.root.remove();
      this.element.querySelectorAll(":scope > .dt-map-hint").forEach((card) => card.remove());
      this.element.querySelectorAll(".dt-map-native").forEach((native) => native.classList.remove("dt-map-native"));
      this.element.classList.remove(
        "dt-map-knobbed", "expanded", "dt-map-one-column", "dt-map-narrow", "dt-map-search-open", "dt-map-drawing"
      );
    }
  }

  App.MapKnobs = {
    applies(element) {
      return document.body.matches(PAGES) && element.classList.contains("map_location");
    },

    setup(spec) {
      return new MapKnobs(spec);
    },

    // A Mapbox map: its controls are found by the classes Mapbox and our own controls
    // give them. options: element, draw (MapboxDraw, on a map to draw on), geocoder
    // (MapboxGeocoder), editable.
    mapbox(options) {
      const element = options.element;
      const draw = options.draw;
      const geocoder = options.geocoder;
      const find = (selector) => element.querySelector(selector);

      // Leaving the tool ends the shape, if it is one by then. The map goes back to the
      // tool once the shape is made (it does so after every shape): the second change
      // puts the tool down for good.
      const finish = () => {
        draw.changeMode("simple_select");
        window.setTimeout(() => draw.changeMode("simple_select"), 0);
      };
      const cancel = () => draw.trash();
      const tool = (selector, sign, label, wayOut) => {
        const native = find(selector);

        if (!native) return null;

        return Object.assign({ native, sign, label }, wayOut && draw ? { finish, cancel } : {});
      };

      return this.setup({
        element,
        editable: options.editable,
        expand: find(".mapbox-expand-control-button"),
        home: find(".mapbox-reset-view-control-button"),
        setCenter: find(".mapbox-set-center-control-button, .mapbox-center-marker-control-button"),
        zoomIn: find(".mapboxgl-ctrl-zoom-in"),
        zoomOut: find(".mapboxgl-ctrl-zoom-out"),
        locate: find(".mapboxgl-ctrl-geolocate"),
        locateActive: "mapboxgl-ctrl-geolocate-active",
        draw: [
          tool(".mapbox-gl-draw_point", "leaflet-pm-icon-marker", "Marker setzen"),
          tool(".mapbox-gl-draw_line", "leaflet-pm-icon-polyline", "Linie zeichnen", true),
          tool(".mapbox-gl-draw_polygon", "leaflet-pm-icon-polygon", "Fläche zeichnen", true)
        ],
        edit: [
          tool(".mapbox-switch-to-simple-select-control-button", "leaflet-pm-icon-custom-drag", "Auswahlmodus"),
          tool(".mapbox-gl-draw_trash", "leaflet-pm-icon-delete", "Auswahl löschen")
        ],
        layers: find(".mapbox-layer-control"),
        search: {
          element: find(".mapboxgl-ctrl-geocoder"),
          onFound: geocoder ? (handler) => geocoder.on("result", handler) : null
        },
        credit: find(".mapboxgl-ctrl-attrib-inner"),
        // The logo of Mapbox stays where Mapbox puts it (bottom left).
        natives: [".mapboxgl-ctrl-top-left", ".mapboxgl-ctrl-top-right", ".mapboxgl-ctrl-bottom-right"]
      });
    },

    // A VirtualCity map: its controls are rows of buttons (div.controls) that
    // maps/virtualcity.js and, in the backend, virtualcity_adapter.js put into the map.
    // options: element, editable, finish and cancel (what "Fertig" and "Abbrechen" do
    // while an area is drawn). VirtualCity has no address search, no position and no
    // choice of layers.
    virtualcity(options) {
      const element = options.element;
      const find = (selector) => element.querySelector(":scope > .controls" + selector);
      const tool = (selector, sign, label, wayOut) => {
        const native = find(selector);

        if (!native) return null;

        return Object.assign({ native, sign, label }, wayOut ? { finish: options.finish, cancel: options.cancel } : {});
      };

      const knobs = this.setup({
        element,
        editable: options.editable,
        expand: find(".expand-control button"),
        home: find(".reset-view-control button"),
        zoomIn: find(".zoom-controls button:first-child"),
        zoomOut: find(".zoom-controls button:last-child"),
        draw: [
          tool(".editing-controls .vc-draw-point", "leaflet-pm-icon-marker", "Marker setzen"),
          tool(".editing-controls .vc-draw-polygon", "leaflet-pm-icon-polygon", "Fläche zeichnen", true)
        ],
        edit: [
          tool(".editing-controls .vc-clear", "leaflet-pm-icon-delete", "Karte zurücksetzen")
        ],
        natives: [
          ":scope > .controls.zoom-controls", ":scope > .controls.reset-view-control",
          ":scope > .controls.expand-control", ":scope > .controls.editing-controls"
        ]
      });

      // Esc gives up a shape in the making, as on a Leaflet map. VirtualCity has no key
      // for it.
      if (options.cancel) {
        knobs.onDrawEscape = (event) => {
          if (event.key !== "Escape" || !element.classList.contains("dt-map-drawing")) return;

          event.stopPropagation();
          options.cancel();
        };
        element.addEventListener("keydown", knobs.onDrawEscape);
      }

      return knobs;
    }
  };
}).call(this);
