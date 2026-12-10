(function() {
  "use strict";

  window.App = window.App || {};

  App.MapZoom = {
    MAX: 21,
    MAX_NATIVE_TILE: 19,

    // Tile servers that end before MAX_NATIVE_TILE. Beyond its last level the map
    // enlarges the tiles of that level instead of asking for tiles that do not exist.
    NATIVE_TILE_LIMITS: [
      { provider: "geodatenzentrum.de/wmts_topplus_open", limit: 18 }
    ],

    nativeTileLimit: function(provider) {
      var known = this.NATIVE_TILE_LIMITS.find(function(entry) {
        return String(provider || "").indexOf(entry.provider) !== -1;
      });

      return known ? known.limit : this.MAX_NATIVE_TILE;
    }
  };
}).call(this);
