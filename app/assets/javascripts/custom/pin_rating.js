(function() {
  "use strict";

  var ROW_SELECTOR = "[data-pin-rating]";
  var BUTTON_SELECTOR = ROW_SELECTOR + " button[data-value]";

  // Thumbs up and thumbs down in the popup of a point-of-interest pin. The
  // server sends the whole row state (see PinRatingsHelper#pin_rating_data)
  // with the popup data and answers every rating with the new state, which
  // replaces the row. Maps listen to "pin-rating:changed" on the document to
  // update the badges of the pin.
  App.PinRating = {
    BADGE_MAX: 99,

    html: function(pinId, rating) {
      var escape = App.MapPopupCard.escapeHtml;
      var reasonId = "pin-rating-reason-" + escape(pinId);
      var showReason = !rating.can_rate && rating.reason_html;
      var html = "<div class=\"map-popup-card--rating\" data-pin-rating" +
        " data-pin-id=\"" + escape(pinId) + "\" data-url=\"" + escape(rating.url) + "\"" +
        " data-state=\"" + escape(JSON.stringify(rating)) + "\">" +
        "<div class=\"map-popup-card--rating-buttons\">";

      html += App.PinRating.buttonHtml("up", rating, showReason ? reasonId : null);

      if (!rating.up_only) {
        html += App.PinRating.buttonHtml("down", rating, showReason ? reasonId : null);
      }

      html += "</div>";

      if (showReason) {
        // Comes rendered and sanitised from the server; it may hold a sign-in link.
        html += "<div class=\"map-popup-card--rating-reason\" id=\"" + reasonId + "\" tabindex=\"-1\">" +
          rating.reason_html + "</div>";
      }

      html += "<div class=\"map-popup-card--rating-status show-for-sr\" role=\"status\"></div>";

      return html + "</div>";
    },

    buttonHtml: function(value, rating, describedBy) {
      var escape = App.MapPopupCard.escapeHtml;
      var count = rating[value] || 0;
      var label = (rating.labels && rating.labels[value]) || value;
      var pressed = rating.mine === value;

      return "<button type=\"button\" class=\"map-popup-card--rating-button" + (pressed ? " -active" : "") + "\"" +
        " data-value=\"" + value + "\"" +
        " aria-pressed=\"" + pressed + "\"" +
        " aria-label=\"" + escape(label + ": " + count) + "\"" +
        (describedBy ? " aria-describedby=\"" + describedBy + "\"" : "") +
        (rating.can_rate ? "" : " disabled") + ">" +
        "<i class=\"fas fa-thumbs-" + value + "\" aria-hidden=\"true\"></i>" +
        "<span aria-hidden=\"true\">" + escape(count) + "</span>" +
        "</button>";
    },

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

    csrfToken: function() {
      var meta = document.querySelector("meta[name='csrf-token']");

      return meta ? meta.getAttribute("content") : "";
    },

    send: function(button) {
      var row = button.closest(ROW_SELECTOR);
      var state = JSON.parse(row.getAttribute("data-state"));
      var value = button.getAttribute("data-value");
      var withdraw = state.mine === value;

      row.querySelectorAll("button").forEach(function(other) {
        other.disabled = true;
      });

      fetch(row.getAttribute("data-url"), {
        method: withdraw ? "DELETE" : "POST",
        credentials: "same-origin",
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": App.PinRating.csrfToken()
        },
        body: withdraw ? null : JSON.stringify({ value: value })
      })
        .then(function(response) {
          return response.json().then(function(rating) {
            return { ok: response.ok, rating: rating };
          });
        })
        .then(function(result) {
          App.PinRating.replaceRow(row, result.rating, value);

          if (result.ok) {
            App.PinRating.announceChange(row.getAttribute("data-pin-id"), result.rating);
          }
        })
        .catch(function() {
          App.PinRating.replaceRow(row, state, value, state.labels && state.labels.failed);
        });
    },

    replaceRow: function(row, rating, focusValue, message) {
      var wrapper = document.createElement("div");
      wrapper.innerHTML = App.PinRating.html(row.getAttribute("data-pin-id"), rating);

      var newRow = wrapper.firstChild;
      row.parentNode.replaceChild(newRow, row);

      var button = newRow.querySelector("button[data-value='" + focusValue + "']");

      // A refused rating disables the buttons; the reason then takes the focus,
      // so that keyboard users stay in the popup and hear why.
      var reason = newRow.querySelector(".map-popup-card--rating-reason");

      if (button && !button.disabled) {
        button.focus();
      } else if (reason) {
        reason.focus();
      }

      var status = newRow.querySelector("[role='status']");
      var label = rating.labels && rating.labels[focusValue];
      status.textContent = message || (label ? label + ": " + (rating[focusValue] || 0) : "");
    },

    announceChange: function(pinId, rating) {
      document.dispatchEvent(new CustomEvent("pin-rating:changed", {
        detail: { id: parseInt(pinId, 10), up: rating.up, down: rating.down }
      }));
    },

    // Leaflet stops clicks inside a popup from bubbling, so the row listens
    // in the capture phase.
    initialize: function() {
      if (App.PinRating.initialized) {
        return;
      }

      App.PinRating.initialized = true;

      document.addEventListener("click", function(event) {
        var button = event.target.closest && event.target.closest(BUTTON_SELECTOR);

        if (button && !button.disabled) {
          event.preventDefault();
          App.PinRating.send(button);
        }
      }, true);
    }
  };

  App.PinRating.initialize();
}).call(this);
