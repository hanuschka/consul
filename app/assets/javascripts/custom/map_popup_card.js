(function() {
  "use strict";

  var POPUP_CLASS = "map-popup-card";
  var IMAGE_POPUP_CLASS = "map-popup-card -with-image";
  var WIDTH = 280;

  // The popup of a map marker, the same on every map: a small version of the
  // tiles of the lists, with the image (if any), a line above the title, the
  // title, a line below it and a button to the page of the entry. The title
  // is the only link and covers the whole card.
  //
  // A card is a plain object:
  //   title, url           the entry; without a url the title is plain text
  //   image                { url, aiLabelHtml, creditHtml }, the two html parts
  //                        come rendered from the server
  //   eyebrow              list of short texts above the title
  //   caption              one line right below the title
  //   meta                 { icon, label, text }: a line with a Font Awesome
  //                        icon; the label is read out by screen readers only
  //   text                 a short text below the meta line
  //   tagsHtml             chips below the text, already escaped by the caller
  //   moreLabel            text of the button at the bottom
  //   footerHtml           controls at the bottom instead of the button,
  //                        already escaped by the caller
  // Every text of a card is escaped here.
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

    html: function(card) {
      var escape = App.MapPopupCard.escapeHtml;
      var html = "<div class=\"map-popup-card--content\">";

      if (card.image && card.image.url) {
        // The image is decorative next to the title.
        html += "<span class=\"resource-map-popup-image-wrap" + (card.image.coverVideo ? " -cover-video" : "") + "\">" +
          "<img class=\"map-popup-card--image\" src=\"" + escape(card.image.url) + "\" alt=\"\">" +
          (card.image.coverVideo ? "<span class=\"cover-video-play-icon\" aria-hidden=\"true\"><i class=\"fas fa-play\"></i></span>" : "") +
          (card.image.aiLabelHtml || "") +
          (card.image.creditHtml || "") +
          "</span>";
      }

      html += "<div class=\"map-popup-card--body\">";

      if (Array.isArray(card.eyebrow) && card.eyebrow.length) {
        html += "<div class=\"map-popup-card--eyebrow\">" +
          card.eyebrow.map(escape).join(" <span aria-hidden=\"true\">·</span> ") +
          "</div>";
      }

      if (card.url) {
        html += "<a class=\"map-popup-card--title\" href=\"" + escape(card.url) + "\">" +
          escape(card.title) + "</a>";
      } else {
        html += "<span class=\"map-popup-card--title\">" + escape(card.title) + "</span>";
      }

      if (card.caption) {
        html += "<div class=\"map-popup-card--caption\">" + escape(card.caption) + "</div>";
      }

      html += (card.tagsHtml || "") + "</div>";

      if (card.meta && card.meta.text) {
        html += "<div class=\"map-popup-card--meta\">" +
          "<i class=\"fas fa-" + App.MapPopupCard.iconName(card.meta.icon) + "\" aria-hidden=\"true\"></i>" +
          (card.meta.label ? "<span class=\"show-for-sr\">" + escape(card.meta.label) + ": </span>" : "") +
          "<span>" + escape(card.meta.text) + "</span>" +
          "</div>";
      }

      if (card.text) {
        html += "<div class=\"map-popup-card--text\">" + escape(card.text) + "</div>";
      }

      // Looks like the button of a list tile; the link itself is the title.
      if (card.url && card.moreLabel) {
        html += "<div class=\"map-popup-card--footer\" aria-hidden=\"true\">" +
          "<span class=\"map-popup-card--more\">" + escape(card.moreLabel) + "</span>" +
          "</div>";
      } else if (card.footerHtml) {
        html += "<div class=\"map-popup-card--footer\">" + card.footerHtml + "</div>";
      }

      return html + "</div>";
    },

    // Icon names end up in a class attribute.
    iconName: function(name) {
      return /^[a-z0-9-]+$/.test(name || "") ? name : "circle";
    },

    popupClass: function(card) {
      return card.image && card.image.url ? IMAGE_POPUP_CLASS : POPUP_CLASS;
    },

    leafletOptions: function(card) {
      return {
        offset: L.point(0, -30),
        className: App.MapPopupCard.popupClass(card),
        minWidth: WIDTH,
        maxWidth: WIDTH
      };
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

    // Both map libraries label the close button of a popup in English only.
    labelCloseButton: function(popupElement, selector, label) {
      var button = popupElement && popupElement.querySelector(selector);

      if (button && label) {
        button.setAttribute("aria-label", label);
        button.setAttribute("title", label);
      }
    }
  };
}).call(this);
