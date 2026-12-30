// Links that act as buttons (role="button") answer to the space bar as buttons do, not
// only to Enter: the links for sharing and the buttons of the map on the detail page.
(function() {
  "use strict";

  var SELECTOR = ".social-share-button a[role='button'], .dt-detail-place .leaflet-control a[role='button']";

  document.addEventListener("keydown", function(event) {
    if (event.key !== " " && event.key !== "Spacebar") {
      return;
    }

    var link = event.target.closest ? event.target.closest(SELECTOR) : null;

    if (!link) {
      return;
    }

    event.preventDefault();
    link.click();
  });
}).call(this);
