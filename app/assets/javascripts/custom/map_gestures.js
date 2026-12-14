// How a map takes the mouse wheel and the fingers, the same on every map: the wheel alone
// scrolls the page and zooms the map only with Ctrl (on a Mac ⌘) held; one finger scrolls
// the page and two fingers move the map. Whoever tries it otherwise sees a hint across
// the map, in one wording and one look (map_controls.scss, .dt-map-gesture-hint).
//
// Leaflet does it through leaflet-gesture-handling, Mapbox through its cooperative
// gestures; both get the wording from here. VirtualCity knows no such thing, so guard()
// does it for a 3D map.
(function() {
  "use strict";

  const TEXT = {
    scroll: "Zum Zoomen der Karte Strg + Scrollen verwenden",
    scrollMac: "Zum Zoomen der Karte ⌘ + Scrollen verwenden",
    touch: "Zum Verschieben der Karte zwei Finger verwenden"
  };

  // The hint stays this long after the last turn of the wheel, as on a Leaflet map.
  const DURATION = 1000;

  // Cesium (VirtualCity): CameraEventType.WHEEL and KeyboardEventModifier.CTRL.
  const CESIUM_WHEEL = 3;
  const CESIUM_CTRL = 1;

  const mac = () => /Mac|iPhone|iPad|iPod/.test(navigator.platform || navigator.userAgent);

  window.App = window.App || {};

  App.MapGestures = {
    TEXT: TEXT,

    // gestureHandlingOptions of a Leaflet map
    leaflet: function() {
      return { text: TEXT, duration: DURATION };
    },

    // the locale of a Mapbox map, for its cooperative gestures
    mapboxLocale: function() {
      return {
        "ScrollZoomBlocker.CtrlMessage": TEXT.scroll,
        "ScrollZoomBlocker.CmdMessage": TEXT.scrollMac,
        "TouchPanBlocker.Message": TEXT.touch
      };
    },

    // A VirtualCity map: element is the map, scene the Cesium scene once the 3D map is
    // there. Returns a function that takes the guard down again.
    guard: function(element, scene) {
      const hint = document.createElement("div");
      const camera = scene && scene.screenSpaceCameraController;
      const canvas = scene && scene.canvas;
      let timer = null;
      let fingers = 0;

      hint.className = "dt-map-gesture-hint";
      hint.setAttribute("aria-hidden", "true");
      element.appendChild(hint);

      const show = function(text) {
        hint.textContent = text;
        hint.classList.add("-shown");
        window.clearTimeout(timer);
        timer = window.setTimeout(function() { hint.classList.remove("-shown"); }, DURATION);
      };

      const hide = function() {
        window.clearTimeout(timer);
        hint.classList.remove("-shown");
      };

      // With Ctrl held the wheel zooms the 3D map, and not the page.
      if (camera && Array.isArray(camera.zoomEventTypes)) {
        camera.zoomEventTypes = camera.zoomEventTypes.concat([{ eventType: CESIUM_WHEEL, modifier: CESIUM_CTRL }]);
      }

      // Caught on the way down, before the 3D map hears of it.
      const onWheel = function(event) {
        if (event.ctrlKey || event.metaKey) {
          event.preventDefault();
          hide();
          return;
        }

        event.stopPropagation();
        show(mac() ? TEXT.scrollMac : TEXT.scroll);
      };

      // One finger leaves the 3D map alone and scrolls the page; two fingers turn it and
      // zoom it. In the larger view, where no page lies behind, one finger moves it.
      const fit = function() {
        const expanded = element.classList.contains("expanded");

        if (camera) camera.enableInputs = fingers !== 1 || expanded;
        if (canvas) canvas.style.touchAction = expanded ? "none" : "pan-x pan-y";
      };

      const onTouch = function(event) {
        fingers = event.touches.length;
        fit();

        if (fingers > 1) hide();
      };

      const onTouchMove = function(event) {
        if (event.touches.length === 1 && !element.classList.contains("expanded")) {
          show(TEXT.touch);
        }
      };

      const expansion = new MutationObserver(fit);

      element.addEventListener("wheel", onWheel, { capture: true, passive: false });
      element.addEventListener("touchstart", onTouch, { capture: true, passive: true });
      element.addEventListener("touchend", onTouch, { capture: true, passive: true });
      element.addEventListener("touchcancel", onTouch, { capture: true, passive: true });
      element.addEventListener("touchmove", onTouchMove, { capture: true, passive: true });
      expansion.observe(element, { attributes: true, attributeFilter: ["class"] });
      fit();

      return function() {
        window.clearTimeout(timer);
        expansion.disconnect();
        element.removeEventListener("wheel", onWheel, { capture: true });
        element.removeEventListener("touchstart", onTouch, { capture: true });
        element.removeEventListener("touchend", onTouch, { capture: true });
        element.removeEventListener("touchcancel", onTouch, { capture: true });
        element.removeEventListener("touchmove", onTouchMove, { capture: true });
        hint.remove();
        if (camera) camera.enableInputs = true;
      };
    }
  };

  // Every Leaflet map of the pages of the citizens takes the wording from here. Leaflet and
  // its plugin are loaded before this file (application.js).
  if (window.L && L.Map && L.Map.mergeOptions) {
    L.Map.mergeOptions({ gestureHandlingOptions: App.MapGestures.leaflet() });
  }
})();
