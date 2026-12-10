(function() {
  "use strict";
  App.ResourcesListComponent = {
    WIDE_MODE_CLASS: "-wide",
    initialized: false,

    initialize: function() {
      if (this.initialized) {
        return;
      }

      $(document).on("click", ".js-resource-list-view-option", this.switchView.bind(this));

      this.initialized = true;
    },

    // The head of the list (Resources::List::ToolbarComponent) says which views the list
    // offers and which cookie keeps the choice (Resources::List::Views). It stands inside the
    // list or on its own above it.
    switchView: function(e) {
      var option = e.currentTarget;
      var group = option.closest(".js-resource-list-switch-view");
      var head = option.closest(".js-list-head");
      var key = option.dataset.viewMode;
      var current = group.querySelector("[aria-pressed='true']");

      if (current === option) {
        return;
      }

      var cookie = head.dataset.viewCookie;
      document.cookie = cookie + "=" + key + "; path=/; max-age=31536000; SameSite=Lax";

      // Tiles and rows are the same markup, the page only lays it out anew. Any other
      // view is rendered by the server.
      if (current && current.dataset.viewMarkup !== option.dataset.viewMarkup) {
        window.location.reload();
        return;
      }

      this.showView(cookie, key);
    },

    // Every list and every head with the same cookie follows, if it offers the view.
    showView: function(cookie, key) {
      var wideClass = this.WIDE_MODE_CLASS;
      var selector = ".js-resources-list[data-view-cookie='" + cookie + "'], " +
                     ".js-list-head[data-view-cookie='" + cookie + "']";

      document.querySelectorAll(selector).forEach(function(element) {
        var keys = (element.dataset.views || "").split(" ");

        if (keys.indexOf(key) === -1) {
          return;
        }

        keys.forEach(function(other) {
          element.classList.remove("-view-" + other);
        });
        element.classList.add("-view-" + key);
        element.classList.toggle(wideClass, key === "rows");

        element.querySelectorAll(".js-resource-list-view-option").forEach(function(option) {
          option.setAttribute("aria-pressed", option.dataset.viewMode === key ? "true" : "false");
        });
      });
    }
  };
}).call(this);
