(function() {
  "use strict";

  // The credit of the map crops on the cards. A card does not print it: one
  // quiet line below its list names every source once. Where a map on the same
  // page already shows the same credit, the line stays away.
  App.MapCredits = {
    LINE: "js-map-credits-line",

    initialize: function() {
      this.refresh();

      if (this.bound) {
        return;
      }

      this.bound = true;

      const later = () => {
        clearTimeout(this.timer);
        this.timer = setTimeout(() => this.refresh(), 200);
      };

      // Lists are filled and replaced after the page has loaded, and a map can
      // change its picture and with it its credit.
      new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true });
      window.addEventListener("resize", later);
    },

    refresh: function() {
      const lists = new Map();
      const shown = this.shownOnMaps();

      document.querySelectorAll("[data-map-credit]").forEach((card) => {
        const anchor = card.closest(".js-resources-list--body") || card.parentElement;

        if (!lists.has(anchor)) {
          lists.set(anchor, { label: card.dataset.mapCreditLabel || "", credits: new Map() });
        }

        if (!lists.get(anchor).credits.has(card.dataset.mapCredit)) {
          lists.get(anchor).credits.set(card.dataset.mapCredit, card.dataset.mapCreditHtml);
        }
      });

      document.querySelectorAll("." + this.LINE).forEach((line) => {
        if (!lists.has(line.previousElementSibling)) {
          line.remove();
        }
      });

      lists.forEach((list, anchor) => {
        const open = Array.from(list.credits.keys()).filter((credit) => {
          return !shown.some((text) => text.includes(this.squish(credit)));
        });

        this.write(anchor, list, open);
      });
    },

    // What the maps on the page say about their picture, as far as it can be seen.
    shownOnMaps: function() {
      return Array.from(document.querySelectorAll(".leaflet-container .leaflet-control-attribution"))
        .filter((control) => this.visible(control))
        .map((control) => this.squish(control.textContent));
    },

    visible: function(control) {
      if (!control.getClientRects().length) {
        return false;
      }

      if (typeof control.checkVisibility !== "function") {
        return control.offsetParent !== null;
      }

      return control.checkVisibility({
        checkOpacity: true,
        checkVisibilityCSS: true,
        opacityProperty: true,
        visibilityProperty: true
      });
    },

    write: function(anchor, list, open) {
      const next = anchor.nextElementSibling;
      let line = next && next.classList.contains(this.LINE) ? next : null;
      const signature = open.join("|");

      if (!open.length) {
        if (line) {
          line.remove();
        }

        return;
      }

      if (line && line.dataset.signature === signature) {
        return;
      }

      if (!line) {
        line = document.createElement("p");
        line.className = "map-credits-line " + this.LINE;
        anchor.insertAdjacentElement("afterend", line);
      }

      line.dataset.signature = signature;
      line.textContent = "";

      if (list.label) {
        const label = document.createElement("span");

        label.className = "map-credits-line--label";
        label.textContent = list.label + " ";
        line.appendChild(label);
      }

      open.forEach((credit, index) => {
        const entry = document.createElement("span");
        const html = list.credits.get(credit);

        entry.className = "map-credits-line--entry";

        // The server hands the credit over with its links and nothing else
        // (Resources::ListItemComponent#map_credit_data).
        if (html) {
          entry.innerHTML = html;
        } else {
          entry.textContent = credit;
        }

        if (index > 0) {
          line.appendChild(document.createTextNode(" · "));
        }

        line.appendChild(entry);
      });
    },

    squish: function(text) {
      return (text || "").replace(/\s+/g, " ").trim();
    }
  };
}).call(this);
