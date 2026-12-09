(function() {
  "use strict";

  var CLUSTER_MAX_ZOOM = 17;
  var CLUSTER_RADIUS = 50;

  // Bundles the dots of a map that lie close together into one bubble with a
  // count, the way the maps of proposals and projects do. A click on a bubble
  // zooms in until its entries come apart.
  App.MapMarkerClusters = {
    // Leaflet: add the markers to the returned group instead of to the map.
    leafletGroup: function(map) {
      return L.markerClusterGroup({ removeOutsideVisibleBounds: false }).addTo(map);
    },

    // Mapbox: the bubbles are drawn by the map, the entries that stand alone
    // stay markers in the page. buildMarker gets a feature of the collection
    // and returns its marker.
    mapbox: function(map, sourceId, collection, buildMarker) {
      var clustersLayerId = App.MapMarkerClusters.mapboxLayerId(sourceId);
      var color = App.Utils.hexToRgba(App.Utils.getBrandColor(), 0.75);
      var features = collection.features.filter(function(feature) {
        return feature.geometry && feature.geometry.coordinates;
      });

      // Mapbox hands features back with flattened properties, so each one
      // only carries the position of its original in the list.
      var points = features.map(function(feature, index) {
        return { type: "Feature", geometry: feature.geometry, properties: { marker_index: index } };
      });

      map.addSource(sourceId, {
        type: "geojson",
        data: { type: "FeatureCollection", features: points },
        cluster: true,
        clusterMaxZoom: CLUSTER_MAX_ZOOM,
        clusterRadius: CLUSTER_RADIUS
      });

      map.addLayer({
        id: clustersLayerId,
        type: "circle",
        source: sourceId,
        filter: ["has", "point_count"],
        paint: {
          "circle-color": color,
          "circle-radius": ["step", ["get", "point_count"], 18, 10, 22, 28, 25]
        }
      });

      map.addLayer({
        id: sourceId + "-cluster-count",
        type: "symbol",
        source: sourceId,
        filter: ["has", "point_count"],
        layout: {
          "text-field": "{point_count_abbreviated}",
          "text-font": ["DIN Offc Pro Medium", "Arial Unicode MS Bold"],
          "text-size": 12
        },
        paint: { "text-color": "#ffffff" }
      });

      var markers = {};
      var shown = {};

      map.on("render", function() {
        if (!map.isSourceLoaded(sourceId)) {
          return;
        }

        var visible = {};

        map.querySourceFeatures(sourceId).forEach(function(point) {
          if (point.properties.cluster) {
            return;
          }

          var index = point.properties.marker_index;

          if (!markers[index]) {
            markers[index] = buildMarker(features[index]);
          }

          visible[index] = markers[index];

          if (!shown[index]) {
            markers[index].addTo(map);
          }
        });

        Object.keys(shown).forEach(function(index) {
          if (!visible[index]) {
            shown[index].remove();
          }
        });

        shown = visible;
      });

      map.on("click", clustersLayerId, function(event) {
        var cluster = event.features && event.features[0];
        if (!cluster) {
          return;
        }

        map.getSource(sourceId).getClusterExpansionZoom(cluster.properties.cluster_id, function(error, zoom) {
          if (error) {
            return;
          }

          map.easeTo({ center: cluster.geometry.coordinates, zoom: zoom });
        });
      });

      map.on("mouseenter", clustersLayerId, function() {
        map.getCanvas().style.cursor = "pointer";
      });

      map.on("mouseleave", clustersLayerId, function() {
        map.getCanvas().style.cursor = "";
      });
    },

    mapboxLayerId: function(sourceId) {
      return sourceId + "-clusters";
    },

    // Whether a click on a Mapbox map hit a bubble.
    mapboxClusterAt: function(map, sourceId, point) {
      var layerId = App.MapMarkerClusters.mapboxLayerId(sourceId);

      return !!map.getLayer(layerId) && map.queryRenderedFeatures(point, { layers: [layerId] }).length > 0;
    }
  };
}).call(this);
