// The larger view of a map in the redesigned frontend. The map does not cover the whole
// window: it grows out of its place into a large rounded sheet and shrinks back into it,
// the page behind it turns light and blurred meanwhile (custom_new_design/map_larger_view.scss).
// On a phone the sheet takes the whole screen.
//
// While the view is open:
// - an empty block of the map's size keeps its place, so the page does not jump;
// - two elements beside the map draw the blurred page and the shadow of the sheet. They
//   stand in the same stacking context as the map, so they rise wherever the map rises;
// - the host of the map carries the class -map-larger and the edges of the sheet as
//   --map-larger-top, -right, -bottom and -left (px, from the window's edges; 0 on a phone).
//
// The host is the nearest [data-map-companion], else the strip of the detail page
// (.dt-detail-place), else the parent of the map. A companion holds what stands in the
// sheet together with the map (buttons, a list): the focus may move there and a click
// there does not close the view. .-map-larger-instant on the host leaves out the movement.
//
// The map is at its final size from the first moment, so its picture is never stretched:
// it is moved to where its place is and cut to that shape, and both are let go.
(function() {
  "use strict";

  var GROW = { duration: 340, easing: "cubic-bezier(0.2, 0.8, 0.2, 1)" };
  var SHRINK = { duration: 240, easing: "cubic-bezier(0.4, 0, 0.2, 1)", fill: "forwards" };
  var PHONE = "(max-width: 767px)";
  var held = [];

  function recordOf(element) {
    return held.find(function(record) {
      return record.element === element;
    });
  }

  function hostOf(element) {
    return element.closest("[data-map-companion]") ||
      element.closest(".dt-detail-place") ||
      element.parentElement;
  }

  function still(record) {
    return record.host.classList.contains("-map-larger-instant") ||
      !!(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
  }

  function phone() {
    return !!(window.matchMedia && window.matchMedia(PHONE).matches);
  }

  // The edges of the sheet: 6 % of the window's height above and below, 5 % of its width
  // left and right.
  function measure(host) {
    var y = phone() ? 0 : Math.round(window.innerHeight * 0.06);
    var x = phone() ? 0 : Math.round(window.innerWidth * 0.05);

    host.style.setProperty("--map-larger-top", y + "px");
    host.style.setProperty("--map-larger-bottom", y + "px");
    host.style.setProperty("--map-larger-left", x + "px");
    host.style.setProperty("--map-larger-right", x + "px");
  }

  function forget(host) {
    ["top", "bottom", "left", "right"].forEach(function(edge) {
      host.style.removeProperty("--map-larger-" + edge);
    });
  }

  // The corners of the map in its place. At the foot of a sheet of the detail page only
  // the lower corners are round; a strip of its own is a card.
  function cornersOf(element, host) {
    if (host.classList.contains("dt-detail-place")) {
      return host.classList.contains("-alone") ? "14px" : "0px 0px 14px 14px";
    }

    var style = window.getComputedStyle(element);

    return [
      style.borderTopLeftRadius,
      style.borderTopRightRadius,
      style.borderBottomRightRadius,
      style.borderBottomLeftRadius
    ].map(function(corner) {
      return (corner || "0px").split(" ")[0];
    }).join(" ");
  }

  // The large map, seen where its place is.
  function inPlace(record) {
    var spot = record.spot.getBoundingClientRect();
    var large = record.element.getBoundingClientRect();
    var x = spot.left + spot.width / 2 - (large.left + large.width / 2);
    var y = spot.top + spot.height / 2 - (large.top + large.height / 2);
    var cutX = Math.max((large.width - spot.width) / 2, 0);
    var cutY = Math.max((large.height - spot.height) / 2, 0);

    return {
      transform: "translate(" + x + "px, " + y + "px)",
      clipPath: "inset(" + cutY + "px " + cutX + "px " + cutY + "px " + cutX + "px round " + record.corners + ")"
    };
  }

  function atLarge(element) {
    var corner = window.getComputedStyle(element).borderTopLeftRadius || "0px";

    return {
      transform: "translate(0px, 0px)",
      clipPath: "inset(0px 0px 0px 0px round " + corner + " " + corner + " " + corner + " " + corner + ")"
    };
  }

  function piece(className) {
    var element = document.createElement("div");

    element.className = className;
    element.setAttribute("aria-hidden", "true");

    return element;
  }

  function release(record) {
    [record.spot, record.backdrop, record.shadow].forEach(function(element) {
      if (element.parentNode) {
        element.parentNode.removeChild(element);
      }
    });

    held = held.filter(function(other) {
      return other !== record;
    });

    var shared = held.some(function(other) {
      return other.host === record.host;
    });

    if (!shared) {
      record.host.classList.remove("-map-larger", "is-shrinking");
      forget(record.host);
    }
  }

  // A map that was replaced while it was large (a tab loaded anew) leaves nothing behind.
  function sweep() {
    held.filter(function(record) {
      return !record.element.isConnected;
    }).forEach(release);
  }

  function collapse(element) {
    if (!element || !window.App || !App.Map || !App.Map.maps) {
      return;
    }

    var instance = App.Map.maps.find(function(mapInstance) {
      return mapInstance.element === element;
    });

    if (instance && instance.collapseMap) {
      instance.collapseMap();
    }
  }

  App.MapLargerView = {
    // Every map of the redesigned frontend. The places of interest keep the larger view of
    // their own until their block names itself a companion (footer_phases/point_of_interest.scss).
    handles: function(element) {
      if (!element.closest("body.custom-new-design")) {
        return false;
      }

      return !(element.closest(".dt-places") && !element.closest("[data-map-companion]"));
    },

    // Before the map leaves its place: what it looks like there, and what keeps the place.
    hold: function(element) {
      sweep();

      if (recordOf(element)) {
        return;
      }

      var host = hostOf(element);
      var rect = element.getBoundingClientRect();
      var style = window.getComputedStyle(element);
      var record = {
        element: element,
        host: host,
        corners: cornersOf(element, host),
        spot: piece("map-larger-spot"),
        backdrop: piece("map-larger-backdrop"),
        shadow: piece("map-larger-shadow")
      };

      record.spot.style.width = rect.width + "px";
      record.spot.style.height = rect.height + "px";
      record.spot.style.marginTop = style.marginTop;
      record.spot.style.marginBottom = style.marginBottom;

      element.parentNode.insertBefore(record.shadow, element.nextSibling);
      element.parentNode.insertBefore(record.backdrop, element.nextSibling);
      element.parentNode.insertBefore(record.spot, element.nextSibling);

      host.classList.remove("is-shrinking");
      host.classList.add("-map-larger");
      measure(host);
      held.push(record);
    },

    grow: function(element) {
      var record = recordOf(element);

      if (!record || still(record) || !element.animate) {
        return;
      }

      element.animate([inPlace(record), atLarge(element)], GROW);
    },

    shrink: function(element, done) {
      var record = recordOf(element);

      if (!record) {
        done();
        return;
      }

      if (record.host.classList.contains("is-shrinking")) {
        return;
      }

      var finish = function() {
        done();
        release(record);
      };

      if (still(record) || !element.animate) {
        finish();
        return;
      }

      element.getAnimations().forEach(function(animation) {
        animation.cancel();
      });

      record.host.classList.add("is-shrinking");
      record.backdrop.classList.add("-out");
      record.shadow.classList.add("-out");

      var animation = element.animate([atLarge(element), inPlace(record)], SHRINK);

      animation.onfinish = function() {
        finish();
        animation.cancel();
      };
    }
  };

  // A click on the blurred page closes the view.
  document.addEventListener("click", function(event) {
    var target = event.target;

    if (!target.classList || !target.classList.contains("map-larger-backdrop")) {
      return;
    }

    var record = held.find(function(candidate) {
      return candidate.backdrop === target;
    });

    if (record) {
      collapse(record.element);
    }
  });

  // Who leaves the larger view with the keyboard closes it: the focus never sits on
  // something the sheet covers.
  document.addEventListener("focusin", function(event) {
    sweep();

    held.slice().forEach(function(record) {
      var companion = record.host.matches("[data-map-companion]") ? record.host : null;

      if (record.element.contains(event.target) || (companion && companion.contains(event.target))) {
        return;
      }

      if (record.element.classList.contains("expanded")) {
        collapse(record.element);
      }
    });
  });

  window.addEventListener("resize", function() {
    held.forEach(function(record) {
      measure(record.host);
    });
  });
}).call(this);
