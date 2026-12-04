(function() {
  "use strict";
  App.ResourcesListComponent = {
    WIDE_MODE_CLASS: "-wide",
    initialized: false,

    initialize: function() {
      if (this.initialized) {
        return;
      }

      $(document).on("click", ".js-resource-list-switch-view-button",
        this.switchResourcesViewMode.bind(this)
      );

      this.initialized = true;
    },

    // The head of the list (Resources::List::ToolbarComponent) says which view is in use
    // and which cookie keeps it. It stands inside the list or on its own above it.
    switchResourcesViewMode: function(e) {
      var switchButton = e.currentTarget;
      var head = switchButton.closest(".js-list-head");
      var currentViewModeWide = head.classList.contains(this.WIDE_MODE_CLASS);
      var half = e.target.closest("[data-view-mode]");

      // A click on the half of the view in use changes nothing. The keyboard
      // presses the button as a whole and switches.
      if (half && (half.dataset.viewMode === "list") === currentViewModeWide) {
        return;
      }

      var cookieValue = currentViewModeWide ? "false" : "true";
      var viewCookie = head.dataset.viewCookie;

      if (viewCookie) {
        document.cookie = viewCookie + "=" + cookieValue + "; path=/; max-age=31536000; SameSite=Lax";
      } else {
        document.cookie = "wide_resources=" + cookieValue;
      }

      this.showViewMode(!currentViewModeWide);
    },

    // Every list of the page and every head follow, and every switch says where it leads.
    showViewMode: function(wide) {
      var wideClass = this.WIDE_MODE_CLASS;

      document.querySelectorAll(".js-resources-list, .js-list-head").forEach(function(element) {
        element.classList.toggle(wideClass, wide);
      });

      document.querySelectorAll(".js-resource-list-switch-view-button").forEach(function(switchButton) {
        var newLabel = wide ? switchButton.dataset.labelToTile : switchButton.dataset.labelToList;

        switchButton.setAttribute("title", newLabel);
        switchButton.setAttribute("aria-label", newLabel);
      });
    }
  };
}).call(this);
