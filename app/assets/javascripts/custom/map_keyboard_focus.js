(function() {
  "use strict";

  const FOCUSABLE_SELECTOR =
    'a[href], button, input, select, textarea, [tabindex], area, iframe, [contenteditable]';

  // A map that asks for it (data-keyboard-controls) keeps its buttons within reach of the
  // keyboard: the larger view, zooming and, in the larger view, searching and locating.
  const CONTROLS_SELECTOR =
    '.control-button, .leaflet-control-zoom a, .leaflet-control-locate a, ' +
    '.leaflet-geosearch-bar input, .leaflet-geosearch-bar button';

  App.MapKeyboardFocus = {
    neutralize(container) {
      if (!container) return;

      this.removeFromTabOrder(container);
      this.observe(container);
    },

    removeFromTabOrder(container) {
      if (container.getAttribute("tabindex") !== "-1") {
        container.setAttribute("tabindex", "-1");
      }

      const keepControls = container.dataset.keyboardControls === "true";

      container.querySelectorAll(FOCUSABLE_SELECTOR).forEach((element) => {
        if (keepControls && element.matches(CONTROLS_SELECTOR)) return;

        if (element.getAttribute("tabindex") !== "-1") {
          element.setAttribute("tabindex", "-1");
        }
      });

      if (keepControls) {
        this.hideMapPanes(container);
      }
    },

    // Where the buttons are announced, the picture of the map itself stays silent.
    hideMapPanes(container) {
      container.querySelectorAll(".leaflet-map-pane").forEach((pane) => {
        if (pane.getAttribute("aria-hidden") !== "true") {
          pane.setAttribute("aria-hidden", "true");
        }
      });
    },

    observe(container) {
      if (container.dataset.keyboardFocusObserved) return;

      container.dataset.keyboardFocusObserved = "true";

      let scheduled = false;
      const observer = new MutationObserver(() => {
        if (scheduled) return;

        scheduled = true;
        setTimeout(() => {
          scheduled = false;
          this.removeFromTabOrder(container);
        }, 100);
      });

      observer.observe(container, { childList: true, subtree: true });
    }
  };
}).call(this);
