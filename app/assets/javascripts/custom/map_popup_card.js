(function() {
  "use strict";

  var POPUP_CLASS = "map-popup-card";
  var WIDTH = 300;
  // A map narrower than this has no room for a card next to its marker: the
  // card docks at the bottom of the map instead.
  var DOCK_BELOW = 520;
  // The air between an open card and the edge of a Mapbox map, and the height
  // of the tip Mapbox draws between a card and its marker.
  var MAPBOX_EDGE = 12;
  var MAPBOX_TIP = 10;
  // What lies over the lower edge of a Mapbox map and would cover a card.
  var MAPBOX_NOTICE = ".mapbox-instruction-overlay";
  var LINK_PATTERN = /^(https?:\/\/|mailto:|tel:)/i;
  // An address on this site or a full web address, nothing else (no javascript:, no data:).
  var IMAGE_PATTERN = /^(https?:\/\/|\/(?!\/))/i;

  // The popup of a map marker, the same on every map and for every module: a
  // small version of the tiles of the lists. The server says which parts a
  // card has (MapPopupCardsHelper#map_popup_card), this script lays them out:
  // image with the pills on it, a line above the title, the title, a short
  // text, lines with a symbol, a short list, chips, the author and at the
  // bottom the support or rating next to a button to the page of the entry.
  // The title is the only link to that page and covers the whole card.
  //
  // Every text of a card is escaped here. Only the keys ending in _html are
  // markup, rendered and sanitised by the server.
  App.MapPopupCard = {
    WIDTH: WIDTH,

    escapeHtml: function(value) {
      return String(value === undefined || value === null ? "" : value)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
    },

    // The card of a marker as the server put it together, or a plain card with the
    // title and the link where a marker carries none. A map library may hand
    // nested data back as text.
    fromProperties: function(properties, moreLabel) {
      var card = properties.card;

      if (typeof card === "string") {
        try {
          card = JSON.parse(card);
        } catch (error) {
          card = null;
        }
      }

      return card || { title: properties.title, url: properties.url, more_label: moreLabel };
    },

    // Icon names end up in a class attribute.
    iconName: function(name) {
      return /^[a-z0-9-]+$/.test(name || "") ? name : "circle";
    },

    // Colours end up in a style attribute, so only plain colour values pass.
    cssColor: function(value) {
      var color = String(value === undefined || value === null ? "" : value).trim();

      return /^(#[0-9a-f]{3,8}|[a-z]+|rgba?\([0-9., %]+\))$/i.test(color) ? color : null;
    },

    iconHtml: function(name, style, color) {
      var safeColor = App.MapPopupCard.cssColor(color);

      return "<i class=\"" + (style === "far" ? "far" : "fas") + " fa-" + App.MapPopupCard.iconName(name) + "\"" +
        (safeColor ? " style=\"color:" + safeColor + "\"" : "") + " aria-hidden=\"true\"></i>";
    },

    // A small picture in place of the icon of a row, e.g. the logo of the provider of an offer.
    rowImageHtml: function(url) {
      if (typeof url !== "string" || !IMAGE_PATTERN.test(url)) {
        return "";
      }

      return "<img class=\"map-popup-card--row-image\" src=\"" + App.MapPopupCard.escapeHtml(url) +
        "\" alt=\"\" loading=\"lazy\">";
    },

    hasImage: function(card) {
      return !!(card && card.image && card.image.url);
    },

    // A card without an image wears a low band with the pattern of the tiles in
    // its place. The server says where a card has no place for an image at all.
    hasBand: function(card) {
      return !!card && !App.MapPopupCard.hasImage(card) && card.image_area !== "none";
    },

    html: function(card) {
      var self = App.MapPopupCard;
      var type = String(card.type || "entry").replace(/[^a-z0-9]+/g, "-");
      var classes = ["map-popup-card--content", "-" + type];

      if (self.hasImage(card)) {
        classes.push("-with-image");
      } else if (self.hasBand(card)) {
        classes.push("-with-band");
      }

      if (card.url) {
        classes.push("-linked");
      }

      return "<div class=\"" + classes.join(" ") + "\">" +
        self.mediaHtml(card) +
        "<div class=\"map-popup-card--body\">" +
        self.pillsHtml(card) +
        self.eyebrowHtml(card) +
        self.titleHtml(card) +
        self.textHtml(card) +
        self.rowsHtml(card) +
        self.detailsHtml(card) +
        self.chipsHtml(card) +
        self.authorHtml(card) +
        "</div>" +
        self.footerHtml(card) +
        "</div>";
    },

    // The image is decorative next to the title. The pills stand on it and once
    // more in the text below: the stylesheet shows one of the two, on the image
    // in a popup, next to the thumbnail in a docked card.
    mediaHtml: function(card) {
      if (App.MapPopupCard.hasBand(card)) {
        return "<div class=\"map-popup-card--media -placeholder\">" + App.MapPopupCard.pillsHtml(card) + "</div>";
      }

      if (!App.MapPopupCard.hasImage(card)) {
        return "";
      }

      // A still frame of the cover video wears a play symbol.
      var video = card.image.cover_video === true;

      return "<div class=\"map-popup-card--media resource-map-popup-image-wrap" + (video ? " -cover-video" : "") + "\">" +
        "<img class=\"map-popup-card--image\" src=\"" + App.MapPopupCard.escapeHtml(card.image.url) + "\" alt=\"\">" +
        (video ? "<span class=\"cover-video-play-icon\" aria-hidden=\"true\"><i class=\"fas fa-play\"></i></span>" : "") +
        (card.image.ai_label_html || "") +
        (card.image.credit_html || "") +
        App.MapPopupCard.pillsHtml(card) +
        "</div>";
    },

    pillsHtml: function(card) {
      var self = App.MapPopupCard;

      if (!Array.isArray(card.pills) || !card.pills.length) {
        return "";
      }

      return "<div class=\"map-popup-card--pills\">" + card.pills.map(function(pill) {
        var color = self.cssColor(pill.color);
        var symbol = "";

        if (pill.icon) {
          symbol = self.iconHtml(pill.icon, pill.icon_style, pill.color);
        } else if (pill.dot) {
          symbol = "<span class=\"map-popup-card--pill-dot\"" +
            (color ? " style=\"background:" + color + "\"" : "") + " aria-hidden=\"true\"></span>";
        }

        return "<span class=\"map-popup-card--pill\">" + symbol + "<span>" + self.escapeHtml(pill.text) + "</span></span>";
      }).join("") + "</div>";
    },

    eyebrowHtml: function(card) {
      var eyebrow = card.eyebrow;

      if (!eyebrow || !eyebrow.text) {
        return "";
      }

      return "<div class=\"map-popup-card--eyebrow\">" +
        (eyebrow.icon ? App.MapPopupCard.iconHtml(eyebrow.icon, null, eyebrow.color) : "") +
        "<span>" + App.MapPopupCard.escapeHtml(eyebrow.text) + "</span></div>";
    },

    titleHtml: function(card) {
      var escape = App.MapPopupCard.escapeHtml;

      if (!card.url) {
        return "<span class=\"map-popup-card--title\">" + escape(card.title) + "</span>";
      }

      return "<a class=\"map-popup-card--title\" href=\"" + escape(card.url) + "\"" +
        (card.url_external ? " target=\"_blank\" rel=\"noopener\"" : "") + ">" + escape(card.title) + "</a>";
    },

    textHtml: function(card) {
      if (!card.text) {
        return "";
      }

      return "<p class=\"map-popup-card--text" + (card.text_full ? " -full" : "") + "\">" +
        App.MapPopupCard.escapeHtml(card.text) + "</p>";
    },

    // Lines with a symbol; the label is read out by screen readers only.
    rowsHtml: function(card) {
      var self = App.MapPopupCard;
      var escape = self.escapeHtml;

      if (!Array.isArray(card.rows) || !card.rows.length) {
        return "";
      }

      return "<ul class=\"map-popup-card--rows\">" + card.rows.map(function(row) {
        var text = escape(row.text);

        if (row.href && LINK_PATTERN.test(row.href)) {
          text = "<a href=\"" + escape(row.href) + "\"" +
            (row.external ? " target=\"_blank\" rel=\"noopener noreferrer\"" : "") + ">" + text + "</a>";
        } else {
          text = "<span>" + text + "</span>";
        }

        return "<li class=\"map-popup-card--row\">" + (self.rowImageHtml(row.image) || self.iconHtml(row.icon)) +
          (row.label ? "<span class=\"show-for-sr\">" + escape(row.label) + ": </span>" : "") + text + "</li>";
      }).join("") + "</ul>";
    },

    detailsHtml: function(card) {
      var escape = App.MapPopupCard.escapeHtml;

      if (!Array.isArray(card.details) || !card.details.length) {
        return "";
      }

      return "<dl class=\"map-popup-card--details\">" + card.details.map(function(detail) {
        return "<div><dt>" + escape(detail.label) + "</dt><dd>" + escape(detail.value) + "</dd></div>";
      }).join("") + "</dl>";
    },

    chipsHtml: function(card) {
      var self = App.MapPopupCard;
      var escape = self.escapeHtml;

      if (!Array.isArray(card.chips) || !card.chips.length) {
        return "";
      }

      return "<ul class=\"map-popup-card--chips\"" +
        (card.chips_label ? " aria-label=\"" + escape(card.chips_label) + "\"" : "") + ">" +
        card.chips.map(function(chip) {
          var style = "";
          var background = self.cssColor(chip.background);
          var color = self.cssColor(chip.color);
          var kind = String(chip.kind || "plain").replace(/[^a-z0-9]+/g, "-");

          if (background) {
            style += "background-color:" + background + ";";
          }

          if (color) {
            style += "color:" + color + ";";
          }

          return "<li class=\"map-popup-card--chip -" + kind + "\"" + (style ? " style=\"" + style + "\"" : "") + ">" +
            (chip.icon ? self.iconHtml(chip.icon) : "") +
            (chip.label ?
              "<span aria-hidden=\"true\">" + escape(chip.text) + "</span>" +
              "<span class=\"show-for-sr\">" + escape(chip.label) + "</span>" :
              "<span>" + escape(chip.text) + "</span>") +
            "</li>";
        }).join("") + "</ul>";
    },

    authorHtml: function(card) {
      var escape = App.MapPopupCard.escapeHtml;
      var author = card.author;

      if (!author || !author.name) {
        return "";
      }

      return "<div class=\"map-popup-card--author\">" +
        "<span class=\"map-popup-card--author-name\">" + escape(author.name) + "</span>" +
        (author.date ? "<span class=\"map-popup-card--author-date\">" + escape(author.date) + "</span>" : "") +
        "</div>";
    },

    // The support or rating on the left, on the right the pointer to the page
    // of the entry as plain text; the link itself is the title.
    footerHtml: function(card) {
      var vote = card.vote ? App.MapPopupVote.html(card.vote) : "";
      var more = "";

      // Next to the buttons of a support or rating there is room for the short word only.
      var label = vote && card.more_short_label ? card.more_short_label : card.more_label;

      if (card.url && label) {
        more = "<span class=\"map-popup-card--more\" aria-hidden=\"true\">" +
          "<span>" + App.MapPopupCard.escapeHtml(label) + "</span>" +
          "<i class=\"fas fa-" + (card.url_external ? "external-link-alt" : "arrow-right") + "\"></i></span>";
      }

      if (!vote && !more) {
        return "";
      }

      return "<div class=\"map-popup-card--footer" + (vote && more ? " -shared" : "") + "\">" + vote + more + "</div>";
    },

    popupClass: function(card) {
      return POPUP_CLASS + (App.MapPopupCard.hasImage(card) ? " -with-image" : "");
    },

    // A card taller than the map scrolls inside its popup.
    leafletOptions: function(card, map) {
      var options = {
        offset: L.point(0, -30),
        className: App.MapPopupCard.popupClass(card),
        minWidth: WIDTH,
        maxWidth: WIDTH,
        autoPanPaddingTopLeft: L.point(12, 80),
        autoPanPaddingBottomRight: L.point(12, 56)
      };

      if (map) {
        options.maxHeight = Math.max(240, map.getSize().y - 120);
      }

      return options;
    },

    // The offset is the radius of the dot a card belongs to, plus a little air.
    mapboxOptions: function(card) {
      return {
        offset: 16,
        className: App.MapPopupCard.popupClass(card),
        maxWidth: WIDTH + "px"
      };
    },

    // For a Mapbox popup that was opened before its card was known. Without
    // class names (a popup that shows no card) nothing changes.
    decorateMapboxPopup: function(popup, popupClass) {
      if (!popupClass) {
        return;
      }

      popupClass.split(" ").forEach(function(name) {
        popup.addClassName(name);
      });

      popup.setMaxWidth(WIDTH + "px");
    },

    // The one way a Mapbox popup becomes a card, on every map: the class names
    // of its card (options.popupClass, where the popup was opened before its
    // card was known), the name of its close button (options.closeLabel) and
    // its place inside the map. Called once the popup is open and filled.
    finishMapboxPopup: function(map, popup, options) {
      var self = App.MapPopupCard;

      options = options || {};

      self.decorateMapboxPopup(popup, options.popupClass);
      self.labelCloseButton(popup.getElement(), ".mapboxgl-popup-close-button", options.closeLabel);
      self.keepMapboxPopupInView(map, popup);
    },

    // Mapbox puts a popup where it finds room around its marker and leaves the
    // map where it is: a card with too little room above and below its marker
    // ran out of the map. Leaflet moves the map on its own, for Mapbox this
    // does it, once the popup is open and again when its card grows (an image
    // that arrives, a notice in the card). A card taller than the map scrolls
    // inside its popup.
    keepMapboxPopupInView: function(map, popup) {
      var element = popup.getElement();

      if (!element) {
        return;
      }

      var fit = function() {
        App.MapPopupCard.fitMapboxPopup(map, element);
      };

      fit();
      element.addEventListener("map-popup-card:resized", fit);
      // The load of an image does not bubble.
      element.addEventListener("load", fit, true);
    },

    fitMapboxPopup: function(map, element) {
      var container = map.getContainer();

      // A card that opens beyond the edge of the map takes the focus there and
      // the browser scrolls the map to show it. Mapbox scrolls back a moment
      // later; the card is measured where it will lie then.
      container.scrollTop = 0;
      container.scrollLeft = 0;

      var outer = App.MapPopupCard.mapboxRoom(container);
      var content = element.querySelector(".mapboxgl-popup-content");

      if (content) {
        content.style.maxHeight = Math.max(200, Math.round(outer.height) - 2 * MAPBOX_EDGE - MAPBOX_TIP) + "px";
      }

      var move = App.MapPopupCard.moveIntoView(outer, element.getBoundingClientRect(), MAPBOX_EDGE);

      if (move[0] || move[1]) {
        map.panBy(move, { duration: 300 });
      }
    },

    // The room of a map a card may lie in: the map itself, less a notice that
    // lies over its lower edge and would cover the end of the card.
    mapboxRoom: function(container) {
      var outer = container.getBoundingClientRect();
      var bottom = outer.bottom;
      var notice = container.querySelector(MAPBOX_NOTICE);

      if (notice && notice.textContent.trim()) {
        var covered = notice.getBoundingClientRect();

        if (covered.height > 0 && covered.top > outer.top + outer.height / 2) {
          bottom = Math.min(bottom, covered.top);
        }
      }

      return {
        left: outer.left,
        right: outer.right,
        top: outer.top,
        bottom: bottom,
        height: bottom - outer.top
      };
    },

    // How far a map has to move, in pixels to the right and down, until a card
    // lies inside it with some air to its edge. Where a card is larger than
    // the map, its upper left corner wins.
    moveIntoView: function(outer, inner, edge) {
      var x = 0;
      var y = 0;

      if (inner.right > outer.right - edge) {
        x = inner.right - (outer.right - edge);
      }

      if (inner.left - x < outer.left + edge) {
        x = inner.left - (outer.left + edge);
      }

      if (inner.bottom > outer.bottom - edge) {
        y = inner.bottom - (outer.bottom - edge);
      }

      if (inner.top - y < outer.top + edge) {
        y = inner.top - (outer.top + edge);
      }

      return [Math.round(x), Math.round(y)];
    },

    // Both map libraries label the close button of a popup in English only.
    labelCloseButton: function(popupElement, selector, label) {
      var button = popupElement && popupElement.querySelector(selector);

      if (button && label) {
        button.setAttribute("aria-label", label);
        button.setAttribute("title", label);
      }
    },

    // A marker opens its card on a click and, for the keyboard, on Enter.
    onActivate: function(layer, handler) {
      layer.on("click", handler);
      layer.on("keypress", function(event) {
        if (event.originalEvent && event.originalEvent.key === "Enter") {
          handler(event);
        }
      });
    },

    docks: function(map) {
      return map.getSize().x < DOCK_BELOW;
    },

    // For a layer whose card is known from the start.
    attach: function(map, layer, card) {
      App.MapPopupCard.onActivate(layer, function(event) {
        if (!App.MapPopupCard.closeIfOpen(map, layer)) {
          App.MapPopupCard.open(map, layer, card, { focus: event.type === "keypress" });
        }
      });
    },

    // A second click on a marker closes its card. Leaflet closes a popup it
    // has bound itself, the docked card is closed here.
    closeIfOpen: function(map, layer) {
      var docked = map._dtPopupDock;

      if (docked && docked.layer === layer) {
        docked.close();
        return true;
      }

      return !!(layer.isPopupOpen && layer.isPopupOpen());
    },

    // Shows the card of a Leaflet layer: next to it where the map is wide
    // enough, docked at the bottom of the map where it is not. Opened with
    // the keyboard (options.focus) the card takes the focus and hands it back
    // to its marker when it closes.
    open: function(map, layer, card, options) {
      var self = App.MapPopupCard;
      var focus = !!(options && options.focus);

      self.close(map);

      if (self.docks(map)) {
        self.dock(map, layer, card, focus);
        return;
      }

      layer.unbindPopup();
      layer.bindPopup(self.html(card), self.leafletOptions(card, map)).openPopup();

      var popup = layer.getPopup();
      var element = popup.getElement();

      if (!element) {
        return;
      }

      self.labelCloseButton(element, ".leaflet-popup-close-button", card.close_label);

      // A card that grows after it opened stays clear of the edge of the map.
      element.addEventListener("map-popup-card:resized", function() {
        if (popup._adjustPan) {
          popup._adjustPan();
        }
      });

      if (focus) {
        self.focusInto(element);
      }

      // Escape closes the card on every map, as it does for the docked one,
      // from the marker as well as from inside the card.
      var container = map.getContainer();
      var onKeydown = function(event) {
        if (event.key === "Escape" && !event.defaultPrevented) {
          map.closePopup(popup);
        }
      };

      container.addEventListener("keydown", onKeydown);

      // The popup belongs to this one opening: unbound again, a later click
      // on the marker shows nothing stale.
      layer.once("popupclose", function() {
        var marker = layer.getElement ? layer.getElement() : null;

        container.removeEventListener("keydown", onKeydown);

        if (marker && element.contains(document.activeElement)) {
          marker.focus();
        }

        if (layer.getPopup() === popup) {
          layer.unbindPopup();
        }
      });
    },

    focusInto: function(element) {
      var target = element.querySelector("a.map-popup-card--title") ||
        element.querySelector(".map-popup-card--content a[href], .map-popup-card--content button") ||
        element.querySelector(".leaflet-popup-close-button, .map-popup-dock--close");

      if (target) {
        target.focus({ preventScroll: true });
      }
    },

    close: function(map) {
      map.closePopup();

      if (map._dtPopupDock) {
        map._dtPopupDock.close();
      }
    },

    // The docked card: a sheet at the bottom of the map with the image as a
    // thumbnail. The marker stays in view above it and is marked as open.
    dock: function(map, layer, card, focus) {
      var self = App.MapPopupCard;
      var container = map.getContainer();
      var element = document.createElement("div");
      var icon = layer.getElement ? layer.getElement() : null;
      var closeLabel = self.escapeHtml(card.close_label || "");

      element.className = "map-popup-dock " + self.popupClass(card);
      element.innerHTML = "<button type=\"button\" class=\"map-popup-dock--close\" aria-label=\"" + closeLabel + "\"" +
        " title=\"" + closeLabel + "\"><i class=\"fas fa-times\" aria-hidden=\"true\"></i></button>" + self.html(card);

      // The map must not react to what happens on the sheet.
      L.DomEvent.disableClickPropagation(element);
      L.DomEvent.disableScrollPropagation(element);
      container.appendChild(element);
      container.classList.add("-popup-docked");

      if (icon) {
        icon.classList.add("-popup-open");
      }

      var close = function() {
        if (!element.parentNode) {
          return;
        }

        element.parentNode.removeChild(element);
        container.classList.remove("-popup-docked");
        container.removeEventListener("keydown", onKeydown);
        map.off("click", close);
        layer.off("remove", close);
        map._dtPopupDock = null;

        if (icon) {
          icon.classList.remove("-popup-open");

          if (element._dtReturnFocus) {
            icon.focus();
          }
        }
      };

      var onKeydown = function(event) {
        if (event.key === "Escape" && !event.defaultPrevented) {
          element._dtReturnFocus = element.contains(document.activeElement);
          close();
        }
      };

      element.querySelector(".map-popup-dock--close").addEventListener("click", function() {
        element._dtReturnFocus = true;
        close();
      });
      container.addEventListener("keydown", onKeydown);
      // Not before the click that opened the card has reached the map.
      window.setTimeout(function() {
        if (element.parentNode) {
          map.on("click", close);
        }
      }, 0);
      layer.on("remove", close);
      map._dtPopupDock = { close: close, element: element, layer: layer };

      self.keepInView(map, layer, element);

      if (focus) {
        self.focusInto(element);
      }
    },

    // Moves the map so that the marker stays visible above the docked card.
    keepInView: function(map, layer, element) {
      var latLng = layer.getLatLng ? layer.getLatLng() : (layer.getBounds ? layer.getBounds().getCenter() : null);

      if (!latLng) {
        return;
      }

      var point = map.latLngToContainerPoint(latLng);
      var limit = map.getSize().y - element.offsetHeight - 24;

      if (point.y > limit) {
        map.panBy([0, point.y - limit + 24], { animate: true });
      }
    }
  };
}).call(this);
