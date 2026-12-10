(function() {
  "use strict";

  // Tiles of the homepage that show their cards as one row to page through. The buttons in
  // the head of a tile appear only while its row holds more cards than fit, and the one
  // that leads nowhere is marked as unavailable. It keeps the focus, so the keyboard does
  // not lose its place at the end of a row.
  App.HomeTiles = {
    EDGE: 8,
    bound: false,

    initialize: function() {
      if (!this.bound) {
        $(document).on("click", ".js-home-tile-prev, .js-home-tile-next", this.page.bind(this));
        document.addEventListener("scroll", this.onScroll.bind(this), { capture: true, passive: true });
        window.addEventListener("resize", this.refreshSoon.bind(this));
        this.bound = true;
      }

      this.refresh();
    },

    refresh: function() {
      Array.prototype.forEach.call(document.querySelectorAll(".js-home-tile"), this.update, this);
    },

    refreshSoon: function() {
      window.clearTimeout(this.timer);
      this.timer = window.setTimeout(this.refresh.bind(this), 120);
    },

    rowOf: function(tile) {
      return tile.querySelector(".resources-list--inner");
    },

    update: function(tile) {
      var arrows = tile.querySelector(".js-home-tile-arrows");
      var row = this.rowOf(tile);

      if (!arrows) {
        return;
      }

      if (!row || row.scrollWidth <= row.clientWidth + this.EDGE) {
        arrows.hidden = true;
        return;
      }

      arrows.hidden = false;
      this.mark(arrows.querySelector(".js-home-tile-prev"), row.scrollLeft < this.EDGE);
      this.mark(arrows.querySelector(".js-home-tile-next"),
        row.scrollLeft + row.clientWidth > row.scrollWidth - this.EDGE);
    },

    mark: function(button, atEnd) {
      if (atEnd) {
        button.setAttribute("aria-disabled", "true");
      } else {
        button.removeAttribute("aria-disabled");
      }
    },

    onScroll: function(event) {
      var row = event.target;

      if (row.nodeType === 1 && row.classList.contains("resources-list--inner")) {
        var tile = row.closest(".js-home-tile");

        if (tile) {
          this.update(tile);
        }
      }
    },

    page: function(event) {
      var button = event.currentTarget;
      var row = this.rowOf(button.closest(".js-home-tile"));

      if (!row || button.getAttribute("aria-disabled") === "true") {
        return;
      }

      var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      var step = row.clientWidth * (button.classList.contains("js-home-tile-prev") ? -1 : 1);

      row.scrollBy({ left: step, behavior: calm ? "auto" : "smooth" });
    }
  };
}).call(this);
