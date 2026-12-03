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

    switchResourcesViewMode: function(e) {
      var switchButton = e.currentTarget;
      var resourcesList = switchButton.closest(".js-resources-list");
      var currentViewModeWide = this.isResourcesListInWideMode(resourcesList);
      var half = e.target.closest("[data-view-mode]");

      // A click on the half of the view in use changes nothing. The keyboard
      // presses the button as a whole and switches.
      if (half && (half.dataset.viewMode === "list") === currentViewModeWide) {
        return;
      }

      var cookieValue = currentViewModeWide ? "false" : "true";
      var viewCookie = resourcesList.dataset.viewCookie;

      if (viewCookie) {
        document.cookie = viewCookie + "=" + cookieValue + "; path=/; max-age=31536000; SameSite=Lax";
      } else {
        document.cookie = "wide_resources=" + cookieValue;
      }

      this.switchViewModeForAllResourcesLists();
    },

    switchViewModeForAllResourcesLists: function() {
      var resourcesListsOnPage = Array.from(document.querySelectorAll(".js-resources-list"));

      resourcesListsOnPage.forEach(function(resourcesList) {
        this.switchResourceListViewMode(resourcesList);
      }.bind(this));
    },

    isResourcesListInWideMode: function(resourcesList) {
      return resourcesList.classList.contains(this.WIDE_MODE_CLASS);
    },

    switchResourceListViewMode: function(resourcesList) {
      resourcesList.classList.toggle(this.WIDE_MODE_CLASS);

      var switchButton = resourcesList.querySelector(".js-resource-list-switch-view-button");

      if (switchButton) {
        var isNowWide = this.isResourcesListInWideMode(resourcesList);
        var newLabel = isNowWide ? switchButton.dataset.labelToTile : switchButton.dataset.labelToList;

        switchButton.setAttribute("title", newLabel);
        switchButton.setAttribute("aria-label", newLabel);
      }
    }
  };
}).call(this);
