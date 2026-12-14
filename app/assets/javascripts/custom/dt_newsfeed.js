(function() {
  "use strict";

  // The newsfeed of a phase in the new design (Projekts::NewsfeedComponent). Where the
  // instance asks for consent before foreign content, nothing is asked of rss.app until the
  // visitor says so: the click sets the feed into the page and loads its script.
  App.DtNewsfeed = {
    TYPES: ["wall", "list", "feed", "carousel", "ticker", "magazine"],

    load: function($box) {
      var type = String($box.attr("data-rss-type") || "");
      var id = String($box.attr("data-rss-id") || "");
      var feed = $box.find(".js-dt-newsfeed-feed").get(0);

      if (!feed || !id || App.DtNewsfeed.TYPES.indexOf(type) === -1) {
        return;
      }

      var widget = document.createElement("rssapp-" + type);
      var script = document.createElement("script");

      widget.id = id;
      script.src = "https://widget.rss.app/v1/" + type + ".js";
      script.async = true;

      feed.appendChild(widget);
      feed.appendChild(script);
      feed.hidden = false;

      // The button is gone with its note: the keyboard goes on in what it loaded.
      $box.find(".js-dt-newsfeed-consent").remove();
      feed.focus();
    }
  };

  $(document).on("click", ".js-dt-newsfeed-load", function() {
    App.DtNewsfeed.load($(this).closest(".js-dt-newsfeed"));
  });
}).call(this);
