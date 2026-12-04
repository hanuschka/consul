(function() {
  "use strict";
  App.CustomPages = {
    // The small map in the side column of a redesigned project page is a preview: nothing
    // on it is moved by accident. A press on it or on the button below it opens the larger
    // view, which has the knobs. Opening and closing stay the map's business: the button
    // presses the knob of the map (.js-map-expand-toggle) and shows what the map says.
    setupSidebarMapPreview: function() {
      var button = document.querySelector(".js-sidebar-map-larger");

      if (!button || button.dataset.bound || !document.body.classList.contains("custom-new-design")) {
        return;
      }

      var preview = button.parentNode.querySelector(".sidebar-projekt-map");

      if (!preview) {
        return;
      }

      button.dataset.bound = "true";

      var knob = function() {
        return preview.querySelector(".js-map-expand-toggle");
      };

      var wasExpanded = false;

      var show = function(map) {
        var expanded = map.classList.contains("expanded");

        button.setAttribute("aria-expanded", expanded ? "true" : "false");

        // The larger view covers the page: the focus goes into it, to the knob that closes it.
        if (!wasExpanded && expanded && knob()) {
          knob().focus();
        }

        // Closed with Escape or with the knob of the map: the knob is gone with the larger
        // view, so the focus goes to the button that opened it.
        if (wasExpanded && !expanded) {
          var focused = document.activeElement;

          if (!focused || focused === document.body || preview.contains(focused)) {
            button.focus();
          }
        }

        wasExpanded = expanded;
      };

      var open = function() {
        var map = preview.querySelector(".map_location");

        if (knob() && map && !map.classList.contains("expanded")) {
          knob().click();
        }
      };

      var start = function() {
        var map = preview.querySelector(".map_location");

        if (!knob() || !map) {
          return false;
        }

        button.hidden = false;
        preview.classList.add("-preview");
        new MutationObserver(function() { show(map); }).observe(map, { attributes: true, attributeFilter: ["class"] });
        show(map);

        return true;
      };

      // The map may get its knobs later than this runs (another library, data loaded late).
      if (!start()) {
        var waiting = new MutationObserver(function() {
          if (start()) {
            waiting.disconnect();
          }
        });

        waiting.observe(preview, { childList: true, subtree: true });
      }

      button.addEventListener("click", open);

      // Who leaves the larger view with the keyboard closes it: the focus never sits on
      // something the map covers. Bound once, it looks for the map of the page on show.
      if (!App.CustomPages.sidebarMapFocusBound) {
        App.CustomPages.sidebarMapFocusBound = true;

        document.addEventListener("focusin", function(event) {
          var expanded = document.querySelector(".sidebar-projekt-map.-preview .map_location.expanded");

          if (expanded && !expanded.contains(event.target)) {
            var close = expanded.querySelector(".js-map-expand-toggle");

            if (close) {
              close.click();
            }
          }
        });
      }

      preview.addEventListener("click", function(event) {
        if (!event.target.closest("a, button")) {
          open();
        }
      });
    },

    initialize: function() {
      var tabFilterSubnav = document.getElementById('filter-subnav')
      var questionTab = document.querySelector('.page-subnav-tab.is-active')

      if (tabFilterSubnav && questionTab) {
        var scrollLeftWidth = $('.page-subnav-tab.is-active').offset().left - tabFilterSubnav.clientWidth

        if (scrollLeftWidth > 0) {
          $('#left-arrow-control').removeClass('disabled')
          $('#filter-subnav').animate( { scrollLeft: scrollLeftWidth + 400 }, 10 );
        }
      }

      $("body").off("click.budgetPhasesToggle").on("click.budgetPhasesToggle", ".js-icon-toggle-budget-phases", function(event) {
        event.preventDefault();
        event.stopPropagation();
        var $button = $(this);
        var $phase = $button.closest('.sidebar-projekt-phase');
        // Source of truth: the button's aria-expanded. The row only carries a class for the styles.
        var open = $button.attr('aria-expanded') !== 'true';

        $button.attr('aria-expanded', open ? 'true' : 'false');
        $phase.toggleClass('-steps-open', open);
      })

      App.CustomPages.setupSidebarMapPreview();

      $("body").on("click", ".js-left-arrow-control", function(event) {
        $('#filter-subnav').animate( { scrollLeft: '-=240' }, 500 );

        var tabFilterSubnav = document.getElementById('filter-subnav')
        var maxScroll = tabFilterSubnav.scrollWidth - tabFilterSubnav.clientWidth

        if ( $('#filter-subnav').scrollLeft() <= 240 ) {
          $('#left-arrow-control').addClass('disabled')
        }

        if ( $('#filter-subnav').scrollLeft() != maxScroll) {
          $('#right-arrow-control').removeClass('disabled')
        }
      })

      $("body").on("click", ".js-right-arrow-control", function(event) {
        $('#filter-subnav').animate( { scrollLeft: '+=240' }, 500 );

        var tabFilterSubnav = document.getElementById('filter-subnav')
        var maxScroll = tabFilterSubnav.scrollWidth - tabFilterSubnav.clientWidth

        if ( maxScroll != 0 ) {
          $('#left-arrow-control').removeClass('disabled')
        }

        if ( maxScroll <= $('#filter-subnav').scrollLeft() + 240 ) {
          $('#right-arrow-control').addClass('disabled')
        }

      })

      $("body").on("click", ".spinner-placeholder ul.pagination li a", function(event) {
        $(".spinner-placeholder").addClass("show-loader")
      })
    }
  }
}).call(this);
