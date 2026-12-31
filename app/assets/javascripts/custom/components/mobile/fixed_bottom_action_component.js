(function() {
  "use strict";

  // The bar at the bottom of a phone (.mobile-fixed-on-bottom-action, on a poll its back and
  // next) needs room below the page, or it covers the end of the footer: the body carries
  // `has-mobile-sticky-cta` while a bar is shown and the window is narrow, and
  // `--dt-bottom-bar-height` says how tall the bar is (one button, two buttons, a note above
  // the button). Checked on every page, after every phase tab, when the width changes and
  // whenever a bar changes its size, e.g. when a phase tab leaves it empty.
  App.MobileFixedBottomActionComponentCustom = {
    selector: ".mobile-fixed-on-bottom-action, .dt-poll-nav, .dt-poll-mobilebar",
    // Here the bars stand in the page (low-viewport in mixins/low_viewport.scss).
    lowViewportQuery: "(max-height: 30em), (orientation: landscape) and (max-height: 40em)",
    mediaQuery: null,
    observer: null,

    initialize: function() {
      var update = this.update.bind(this);

      if (!this.mediaQuery) {
        this.mediaQuery = window.matchMedia("(max-width: 750px)");

        [this.mediaQuery, window.matchMedia(this.lowViewportQuery)].forEach(function(query) {
          if (query.addEventListener) {
            query.addEventListener("change", update);
          } else if (query.addListener) {
            query.addListener(update);
          }
        });
      }

      if (window.ResizeObserver) {
        if (this.observer) {
          this.observer.disconnect();
        }

        this.observer = new ResizeObserver(update);
        document.querySelectorAll(this.selector).forEach(function(bar) {
          this.observer.observe(bar);
        }, this);
      }

      this.update();
    },

    // The tallest bar that stands fixed at the bottom right now; 0 without one.
    height: function() {
      var height = 0;

      if (!this.mediaQuery.matches) {
        return height;
      }

      document.querySelectorAll(this.selector).forEach(function(bar) {
        if (window.getComputedStyle(bar).position === "fixed") {
          height = Math.max(height, bar.getBoundingClientRect().height);
        }
      });

      return Math.ceil(height);
    },

    update: function() {
      var height = this.height();

      document.body.classList.toggle("has-mobile-sticky-cta", height > 0);

      if (height > 0) {
        document.body.style.setProperty("--dt-bottom-bar-height", height + "px");
      } else {
        document.body.style.removeProperty("--dt-bottom-bar-height");
      }
    }
  };
}).call(this);
