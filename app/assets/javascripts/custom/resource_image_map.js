(function() {
  "use strict";

  // The map button on the image of a card: hovering it lets the map with the
  // place fly in for a look (stylesheet), a click keeps it there. The map
  // image is only fetched once somebody reaches for the button.
  App.ResourceImageMap = {
    initialize: function() {
      if (this.bound) {
        return;
      }

      this.bound = true;

      ["mouseover", "focusin", "touchstart"].forEach((type) => {
        document.addEventListener(type, (event) => {
          const toggle = this.toggleOf(event.target);

          if (toggle) {
            this.load(toggle);
          }
        }, { passive: true });
      });

      document.addEventListener("mouseout", (event) => {
        const toggle = this.toggleOf(event.target);

        if (toggle && !toggle.contains(event.relatedTarget)) {
          toggle.classList.remove("-released");
        }
      });

      document.addEventListener("click", (event) => {
        const toggle = this.toggleOf(event.target);

        if (toggle) {
          event.preventDefault();
          this.load(toggle);
          this.change(toggle);
        }
      });
    },

    toggleOf: function(target) {
      return target && target.closest ? target.closest(".js-resource-image-map-toggle") : null;
    },

    frameOf: function(toggle) {
      return toggle.parentElement.querySelector(".resource-image");
    },

    load: function(toggle) {
      const frame = this.frameOf(toggle);
      const image = frame && frame.querySelector("img[data-src]");

      if (image) {
        image.src = image.dataset.src;
        image.removeAttribute("data-src");
      }
    },

    change: function(toggle) {
      const frame = this.frameOf(toggle);

      if (!frame) {
        return;
      }

      const shown = frame.classList.toggle("-map-shown");

      toggle.setAttribute("aria-pressed", shown ? "true" : "false");
      // Switched back while the pointer still rests on the button: the photo
      // returns at once instead of waiting for the pointer to leave.
      toggle.classList.toggle("-released", !shown && toggle.matches(":hover"));
    }
  };
}).call(this);
