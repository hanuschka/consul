(function() {
  "use strict";

  // A phase tab of a project page puts its list beside a sidebar. Where that sidebar shows
  // nothing (no card at all, or only cards that the user view of the studio hides), the
  // list takes the whole width. Fixed parts in the sidebar, such as the bar at the bottom of
  // a phone, do not count; they stay in the page and keep showing.
  App.PhaseTabSidebar = {
    SELECTOR: "#footer-content .flex-layout > .sidebar",
    WAIT: 150,

    initialize: function() {
      this.update();

      if (this.bound) {
        return;
      }

      this.bound = true;

      // A tab, a filter or a page of the list comes in after the page has loaded.
      $(document).on("ajax:complete", () => this.update());

      // The user view of the studio is a class on the body.
      new MutationObserver(() => this.update())
        .observe(document.body, { attributes: true, attributeFilter: ["class"] });

      let wait;
      window.addEventListener("resize", () => {
        window.clearTimeout(wait);
        wait = window.setTimeout(() => this.update(), this.WAIT);
      });
    },

    update: function() {
      document.querySelectorAll(this.SELECTOR).forEach((sidebar) => {
        sidebar.parentElement.classList.toggle("-sidebar-empty", !this.shows(sidebar));
      });
    },

    // Something shows where an innermost element takes room and is not fixed.
    shows: function(sidebar) {
      return Array.from(sidebar.querySelectorAll("*")).some((element) => {
        return element.children.length === 0 &&
          element.getBoundingClientRect().height > 0 &&
          !this.fixed(element, sidebar);
      });
    },

    fixed: function(element, sidebar) {
      for (let node = element; node && node !== sidebar; node = node.parentElement) {
        if (window.getComputedStyle(node).position === "fixed") {
          return true;
        }
      }

      return false;
    }
  };
}).call(this);
