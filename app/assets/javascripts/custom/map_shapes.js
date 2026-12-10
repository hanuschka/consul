// Rounded corners for areas and lines on the maps of the redesigned frontend.
// A layer with the path option cornerRadius (maps/leaflet.js shapeStyle) is drawn with a
// small arc at every corner, measured in screen pixels, so a corner looks the same at every
// zoom. Only the drawing changes: the stored points and the drag handles stay on the corner.
(function() {
  "use strict";

  if (typeof L === "undefined" || !L.SVG) {
    return;
  }

  var round = function(n) {
    return Math.round(n * 10) / 10;
  };

  var point = function(p) {
    return round(p.x) + " " + round(p.y);
  };

  // The point on the way from the corner towards its neighbour, at most radius away and at
  // most half of the way, so two arcs on a short side never overlap.
  var towards = function(corner, neighbour, radius) {
    var dx = neighbour.x - corner.x;
    var dy = neighbour.y - corner.y;
    var length = Math.sqrt(dx * dx + dy * dy);

    if (length === 0) {
      return corner;
    }

    var step = Math.min(radius, length / 2) / length;

    return { x: corner.x + dx * step, y: corner.y + dy * step };
  };

  var ringPath = function(points, closed, radius) {
    var count = points.length;

    if (count < 3) {
      return "M" + points.map(point).join("L") + (closed ? "z" : "");
    }

    var path = "";
    var first = closed ? 0 : 1;
    var last = closed ? count - 1 : count - 2;

    if (!closed) {
      path = "M" + point(points[0]);
    }

    for (var i = first; i <= last; i++) {
      var corner = points[i];
      var before = points[(i - 1 + count) % count];
      var after = points[(i + 1) % count];
      var start = towards(corner, before, radius);
      var end = towards(corner, after, radius);

      path += (path === "" ? "M" : "L") + point(start) + "Q" + point(corner) + " " + point(end);
    }

    return path + (closed ? "z" : "L" + point(points[count - 1]));
  };

  App.MapShapes = {
    roundedPath: function(rings, closed, radius) {
      return rings.map(function(ring) {
        return ringPath(ring, closed, radius);
      }).join("") || "M0 0";
    }
  };

  var updatePoly = L.SVG.prototype._updatePoly;

  L.SVG.include({
    _updatePoly: function(layer, closed) {
      if (!layer.options.cornerRadius) {
        return updatePoly.call(this, layer, closed);
      }

      this._setPath(layer, App.MapShapes.roundedPath(layer._parts, closed, layer.options.cornerRadius));
    }
  });
})();
