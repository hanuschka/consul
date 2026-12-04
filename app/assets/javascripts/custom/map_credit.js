(function() {
  "use strict";

  // The credits of a map on the redesigned pages. They are on show when the map comes
  // into view. Once the map is used, or five seconds after it was seen, they fold into
  // a small knob in the corner, which brings them back. That is what OpenStreetMap asks
  // of credits that fold: shown first, and within reach afterwards.
  //
  // The map itself is set up in maps/leaflet.js, which calls this once the map exists.
  // The look lives in custom_new_design/components/map_controls.scss.

  // Where the knobs of the redesigned pages are in use: on the pages of the citizens and
  // in the backend (/adm, which loads them through adm_map_controls.js).
  const PAGES = ".custom-new-design, .kern-light";
  const LABEL = "Quellenangabe der Karte";
  const STAY = 5000;

  let count = 0;

  class MapCredit {
    constructor(controller) {
      this.element = controller.element;
      this.line = controller.map.attributionControl.getContainer();
      this.byHand = false;

      // The name of the map library is not a source of the map.
      controller.map.attributionControl.setPrefix(false);

      this.build();
      this.bind();
      this.waitUntilSeen();
    }

    // The knob comes first in the page and stands at the right: it is reached before
    // the links it brings up.
    build() {
      count += 1;
      this.line.id = this.line.id || "dt-map-credit-" + count;

      this.wrapper = document.createElement("div");
      this.wrapper.className = "dt-map-credit -open leaflet-control";

      this.knob = document.createElement("button");
      this.knob.type = "button";
      this.knob.className = "dt-map-credit-knob";
      this.knob.title = LABEL;
      this.knob.setAttribute("aria-label", LABEL);
      this.knob.setAttribute("aria-expanded", "true");
      this.knob.setAttribute("aria-controls", this.line.id);
      this.knob.innerHTML = '<span aria-hidden="true">i</span>';

      this.line.parentNode.insertBefore(this.wrapper, this.line);
      this.wrapper.appendChild(this.knob);
      this.wrapper.appendChild(this.line);

      // A click on the knob must not set a marker on the map below it. On a map of
      // another library (custom/map_knobs.js) the knob stands beside what it listens to.
      if (window.L) {
        L.DomEvent.disableClickPropagation(this.wrapper);
        L.DomEvent.disableScrollPropagation(this.wrapper);
      }
    }

    bind() {
      this.knob.addEventListener("click", () => {
        this.byHand = true;

        if (this.isOpen()) {
          this.close();
        } else {
          this.open();
        }
      });

      // Esc puts the credits away and nothing else: not the larger view of the map.
      this.wrapper.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && this.isOpen()) {
          event.stopPropagation();
          this.close();
          this.knob.focus();
        }
      });

      // Using the map puts them away. Walking through the page with Tab is not using it.
      const onUse = (event) => {
        if (this.wrapper.contains(event.target)) return;
        if (event.type === "keydown" && event.key === "Tab") return;

        this.close();
      };

      this.element.addEventListener("pointerdown", onUse, true);
      this.element.addEventListener("keydown", onUse, true);
    }

    // The five seconds count from the moment the map is on the screen.
    waitUntilSeen() {
      if (!("IntersectionObserver" in window)) {
        this.startClock();
        return;
      }

      const observer = new IntersectionObserver((entries) => {
        if (entries.some((entry) => entry.isIntersecting)) {
          observer.disconnect();
          this.startClock();
        }
      }, { threshold: 0.3 });

      observer.observe(this.element);
    }

    startClock() {
      window.setTimeout(() => {
        if (this.byHand || !this.isOpen() || !document.contains(this.element)) return;

        // Somebody points at them or stands on one of their links: they stay a while longer.
        if (this.wrapper.matches(":hover") || this.wrapper.contains(document.activeElement)) {
          this.startClock();
          return;
        }

        this.close();
      }, STAY);
    }

    isOpen() {
      return this.wrapper.classList.contains("-open");
    }

    open() {
      this.wrapper.classList.add("-open");
      this.line.hidden = false;
      this.knob.setAttribute("aria-expanded", "true");
    }

    // A link that had the focus is gone with the line: the focus goes back to the knob.
    close() {
      if (!this.isOpen()) return;

      const onLink = this.line.contains(document.activeElement);

      this.wrapper.classList.remove("-open");
      this.line.hidden = true;
      this.knob.setAttribute("aria-expanded", "false");

      if (onLink) {
        this.knob.focus();
      }
    }
  }

  App.MapCredit = {
    applies(controller) {
      return Boolean(controller.map.attributionControl) &&
        document.body.matches(PAGES);
    },

    setup(controller) {
      return new MapCredit(controller);
    }
  };
}).call(this);
