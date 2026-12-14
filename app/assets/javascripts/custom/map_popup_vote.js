(function() {
  "use strict";

  var HOLDER = "[data-map-popup-vote]";
  var BUTTON = HOLDER + " button[data-side]";
  var LAYER = ".map-popup-card--layer";
  var SKIPPED_FIELDS = /^(authenticity_token|_method|utf8)$/;

  // The support or rating at the bottom of a popup card (App.MapPopupCard).
  // The server sends the whole state with the popup data
  // (MapPopupCardsHelper#map_popup_vote). A click sends the side taken the way
  // a click on the tile of the entry does, then the popup data is read again
  // and the buttons are redrawn from it. Who may not take part gets the reason
  // as a layer over the card, with the way to sign in where that helps.
  App.MapPopupVote = {
    html: function(vote) {
      var self = App.MapPopupVote;
      var escape = App.MapPopupCard.escapeHtml;
      var labels = vote.labels || {};
      var sides = vote.down === undefined || vote.down === null ? ["up"] : ["up", "down"];

      return "<div class=\"map-popup-card--vote -" + (vote.kind === "support" ? "support" : "rating") +
        (vote.interactive ? "" : " -static") + "\" data-map-popup-vote" +
        " data-state=\"" + escape(JSON.stringify(vote)) + "\"" +
        " role=\"group\" aria-label=\"" + escape(labels.group) + "\">" +
        sides.map(function(side) { return self.sideHtml(vote, side); }).join("") +
        "<span class=\"map-popup-card--vote-status show-for-sr\" role=\"status\"></span>" +
        "</div>";
    },

    // A button where there is something to do, the bare count where there is not.
    sideHtml: function(vote, side) {
      var escape = App.MapPopupCard.escapeHtml;
      var labels = vote.labels || {};
      var pressed = vote.mine === side;
      var inner = "<i class=\"" + (pressed ? "fas" : "far") + " fa-thumbs-" + side + "\" aria-hidden=\"true\"></i>" +
        "<span class=\"map-popup-card--vote-count\" aria-hidden=\"true\">" + escape(labels[side + "_text"]) + "</span>" +
        (side === "up" && labels.goal_text ?
          "<span class=\"map-popup-card--vote-goal\" aria-hidden=\"true\">" + escape(labels.goal_text) + "</span>" : "");

      if (!vote.interactive) {
        return "<span class=\"map-popup-card--vote-button -" + side + " -static\">" + inner +
          "<span class=\"show-for-sr\">" + escape(labels[side]) + "</span></span>";
      }

      return "<button type=\"button\" class=\"map-popup-card--vote-button -" + side + (pressed ? " -active" : "") + "\"" +
        " data-side=\"" + side + "\" aria-pressed=\"" + pressed + "\"" +
        " aria-label=\"" + escape(labels[side]) + "\">" + inner + "</button>";
    },

    state: function(holder) {
      return JSON.parse(holder.getAttribute("data-state"));
    },

    press: function(button) {
      var self = App.MapPopupVote;
      var holder = button.closest(HOLDER);
      var vote = self.state(holder);
      var side = button.getAttribute("data-side");
      var undo = vote.mine === side;

      if (holder.classList.contains("-busy")) {
        return;
      }

      if (!vote.can_vote) {
        self.showLayer(holder, vote.reason_html, vote, side);
        return;
      }

      // A side taken that cannot be taken back is only changed.
      if (undo && !vote.urls.undo) {
        return;
      }

      holder.classList.add("-busy");

      self.send(vote, side, undo)
        .done(function() { self.refresh(holder, vote, side, false); })
        .fail(function() { self.refresh(holder, vote, side, true); });
    },

    send: function(vote, side, undo) {
      var url = vote.urls[undo ? "undo" : side];

      if (vote.transport === "json") {
        return $.ajax(url, {
          type: undo ? "DELETE" : "POST",
          dataType: "json",
          contentType: "application/json",
          data: undo ? null : JSON.stringify({ value: side })
        });
      }

      // The answer is the script a click on the tile gets: it redraws the tiles of the page.
      return $.ajax(url, { type: "POST", dataType: "script", data: $.param(App.MapPopupVote.fields(vote)) });
    },

    // The hidden fields of the buttons on the tile of the entry, where the page
    // shows one: with them the answer keeps the look of that tile.
    fields: function(vote) {
      var form = vote.holder ? $(vote.holder).find("form").first() : $();

      if (form.length) {
        return form.serializeArray().filter(function(field) {
          return !SKIPPED_FIELDS.test(field.name);
        });
      }

      return Object.keys(vote.fields || {}).map(function(name) {
        return { name: name, value: vote.fields[name] };
      });
    },

    // Reads the popup data again and redraws the buttons from it.
    refresh: function(holder, vote, side, failed) {
      var self = App.MapPopupVote;

      $.ajax(vote.refresh_url, { type: "GET", dataType: "json", cache: false })
        .done(function(data) {
          var card = data.card || {};
          var fresh = card.vote;

          if (!fresh || !holder.parentNode) {
            holder.classList.remove("-busy");
            return;
          }

          var newHolder = self.replace(holder, fresh, side);

          if (card.type === "point_of_interest") {
            self.announce(card.id, fresh);
          }

          if (failed) {
            self.showLayer(newHolder, fresh.can_vote ? null : fresh.reason_html, fresh, side);
          }
        })
        .fail(function() {
          holder.classList.remove("-busy");
          self.showLayer(holder, null, vote, side);
        });
    },

    replace: function(holder, vote, side) {
      var wrapper = document.createElement("div");
      wrapper.innerHTML = App.MapPopupVote.html(vote);

      var newHolder = wrapper.firstChild;
      holder.parentNode.replaceChild(newHolder, holder);
      newHolder.classList.add("-fresh");

      var button = newHolder.querySelector("button[data-side='" + side + "']");

      if (button) {
        button.focus();
      }

      newHolder.querySelector("[role='status']").textContent = (vote.labels && vote.labels[side]) || "";

      return newHolder;
    },

    // The badges on the pin of a point of interest follow its counts.
    announce: function(id, vote) {
      App.PinRating.announceChange(id, { up: vote.up, down: vote.down || 0 });
    },

    // The reason somebody cannot take part, or that a click did not get
    // through, as a layer over the card. The card behind it rests meanwhile.
    showLayer: function(holder, reasonHtml, vote, side) {
      var escape = App.MapPopupCard.escapeHtml;
      var labels = vote.labels || {};
      var card = holder.closest(".map-popup-card--content");

      if (!card || card.querySelector(LAYER)) {
        return;
      }

      var layer = document.createElement("div");
      // The button to sign in only where the reason does not link there itself.
      var signIn = reasonHtml && vote.sign_in_url && !/<a\s/i.test(reasonHtml);

      layer.className = "map-popup-card--layer";
      layer.setAttribute("role", "group");
      layer.setAttribute("aria-label", labels.reason || "");
      layer.setAttribute("tabindex", "-1");
      layer.setAttribute("data-side", side);
      // The reason comes rendered and sanitised from the server; it may hold links.
      layer.innerHTML =
        "<span class=\"map-popup-card--layer-icon\" aria-hidden=\"true\">" +
        "<i class=\"fas fa-" + (signIn ? "lock" : "info-circle") + "\"></i></span>" +
        "<div class=\"map-popup-card--layer-text\">" + (reasonHtml || escape(labels.failed)) + "</div>" +
        (signIn ?
          "<a class=\"map-popup-card--layer-action js-auth-window\" href=\"" + escape(vote.sign_in_url) + "\">" +
          escape(labels.sign_in) + "</a>" : "") +
        "<button type=\"button\" class=\"map-popup-card--layer-back\">" + escape(labels.back) + "</button>";

      Array.prototype.forEach.call(card.children, function(child) {
        child.inert = true;
      });

      card.classList.add("-layered");
      card.appendChild(layer);
      // The card may have grown: the map keeps it in view.
      card.dispatchEvent(new CustomEvent("map-popup-card:resized", { bubbles: true }));
      layer.focus({ preventScroll: true });
    },

    hideLayer: function(layer) {
      var card = layer.closest(".map-popup-card--content");
      var side = layer.getAttribute("data-side");

      card.removeChild(layer);
      card.classList.remove("-layered");

      Array.prototype.forEach.call(card.children, function(child) {
        child.inert = false;
      });

      var button = card.querySelector("button[data-side='" + side + "']") || card.querySelector(BUTTON);

      if (button) {
        button.focus();
      }
    },

    // Leaflet stops clicks inside a popup from bubbling, so the buttons are
    // listened to in the capture phase.
    initialize: function() {
      var self = App.MapPopupVote;

      if (self.initialized) {
        return;
      }

      self.initialized = true;

      document.addEventListener("click", function(event) {
        if (!event.target.closest) {
          return;
        }

        var button = event.target.closest(BUTTON);
        var back = event.target.closest(LAYER + " .map-popup-card--layer-back");

        if (button) {
          event.preventDefault();
          self.press(button);
        } else if (back) {
          // The layer leaves the page with this click: a map that no longer
          // finds it inside the card would take it for a click beside the
          // card and close it.
          event.preventDefault();
          event.stopPropagation();
          self.hideLayer(back.closest(LAYER));
        }
      }, true);

      // Escape leaves the layer first, the popup stays open.
      document.addEventListener("keydown", function(event) {
        var layer = event.key === "Escape" && event.target.closest && event.target.closest(LAYER);

        if (layer) {
          event.preventDefault();
          event.stopPropagation();
          self.hideLayer(layer);
        }
      }, true);
    }
  };

  App.MapPopupVote.initialize();
}).call(this);
