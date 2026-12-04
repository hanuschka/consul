// The larger view of the map on the redesigned detail page. The map grows out of its strip
// into a large sheet and shrinks back into it; the page behind is blurred meanwhile
// (resource_page/detail.scss). The map is at its final size from the first moment, so its
// picture is never stretched: it is moved to where the strip is and cut to the strip's
// shape, and both are let go.
(function() {
  "use strict";

  var GROW = { duration: 340, easing: "cubic-bezier(0.2, 0.8, 0.2, 1)" };
  var SHRINK = { duration: 240, easing: "cubic-bezier(0.4, 0, 0.2, 1)", fill: "forwards" };

  function placeOf(element) {
    return element.closest(".dt-detail-place");
  }

  function still() {
    return !!(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
  }

  // The large map, seen where the strip is.
  function inStrip(element) {
    var strip = placeOf(element).getBoundingClientRect();
    var large = element.getBoundingClientRect();
    var x = strip.left + strip.width / 2 - (large.left + large.width / 2);
    var y = strip.top + strip.height / 2 - (large.top + large.height / 2);
    var cutX = Math.max((large.width - strip.width) / 2, 0);
    var cutY = Math.max((large.height - strip.height) / 2, 0);
    // At the foot of a sheet only the lower corners are round; a strip of its own is a card.
    var corners = placeOf(element).classList.contains("-alone") ? "14px" : "0px 0px 14px 14px";

    return {
      transform: "translate(" + x + "px, " + y + "px)",
      clipPath: "inset(" + cutY + "px " + cutX + "px " + cutY + "px " + cutX + "px round " + corners + ")"
    };
  }

  function atLarge(element) {
    var corner = window.getComputedStyle(element).borderTopLeftRadius || "0px";

    return {
      transform: "translate(0px, 0px)",
      clipPath: "inset(0px 0px 0px 0px round " + corner + " " + corner + " " + corner + " " + corner + ")"
    };
  }

  // The open larger view of a map whose buttons the keyboard reaches (keyboard_controls
  // of Shared::MapComponent), wherever it stands: detail page, side column of a project.
  function expandedMap() {
    return document.querySelector(".map_location.expanded[data-keyboard-controls='true']");
  }

  function collapse(expanded) {
    if (!expanded || !window.App || !App.Map || !App.Map.maps) {
      return;
    }

    var instance = App.Map.maps.find(function(mapInstance) {
      return mapInstance.element === expanded;
    });

    if (instance && instance.collapseMap) {
      instance.collapseMap();
    }
  }

  App.MapLargerView = {
    handles: function(element) {
      return !!placeOf(element);
    },

    grow: function(element) {
      placeOf(element).classList.remove("is-shrinking");

      if (still() || !element.animate) {
        return;
      }

      element.animate([inStrip(element), atLarge(element)], GROW);
    },

    shrink: function(element, done) {
      var place = placeOf(element);

      if (place.classList.contains("is-shrinking")) {
        return;
      }

      if (still() || !element.animate) {
        done();
        return;
      }

      element.getAnimations().forEach(function(animation) {
        animation.cancel();
      });

      place.classList.add("is-shrinking");

      var animation = element.animate([atLarge(element), inStrip(element)], SHRINK);

      animation.onfinish = function() {
        done();
        animation.cancel();
        place.classList.remove("is-shrinking");
      };
    }
  };

  // A click beside the map closes it. The blurred page is drawn by the strip of the map
  // itself (.dt-detail-place::before), so that click arrives at the strip.
  document.addEventListener("click", function(event) {
    var place = event.target;

    if (!place.classList || !place.classList.contains("dt-detail-place")) {
      return;
    }

    collapse(place.querySelector(".map_location.expanded"));
  });

  // Who leaves the larger view with the keyboard closes it: the focus never sits on
  // something the map covers.
  document.addEventListener("focusin", function(event) {
    var expanded = expandedMap();

    if (expanded && !expanded.contains(event.target)) {
      collapse(expanded);
    }
  });
}).call(this);
