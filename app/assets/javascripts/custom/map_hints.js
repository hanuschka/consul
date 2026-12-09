(function() {
  "use strict";

  // The hints that name the knobs of a map on the redesigned pages. The knobs carry their
  // names as titles, which the browser shows in a small box of its own. Here every title
  // of the controls is taken off its element and shown in the look of the other hints of
  // the pages (rich-tooltip): a white card beside the knob, for the mouse after a short
  // wait, for the keyboard at once. The name stays with the knob for screen readers.
  //
  // The map itself is set up in maps/leaflet.js, which calls this once the map exists.
  // The look lives in custom_new_design/components/map_controls.scss.

  // Where the knobs of the redesigned pages are in use: on the pages of the citizens and
  // in the backend (/adm, which loads them through adm_map_controls.js).
  const PAGES = ".custom-new-design, .kern-light";
  const NAME = "data-dt-hint";
  const WAIT = 500;
  const GAP = 8;
  const EDGE = 6;

  class MapHints {
    constructor(controller) {
      this.element = controller.element;
      this.controls = this.element.querySelector(".leaflet-control-container");
      this.current = null;
      this.pressed = null;
      this.timer = null;

      if (!this.controls) return;

      this.card = document.createElement("div");
      this.card.className = "dt-map-hint";
      this.card.setAttribute("aria-hidden", "true");
      this.element.appendChild(this.card);

      this.takeAll(this.controls);
      this.watch();
      this.bind();
    }

    // The title becomes the name of the hint. A knob without a name of its own keeps the
    // title as its name for screen readers.
    take(element) {
      const title = element.getAttribute("title");

      if (title === null) return;

      element.removeAttribute("title");

      if (!title.trim()) {
        element.removeAttribute(NAME);
        return;
      }

      element.setAttribute(NAME, title);

      const pressable = element.matches("a, button, [role='button']");
      const named = element.hasAttribute("aria-label") && !element.hasAttribute("data-dt-hint-named");

      if (pressable && !named && !element.textContent.trim()) {
        element.setAttribute("aria-label", title);
        element.setAttribute("data-dt-hint-named", "");
      }
    }

    takeAll(root) {
      if (root.matches("[title]")) this.take(root);

      root.querySelectorAll("[title]").forEach((element) => this.take(element));
    }

    // Titles come and change while the map is in use: a tool is chosen, the larger view
    // opens, the credits are written anew.
    watch() {
      new MutationObserver((records) => {
        records.forEach((record) => {
          if (record.type === "attributes") {
            this.take(record.target);
          } else {
            record.addedNodes.forEach((node) => {
              if (node.nodeType === 1) this.takeAll(node);
            });
          }
        });

        if (this.isShown()) this.show();
      }).observe(this.controls, {
        attributes: true, attributeFilter: ["title"], childList: true, subtree: true
      });
    }

    find(target) {
      const element = target && target.closest ? target.closest("[" + NAME + "]") : null;

      // A field says in itself what it is for.
      return element && this.controls.contains(element) && !element.matches("input") ? element : null;
    }

    bind() {
      this.controls.addEventListener("mouseover", (event) => {
        const element = this.find(event.target);

        if (element === this.current) return;

        if (!element || element === this.pressed) {
          this.hide();
          return;
        }

        this.plan(element);
      });

      this.controls.addEventListener("mouseout", (event) => {
        const next = event.relatedTarget;

        if (this.pressed && !(next && this.pressed.contains(next))) {
          this.pressed = null;
        }

        if (this.current && !(next && this.current.contains(next))) {
          this.hide();
        }
      });

      // A press is what the knob is there for: its hint steps back until the pointer has left.
      this.controls.addEventListener("pointerdown", (event) => {
        this.pressed = this.find(event.target);
        this.hide();
      }, true);

      // For the keyboard the hint is there at once, and only for the keyboard: a knob that
      // got the focus by a press has just been used.
      this.controls.addEventListener("focusin", (event) => {
        const element = this.find(event.target);
        let byKeyboard = true;

        try {
          byKeyboard = event.target.matches(":focus-visible");
        } catch (error) {
          byKeyboard = true;
        }

        if (!element || !byKeyboard) return;

        window.clearTimeout(this.timer);
        this.current = element;
        this.show();
      });

      this.controls.addEventListener("focusout", () => this.hide());

      // Esc puts the hint away, and so does using the knob. The key goes on to whoever
      // else listens for it.
      this.controls.addEventListener("keydown", (event) => {
        if (event.key !== "Tab" && event.key !== "Shift") this.hide();
      }, true);
    }

    plan(element) {
      const warm = this.isShown();

      window.clearTimeout(this.timer);
      this.current = element;

      if (warm) {
        this.show();
      } else {
        this.card.classList.remove("-shown");
        this.timer = window.setTimeout(() => this.show(), WAIT);
      }
    }

    isShown() {
      return this.card.classList.contains("-shown");
    }

    show() {
      const element = this.current;
      const name = element && document.contains(element) ? element.getAttribute(NAME) : null;

      if (!name || !this.visible(element)) {
        this.hide();
        return;
      }

      this.card.textContent = name;
      this.place(element);
      this.card.classList.add("-shown");
    }

    hide() {
      window.clearTimeout(this.timer);
      this.current = null;
      this.card.classList.remove("-shown");
    }

    visible(element) {
      return element.getClientRects().length > 0 && window.getComputedStyle(element).visibility !== "hidden";
    }

    // Beside the knob, towards the middle of the map; above or below it where a
    // neighbour stands in the way. Never across the edge of the map.
    place(element) {
      const map = this.element.getBoundingClientRect();
      const box = element.getBoundingClientRect();
      const width = this.card.offsetWidth;
      const height = this.card.offsetHeight;
      const inner = box.left + box.width / 2 > map.left + map.width / 2 ? "left" : "right";
      const outer = inner === "left" ? "right" : "left";
      const others = this.others(element);
      const clamp = (value, low, high) => Math.max(low, Math.min(value, high));

      const at = (side) => {
        let left = box.left + (box.width - width) / 2;
        let top = box.top + (box.height - height) / 2;

        if (side === "left") left = box.left - GAP - width;
        if (side === "right") left = box.right + GAP;
        if (side === "top") top = box.top - GAP - height;
        if (side === "bottom") top = box.bottom + GAP;

        const spot = {
          left: clamp(left, map.left + EDGE, map.right - EDGE - width),
          top: clamp(top, map.top + EDGE, map.bottom - EDGE - height)
        };

        spot.moved = Math.abs(spot.left - left) > 1 || Math.abs(spot.top - top) > 1;
        spot.free = !others.some((other) => {
          return !(other.right <= spot.left || other.left >= spot.left + width ||
            other.bottom <= spot.top || other.top >= spot.top + height);
        });

        return spot;
      };

      const spots = [inner, "top", "bottom", outer].map(at);
      const spot = spots.find((candidate) => candidate.free && !candidate.moved) ||
        spots.find((candidate) => candidate.free) || spots[0];

      this.card.style.left = Math.round(spot.left - map.left - this.element.clientLeft) + "px";
      this.card.style.top = Math.round(spot.top - map.top - this.element.clientTop) + "px";
    }

    // Everything else of the controls that can be seen: the hint keeps off it.
    others(element) {
      const selector = "a, button, input, .dt-map-bar, .leaflet-control-attribution";

      return Array.from(this.controls.querySelectorAll(selector)).filter((other) => {
        return other !== element && !other.contains(element) && !element.contains(other) && this.visible(other);
      }).map((other) => other.getBoundingClientRect());
    }
  }

  App.MapHints = {
    applies(controller) {
      return document.body.matches(PAGES) &&
        Boolean(controller.element.querySelector(".leaflet-control-container"));
    },

    setup(controller) {
      return new MapHints(controller);
    }
  };
}).call(this);
