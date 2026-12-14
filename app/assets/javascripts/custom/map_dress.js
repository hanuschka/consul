(function() {
  "use strict";

  // The overview maps of the offers and of the municipal plans and the heat maps of the
  // evaluation (project page and backend) are built by scripts of their own, not by the
  // map of an entry (maps/leaflet.js). Here they get what every map of the redesigned
  // pages has: zoom knobs with their German names, the credits behind their knob and
  // the hint cards.
  //
  // The map is created without the zoom knobs of Leaflet (zoomControl: false).

  App.MapDress = {
    apply(element, map) {
      const controller = { element: element, map: map, editable: false };

      L.control.zoom({ zoomInTitle: "Hineinzoomen", zoomOutTitle: "Herauszoomen" }).addTo(map);

      // On the pages of the citizens the knobs stand in one column at the right edge.
      if (App.MapToolColumn) {
        App.MapToolColumn.arrangeView(controller);
      }

      if (App.MapCredit && App.MapCredit.applies(controller)) {
        controller.credit = App.MapCredit.setup(controller);
      }

      if (App.MapHints && App.MapHints.applies(controller)) {
        controller.hints = App.MapHints.setup(controller);
      }

      return controller;
    }
  };
}).call(this);
