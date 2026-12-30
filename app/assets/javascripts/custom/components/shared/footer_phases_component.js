(function() {
  "use strict";
  App.FooterPhasesComponentCustom = {
    initialize: function() {
      // With one phase there is no bar of tabs: the page goes to the phase itself, to the same
      // place the answer (footer_tab.js.erb) would take it, so it does not move twice.
      $('.js-sidebar-phase-link').on('click', function() {
        // Only the bar itself: with one phase, #filter-subnav is an empty mark before the phase.
        var bar = $("ul#filter-subnav");
        var phase = $("#footer-content");

        if (bar.length) {
          $("html, body").animate({ scrollTop: bar.offset().top - 200 });
        } else if (phase.length) {
          $("html, body").animate({ scrollTop: phase.offset().top - 100 });
        }

        $("#footer-content").addClass("show-loader");
      })

      // The phase bar follows the opened phase by itself (App.PhaseTabs.sync in footer_tab.js.erb).
      $('.js-sidebar-phase-link').on("ajax:complete", function() {
        $("#footer-content").removeClass("show-loader");
      })
    }
  }
}).call(this);
