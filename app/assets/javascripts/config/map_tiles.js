(function() {
  "use strict";

  window.App = window.App || {};

  // The map picture of every Leaflet map whose project names no base layer of its own, and
  // the one a map changes to when the server of the standard picture does not deliver.
  // MapLocations::CardImageService draws the map crops of the cards from the same two
  // servers: keep both in step.
  App.MapTiles = {
    STANDARD: {
      provider: "https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png",
      attribution: "&copy; <a href=\"https://www.openstreetmap.org/copyright\">OpenStreetMap</a> contributors, " +
        "Tiles: <a href=\"https://www.hotosm.org/\" title=\"Humanitarian OpenStreetMap Team\">Humanitarian OSM Team</a>, " +
        "hosted by <a href=\"https://openstreetmap.fr/\" title=\"OpenStreetMap France\">OSM France</a>"
    },

    FALLBACK: {
      provider: "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
      attribution: "&copy; <a href=\"https://www.openstreetmap.org/copyright\">OpenStreetMap</a> contributors"
    },

    // A map changes to the fallback when this many tiles failed and more failed than
    // arrived, or when no tile at all arrived within WAIT_FOR_FIRST_TILE.
    FAILED_TILES: 3,
    WAIT_FOR_FIRST_TILE: 6000,

    // How long the following maps of the visit start with the fallback right away.
    REMEMBER_FOR: 10 * 60 * 1000,
    REMEMBER_KEY: "dt-map-tiles-fallback-since",

    // The standard map picture as a layer that looks after itself.
    standardLayer: function() {
      var zoomLimits = App.MapZoom;

      return this.guard(L.tileLayer(this.STANDARD.provider, {
        attribution: this.STANDARD.attribution,
        maxZoom: zoomLimits.MAX,
        maxNativeZoom: zoomLimits.nativeTileLimit(this.STANDARD.provider)
      }));
    },

    isStandard: function(layer) {
      return !!layer && layer._url === this.STANDARD.provider;
    },

    // Watches a layer that shows the standard picture. Layers of other servers are
    // returned untouched: what a project has set up for itself is not replaced.
    guard: function(layer) {
      var tiles = this;
      var arrived = 0;
      var failed = 0;
      var timer = null;

      if (!tiles.isStandard(layer)) {
        return layer;
      }

      if (tiles.fallbackRemembered()) {
        tiles.changeToFallback(layer);
        return layer;
      }

      var stopWatching = function() {
        window.clearTimeout(timer);
        layer.off("tileloadstart", onStart);
        layer.off("tileload", onArrival);
        layer.off("tileerror", onFailure);
      };

      var giveUp = function() {
        stopWatching();
        tiles.rememberFallback();
        tiles.changeToFallback(layer);
      };

      var onStart = function() {
        if (timer === null && arrived === 0) {
          timer = window.setTimeout(function() {
            if (arrived === 0) {
              giveUp();
            }
          }, tiles.WAIT_FOR_FIRST_TILE);
        }
      };

      var onArrival = function() {
        arrived += 1;
        window.clearTimeout(timer);
      };

      var onFailure = function() {
        failed += 1;

        if (failed >= tiles.FAILED_TILES && failed > arrived) {
          giveUp();
        }
      };

      layer.on("tileloadstart", onStart);
      layer.on("tileload", onArrival);
      layer.on("tileerror", onFailure);

      return layer;
    },

    changeToFallback: function(layer) {
      var credits = layer._map && layer._map.attributionControl;

      if (credits) {
        credits.removeAttribution(layer.options.attribution);
      }

      layer.options.attribution = this.FALLBACK.attribution;
      layer.options.maxNativeZoom = App.MapZoom.nativeTileLimit(this.FALLBACK.provider);

      if (credits) {
        credits.addAttribution(this.FALLBACK.attribution);
      }

      layer.setUrl(this.FALLBACK.provider);
    },

    fallbackRemembered: function() {
      try {
        var since = parseInt(window.sessionStorage.getItem(this.REMEMBER_KEY), 10);

        return !isNaN(since) && Date.now() - since < this.REMEMBER_FOR;
      } catch (error) {
        return false;
      }
    },

    rememberFallback: function() {
      try {
        window.sessionStorage.setItem(this.REMEMBER_KEY, String(Date.now()));
      } catch (error) {
        // Without session storage every map finds out for itself.
      }
    }
  };
}).call(this);
