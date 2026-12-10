(function() {
  "use strict";

  // The counts of a rated point of interest as badges on its pin. The thumbs
  // themselves sit in the popup of the pin (App.MapPopupVote); after a click
  // there the maps hear "pin-rating:changed" on the document and redraw the
  // badges.
  App.PinRating = {
    BADGE_MAX: 99,

    // The text a badge on the pin shows; nothing below 1.
    badgeText: function(count) {
      count = parseInt(count, 10) || 0;

      if (count < 1) {
        return null;
      }

      return count > App.PinRating.BADGE_MAX ? App.PinRating.BADGE_MAX + "+" : String(count);
    },

    // Badges for a Leaflet marker, each a thumb with its count; up above down,
    // hidden from screen readers
    // because the popup carries the counts.
    badgesHtml: function(rating) {
      if (!rating) {
        return "";
      }

      var up = App.PinRating.badgeText(rating.up);
      var down = App.PinRating.badgeText(rating.down);

      if (!up && !down) {
        return "";
      }

      return "<span class=\"map-marker--rating-badges\" aria-hidden=\"true\">" +
        (up ? "<span class=\"map-marker--rating-badge -up\"><i class=\"fas fa-thumbs-up\"></i>" + up + "</span>" : "") +
        (down ? "<span class=\"map-marker--rating-badge -down\"><i class=\"fas fa-thumbs-down\"></i>" + down + "</span>" : "") +
        "</span>";
    },

    announceChange: function(pinId, rating) {
      document.dispatchEvent(new CustomEvent("pin-rating:changed", {
        detail: { id: parseInt(pinId, 10), up: rating.up, down: rating.down }
      }));
    }
  };
}).call(this);
