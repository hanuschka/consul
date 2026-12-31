(function() {
  "use strict";

  // The link to #main-content works by itself. The navigation of the bar is not displayed on
  // narrow screens: there the link leads to the button that opens the menu.
  App.SkipLinks = {
    initialize() {
      $(".js-skip-to-navigation").on("click", this.focusNavigation.bind(this));
    },

    focusNavigation(event) {
      const target = this.visibleNavigationTarget();

      if (!target) return;

      event.preventDefault();
      target.focus();
    },

    visibleNavigationTarget() {
      const candidates = [
        document.getElementById("main-navigation"),
        document.querySelector(".js-toggle-mobile-menu")
      ];

      return candidates.find((element) => element && element.getClientRects().length > 0);
    }
  };
}).call(this);
