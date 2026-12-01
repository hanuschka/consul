(function() {
  "use strict";

  var FIT_PADDING = 20;
  var CLUSTER_SOURCE_ID = "offers-markers";

  App.OffersMap = {
    maps: [],

    initialize: function() {
      document.querySelectorAll(".js-offers-map").forEach(function(wrapper) {
        App.OffersMap.bindToggle(wrapper);
      });

      // A collapsed map is only drawn once it is opened: a map drawn in a
      // hidden area has no size and would show neither tiles nor markers.
      document.querySelectorAll(".js-offers-map .js-offers-map-container").forEach(function(container) {
        if (!container.closest(".js-offers-map-panel[hidden]")) {
          App.OffersMap.setup(container);
        }
      });
    },

    bindToggle: function(wrapper) {
      var button = wrapper.querySelector(".js-offers-map-toggle");

      if (!button || button.dataset.bound === "true") {
        return;
      }

      button.dataset.bound = "true";

      button.addEventListener("click", function() {
        App.OffersMap.toggle(wrapper, button);
      });
    },

    toggle: function(wrapper, button) {
      var panel = wrapper.querySelector(".js-offers-map-panel");
      var collapse = !wrapper.classList.contains("-collapsed");

      // The label says what the button does ("Karte einblenden" or "Karte
      // ausblenden") and so carries the state; aria-expanded on top of a
      // changing label would make screen readers announce it twice.
      panel.hidden = collapse;
      wrapper.classList.toggle("-collapsed", collapse);
      button.querySelector(".js-offers-map-toggle-label").textContent =
        collapse ? button.dataset.showLabel : button.dataset.hideLabel;

      App.OffersMap.rememberCollapsed(wrapper.dataset.cookie, collapse);

      if (!collapse) {
        App.OffersMap.reveal(panel.querySelector(".js-offers-map-container"));
      }
    },

    rememberCollapsed: function(cookie, collapsed) {
      if (cookie) {
        document.cookie = cookie + "=" + collapsed + "; path=/; max-age=31536000; SameSite=Lax";
      }
    },

    // The first opening draws the map with all markers in view. A map that was
    // drawn before gets its size again, which it lost while it was hidden.
    reveal: function(container) {
      if (!container) {
        return;
      }

      if (container.dataset.initialized !== "true") {
        App.OffersMap.setup(container);
        return;
      }

      App.OffersMap.maps.forEach(function(entry) {
        if (entry.container !== container || !entry.map) {
          return;
        }

        if (typeof entry.map.invalidateSize === "function") {
          entry.map.invalidateSize();
        } else if (typeof entry.map.resize === "function") {
          entry.map.resize();
        }
      });
    },

    destroy: function() {
      App.OffersMap.maps.forEach(function(entry) {
        entry.destroyed = true;

        if (entry.map) {
          entry.map.remove();
        }

        delete entry.container.dataset.initialized;
      });

      App.OffersMap.maps = [];

      // Turbolinks keeps a copy of the page without the click handlers.
      document.querySelectorAll(".js-offers-map-toggle").forEach(function(button) {
        delete button.dataset.bound;
      });
    },

    setup: function(container) {
      if (container.dataset.initialized === "true") {
        return;
      }

      // A filter or search without matches leaves the map on the page, just without markers.
      var markers = App.OffersMap.parseCollection(container.dataset.markers);

      container.dataset.initialized = "true";

      var entry = { container: container, map: null, destroyed: false };
      App.OffersMap.maps.push(entry);

      var settings = App.OffersMap.settings(container);

      var renderer = settings.library === "mapbox" ? App.OffersMap.mapbox : App.OffersMap.leaflet;

      renderer.create(entry, settings, markers);
    },

    settings: function(container) {
      var data = container.dataset;

      return {
        library: data.library,
        bounds: App.OffersMap.parseJson(data.bounds),
        latitude: parseFloat(data.latitude),
        longitude: parseFloat(data.longitude),
        zoom: parseFloat(data.zoom),
        mapboxToken: data.mapboxToken,
        mapboxStyle: data.mapboxStyle,
        closePopupLabel: data.closePopupLabel,
        toOfferLabel: data.toOfferLabel,
        providerLabel: data.providerLabel,
        tileLayer: App.OffersMap.parseJson(data.tileLayer)
      };
    },

    parseJson: function(value) {
      try {
        return JSON.parse(value || "null");
      } catch (error) {
        return null;
      }
    },

    parseCollection: function(value) {
      var empty = { type: "FeatureCollection", features: [] };
      var collection = App.OffersMap.parseJson(value);

      return collection && Array.isArray(collection.features) ? collection : empty;
    },

    // The card of an offer (see App.MapPopupCard): image (if any), kinds of
    // offer, title and provider.
    popupCard: function(properties, settings) {
      var card = {
        title: properties.title,
        url: properties.url,
        eyebrow: properties.offer_types,
        moreLabel: settings.toOfferLabel
      };

      if (properties.image_url) {
        card.image = {
          url: properties.image_url,
          aiLabelHtml: properties.image_ai_label_html,
          creditHtml: properties.image_credit_html
        };
      }

      if (properties.provider) {
        card.meta = { icon: "building", label: settings.providerLabel, text: properties.provider };
      }

      return card;
    },

    leaflet: {
      create: function(entry, settings, markers) {
        var map = L.map(entry.container, { gestureHandling: true, zoomControl: true });
        var bounds = settings.bounds;

        entry.map = map;

        map.on("popupopen", function(event) {
          App.MapPopupCard.labelCloseButton(
            event.popup.getElement(), ".leaflet-popup-close-button", settings.closePopupLabel
          );
        });

        if (bounds) {
          map.fitBounds(
            [[bounds.south, bounds.west], [bounds.north, bounds.east]],
            { padding: [FIT_PADDING, FIT_PADDING] }
          );
        } else {
          map.setView([settings.latitude, settings.longitude], settings.zoom);
        }

        App.OffersMap.leaflet.baseLayer(settings.tileLayer).addTo(map);
        App.OffersMap.leaflet.addMarkers(map, markers, settings);
      },

      baseLayer: function(item) {
        var zoomLimits = App.MapZoom;

        if (!item) {
          return L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
            attribution: "&copy; <a href=\"http://osm.org/copyright\">OpenStreetMap</a> contributors",
            maxZoom: zoomLimits.MAX,
            maxNativeZoom: zoomLimits.MAX_NATIVE_TILE
          });
        }

        if (item.protocol === "wms") {
          return L.tileLayer.wms(item.provider, {
            attribution: item.attribution,
            layers: item.layer_names,
            format: (item.transparent ? "image/png" : "image/jpeg"),
            transparent: (item.transparent),
            opacity: (item.opacity ? item.opacity : 1),
            maxZoom: zoomLimits.MAX
          });
        }

        return L.tileLayer(item.provider, {
          attribution: item.attribution,
          maxZoom: zoomLimits.MAX,
          maxNativeZoom: zoomLimits.MAX_NATIVE_TILE
        });
      },

      addMarkers: function(map, markers, settings) {
        var clusters = App.MapMarkerClusters.leafletGroup(map);

        markers.features.forEach(function(feature) {
          var coordinates = feature.geometry && feature.geometry.coordinates;
          if (!coordinates) {
            return;
          }

          var properties = feature.properties || {};
          var title = App.MapPopupCard.escapeHtml(properties.title);
          var card = App.OffersMap.popupCard(properties, settings);

          L.marker([coordinates[1], coordinates[0]], {
            icon: App.Utils.getLeafletMarkerHTML(null, null, title)
          })
            .bindPopup(App.MapPopupCard.html(card), App.MapPopupCard.leafletOptions(card))
            .addTo(clusters);
        });
      }
    },

    mapbox: {
      create: function(entry, settings, markers) {
        App.MapboxLoader.load(function() {
          if (entry.destroyed) {
            return;
          }

          // Closed again before Mapbox finished loading: a map built in the
          // hidden area would fit its markers into no space. The next opening
          // builds it anew.
          if (entry.container.closest(".js-offers-map-panel[hidden]")) {
            delete entry.container.dataset.initialized;
            App.OffersMap.maps = App.OffersMap.maps.filter(function(other) {
              return other !== entry;
            });
            return;
          }

          var bounds = settings.bounds;
          var options = {
            container: entry.container,
            style: settings.mapboxStyle,
            cooperativeGestures: true,
            locale: {
              "ScrollZoomBlocker.CtrlMessage": "Zum Zoomen der Karte Strg + Scrollen verwenden",
              "ScrollZoomBlocker.CmdMessage": "⌘ gedrückt halten und scrollen, um die Karte zu zoomen",
              "TouchPanBlocker.Message": "Zum Verschieben der Karte zwei Finger verwenden"
            }
          };

          if (bounds) {
            options.bounds = [[bounds.west, bounds.south], [bounds.east, bounds.north]];
            options.fitBoundsOptions = { padding: FIT_PADDING };
          } else {
            options.center = [settings.longitude, settings.latitude];
            options.zoom = settings.zoom;
          }

          window.mapboxgl.accessToken = settings.mapboxToken;

          var map = new window.mapboxgl.Map(options);

          entry.map = map;

          // Top left like the Leaflet zoom buttons: the top right corner holds
          // the button that hides the map.
          map.addControl(new window.mapboxgl.NavigationControl({ showCompass: false }), "top-left");

          map.once("load", function() {
            App.OffersMap.mapbox.addMarkers(map, markers, settings);
          });
        });
      },

      addMarkers: function(map, markers, settings) {
        App.MapMarkerClusters.mapbox(map, CLUSTER_SOURCE_ID, markers, function(feature) {
          return App.OffersMap.mapbox.marker(feature, settings);
        });
      },

      marker: function(feature, settings) {
        var coordinates = feature.geometry.coordinates;
        var properties = feature.properties || {};
        var card = App.OffersMap.popupCard(properties, settings);

        var popup = new window.mapboxgl.Popup(App.MapPopupCard.mapboxOptions(card))
          .setHTML(App.MapPopupCard.html(card));

        popup.on("open", function() {
          App.MapPopupCard.labelCloseButton(
            popup.getElement(), ".mapboxgl-popup-close-button", settings.closePopupLabel
          );
        });

        return new window.mapboxgl.Marker({
          element: App.OffersMap.mapbox.markerElement(properties.title),
          anchor: "center"
        })
          .setLngLat([coordinates[0], coordinates[1]])
          .setPopup(popup);
      },

      markerElement: function(title) {
        var element = document.createElement("div");
        element.className = "map-marker";

        var icon = document.createElement("div");
        icon.className = "map-icon icon-circle";
        icon.style.backgroundColor = App.Utils.getBrandColor();
        icon.setAttribute("role", "img");
        icon.setAttribute("aria-label", title || "");
        element.appendChild(icon);

        return element;
      }
    }
  };
}).call(this);
