(function() {
  "use strict";

  // The stream of a livestream phase in the new design (ProjektLivestreams::StageComponent).
  App.DtLivestream = {
    // Another stream was chosen from the list and stands in the page now
    // (custom/projekt_livestreams/show.js.erb). The link that was followed is gone with the
    // old list: the keyboard goes on at the title of the new stream, and the page moves to
    // the video where it is out of sight, e.g. on a phone, where the list stands far below.
    shown: function() {
      var stage = document.querySelector(".js-dt-livestream");

      if (!stage) {
        return;
      }

      var title = stage.querySelector(".js-dt-livestream-title");

      if (title) {
        title.focus({ preventScroll: true });
      }

      var menu = parseFloat(getComputedStyle(document.body).getPropertyValue("--dt-menu-height")) || 0;
      var top = stage.getBoundingClientRect().top;

      if (top < menu || top > window.innerHeight / 2) {
        var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

        window.scrollTo({ top: window.pageYOffset + top - menu - 16, behavior: calm ? "auto" : "smooth" });
      }

      // The description of the new stream is measured for "Weiterlesen".
      if (App.DtVoices) {
        App.DtVoices.refresh();
      }
    }
  };

  // The hint "Neue Frage" gives way once one of its links is followed.
  $(document).on("click", ".js-dt-livestream-news a", function() {
    $(this).closest(".js-dt-livestream-news").prop("hidden", true);
  });
}).call(this);
