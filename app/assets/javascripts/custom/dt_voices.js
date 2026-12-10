(function() {
  "use strict";

  // The voices of an argument phase in the new design
  // (Projekts::ProjektArguments::BoardComponent). Two things happen here. A text longer than
  // five lines is cut and gets "Weiterlesen", which opens and closes it in the card; the
  // whole text stays in the page. On a phone a switch shows one of the two sides at a time.
  // Without this script every text stands in full and the sides below each other.
  // The buttons that open a cut text: of a voice, and of the description of a livestream
  // (ProjektLivestreams::StageComponent), which is cut and opened the same way.
  var MORE = ".js-dt-voice-more, .js-dt-read-more";

  App.DtVoices = {
    refresh: function() {
      $(".js-dt-voices").each(function() {
        App.DtVoices.prepareSwitch($(this));
      });
      $(MORE).each(function() {
        App.DtVoices.measure($(this));
      });
    },

    // The switch appears once; the first side is the one that shows.
    prepareSwitch: function($board) {
      var $switch = $board.find(".js-dt-voices-switch");

      if (!$switch.length || !$switch.prop("hidden")) {
        return;
      }

      $switch.prop("hidden", false);
      App.DtVoices.show($board, $switch.find(".js-dt-voices-side").first().data("side"));
    },

    show: function($board, side) {
      $board.find(".js-dt-voices-cols").attr("data-side", side);
      $board.find(".js-dt-voices-side").each(function() {
        $(this).attr("aria-pressed", $(this).data("side") === side ? "true" : "false");
      });
    },

    // Cut the text of a closed card where it is longer than five lines. A card on the hidden
    // side has no height; it is measured when its side shows.
    measure: function($more) {
      var text = document.getElementById($more.attr("aria-controls"));

      if (!text || $more.attr("aria-expanded") === "true" || !text.offsetParent) {
        return;
      }

      text.classList.add("-clamp");

      var long = text.scrollHeight > text.clientHeight + 1;

      text.classList.toggle("-clamp", long);
      $more.prop("hidden", !long);
    },

    toggle: function($more) {
      var text = document.getElementById($more.attr("aria-controls"));
      var open = $more.attr("aria-expanded") !== "true";

      if (!text) {
        return;
      }

      text.classList.toggle("-clamp", !open);
      $more.attr("aria-expanded", open ? "true" : "false");
      $more.text(open ? $more.data("less-text") : $more.data("more-text"));
    }
  };

  $(document).on("click", ".js-dt-voices-side", function() {
    App.DtVoices.show($(this).closest(".js-dt-voices"), $(this).data("side"));
    App.DtVoices.refresh();
  });

  $(document).on("click", MORE, function() {
    App.DtVoices.toggle($(this));
  });

  // The phase comes with the page or with its tab; a new width changes where a text ends.
  $(document).on("turbolinks:load ajax:complete", App.DtVoices.refresh);

  var resizing;

  $(window).on("resize", function() {
    clearTimeout(resizing);
    resizing = setTimeout(App.DtVoices.refresh, 150);
  });
}).call(this);
