(function() {
  "use strict";

  // The bar at the bottom of a phone (.mobile-fixed-on-bottom-action) needs room below the
  // page: the body carries `has-mobile-sticky-cta` while a bar is there and the window is
  // narrow. Checked on every page, after every phase tab and when the width changes.
  App.MobileFixedBottomActionComponentCustom = {
    mediaQuery: null,

    initialize: function() {
      if (!this.mediaQuery) {
        this.mediaQuery = window.matchMedia("(max-width: 750px)");

        var update = this.update.bind(this);

        if (this.mediaQuery.addEventListener) {
          this.mediaQuery.addEventListener("change", update);
        } else if (this.mediaQuery.addListener) {
          this.mediaQuery.addListener(update);
        }
      }

      this.update();
    },

    update: function() {
      var needed = this.mediaQuery.matches && !!document.querySelector(".mobile-fixed-on-bottom-action");

      document.body.classList.toggle("has-mobile-sticky-cta", needed);
    }
  };
}).call(this);
