(function() {
  "use strict";
  App.FooterPhasesComponentCustom = {
    initialize: function() {
      $('.js-sidebar-phase-link').on('click', function() {
        var menuLocation = $("#filter-subnav").offset().top - 200;
        console.log(menuLocation);
        $("html, body").animate({
          scrollTop: menuLocation
        });

        $("#footer-content").addClass("show-loader");
      })

      // The phase bar follows the opened phase by itself (App.PhaseTabs.sync in footer_tab.js.erb).
      $('.js-sidebar-phase-link').on("ajax:complete", function() {
        $("#footer-content").removeClass("show-loader");
      })
    }
  }
}).call(this);
