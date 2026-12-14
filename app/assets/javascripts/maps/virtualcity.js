(function() {
  "use strict";

  // VC-side toggle for masterportal pins is intentionally NOT implemented in this iteration.
  // VC layers are configured via the VCS module config and don't share the layer-control surface
  // used by Leaflet/Mapbox. See C_PLANS/masterportal-pins-toggle-on-user-maps.md (C_STEP 7) for
  // the deferred follow-up.
  class VirtualcityMapController {
    constructor(element) {
      this.element = element;

      this.initializeProperties();
      // this.bindEventListeners();

      this.createMap();
      // this.setupLayers();
      // this.setupPlugins();
      // this.setupEventListenersForUpdatingFormInputs();
      // this.setupEventListenersForUpdatingMapCenter();
    }

    initializeProperties() {
      const $element = $(this.element);

      // Map configuration
      this.mapCenterLatitude = $element.data("map-center-latitude");
      this.mapCenterLongitude = $element.data("map-center-longitude");
      this.mapCenterLatLng = new L.LatLng(this.mapCenterLatitude, this.mapCenterLongitude);
      this.mapCenterAltitude = $element.data("map-center-altitude");
      this.zoom = $element.data("map-zoom");
      this.placement = $element.data("placement");

      /// // Layer configuration
      /// this.layersData = $element.data('layers-data');
      /// this.baseLayers = {};
      /// this.overlayLayers = {};
      this.adminFeatures = $element.data("admin-features");
      this.masterportalPinsLayerLabel = $element.data("masterportal-pins-layer-label") || "Masterportal-Pins";

      // Features configuration
      this.features = $element.data("features");
      this.process = $element.data("process");

      // Editing configuration
      this.editable = $element.data("editable");
      this.adminEditor = $element.data("admin-editor");
      this.editingProjektMap = $element.data("editing-projekt-map");
      this.enableShapes = $element.data("enable-shapes");
      this.editableLayers = [];
      this.editableLayersLimit = $element.data("map-features-limit")
      /// this.centerMarker = null;
      this.defaultFeatureColor = this.adminEditor ? "#ff0000" : App.Utils.getBrandColor();
      /// this.featureColor = null;
      /// this.featureIconName = null;
      /// this.featureCategoryName = null;

      // Form inputs
      this.latitudeInput = document.querySelector('[data-latitude-input-for="' + this.element.id + '"]');
      this.longitudeInput = document.querySelector('[data-longitude-input-for="' + this.element.id + '"]');
      this.altitudeInput = document.querySelector('[data-longitude-input-for="' + this.element.id + '"]');
      this.zoomInput = document.querySelector('[data-zoom-input-for="' + this.element.id + '"]');
      this.featuresInput = document.querySelector('[data-features-input-for="' + this.element.id + '"]');
    }

    bindEventListeners() {
      /// this.openMarkerPopup = this.openMarkerPopup.bind(this);
    }

    createMap() {
      const instance = this;

      const script = document.createElement('script');
      script.src = '/vcmap/vcmap-core.js';
      script.type = 'module';
      document.head.appendChild(script);

      script.onload = function() {
        function addZoomControls() {
          const zoomControlContainer = document.createElement('div');
          zoomControlContainer.className = 'controls zoom-controls';
          instance.element.appendChild(zoomControlContainer);

          const zoomInButton = document.createElement('button');
          zoomInButton.type = 'button';
          zoomInButton.addEventListener('click', function(event) { zoom(true); });
          zoomInButton.innerHTML = '+';
          zoomControlContainer.appendChild(zoomInButton);

          const zoomOutButton = document.createElement('button');
          zoomOutButton.type = 'button';
          zoomOutButton.addEventListener('click', function(event) { zoom(false); });
          zoomOutButton.innerHTML = '−';
          zoomControlContainer.appendChild(zoomOutButton);
        }

        function addResetViewControl() {
          const container = document.createElement('div');
          container.className = 'controls reset-view-control';

          const button = document.createElement('button');
          button.type = 'button';
          button.innerHTML = '<i class="fas fa-home"></i>';
          button.title = 'Ansicht zurücksetzen';
          button.addEventListener('click', function(e) {
            e.preventDefault();
            setDefaultView(instance.map);
          });

          container.appendChild(button);
          instance.element.appendChild(container);
        }

        function zoom(zoomIn) {
          event.preventDefault();

          instance.map.getViewpoint().then(function(viewpoint) {
            if (zoomIn) {
              viewpoint.distance /= 2;
            } else {
              viewpoint.distance *= 2;
            }

            viewpoint.animate = true;
            viewpoint.duration = 0.5;
            viewpoint.cameraPosition = null;

            instance.map.gotoViewpoint(viewpoint);
          });
        }

        function loadModule(app, url) {
          fetch(url)
            .then(function(response) {
              if (!response.ok) {
                throw new Error('Network response was not ok ' + response.statusText);
              }
              return response.json();
            })
            .then(function(config) {
              const module = new window.vcs.VcsModule(config);
              app.addModule(module, function(err) {
                if (err) {
                  console.log('Error adding module:', err);
                } else {
                  console.log('Module added:', url);
                }
              });
            })
            .catch(function(error) {
              console.log('Error loading module:', error);
            });
        }

        function setDefaultView(map) {
          const zoomMatrix = {
            18: 200,
            17: 400,
            16: 800,
            15: 1400,
            14: 2400,
            13: 4800,
            12: 9600
          };

          const viewpoint = new vcs.Viewpoint({
            "groundPosition": [
              instance.mapCenterLongitude,
              instance.mapCenterLatitude
            ],
            "distance": zoomMatrix[instance.zoom] || 9600,
            "pitch": -35,
            "animate": true
          });

          map.gotoViewpoint(viewpoint);
        }

        instance.app = new window.vcs.VcsApp();
        instance.app.maps.setTarget(instance.element);
        loadModule(instance.app, '/vcmap/kempten3.config.json')

        window.CESIUM_BASE_URL = '/vcmap/assets/cesium/';
        window.vcsApp = instance.app;

        instance.app.maps.mapActivated.addEventListener(function(map) {
          if ( map.className === 'CesiumMap') {
            instance.map = map;
            setDefaultView(map);
            addZoomControls();
            addResetViewControl();
            instance.toggleControlVisibility();
            instance.setupExpandControl();
            instance.setupEditingControls();
            instance.renderFeatures();
            instance.addAdminFeaturesAsLayer();
            instance.createFeatureInfoSession();
            instance.arrangeControls();

            // The wheel and the fingers as on every map (custom/map_gestures.js).
            if (App.MapGestures && !instance.releaseGestures) {
              instance.releaseGestures = App.MapGestures.guard(instance.element, map.getScene ? map.getScene() : null);
            }
          }
        });
      }

      if (this.editableLayersLimit && this.editableLayersLimit > 1) {
        this.addHintAboutEditableLayersLimit();
      }
    }

    setupEventListenersForNewFeatures() {
    }

    setupExpandControl() {
      const instance = this;

      const expandControlContainer = document.createElement('div');
      expandControlContainer.className = 'controls expand-control';
      instance.element.appendChild(expandControlContainer);

      const expandButton = document.createElement('button');
      expandButton.type = 'button';
      expandButton.className = 'vc-expand-button';
      expandButton.innerHTML = '<i class="fas fa-expand"></i>';
      expandButton.title = 'Vollbild-Modus';
      expandControlContainer.appendChild(expandButton);

      expandButton.addEventListener('click', function(e) {
        e.preventDefault();
        instance.toggleExpand();
      });

      App.Map.bindEscToCollapseExpanded();
    }

    toggleExpand() {
      if (this.element.classList.contains('expanded')) {
        this.collapseMap();
      } else {
        this.expandMap();
      }
    }

    expandMap() {
      const grows = this.growsFromItsPlace();

      if (grows) {
        App.MapLargerView.hold(this.element);
      }

      this.element.classList.add('expanded');
      this.updateExpandButton(true);
      this.resizeMap();
      this.toggleControlVisibility();

      if (grows) {
        App.MapLargerView.grow(this.element);
      }
    }

    collapseMap() {
      if (!this.element.classList.contains('expanded')) return;

      const instance = this;
      const collapse = function() {
        instance.element.classList.remove('expanded');
        instance.updateExpandButton(false);
        instance.resizeMap();
        instance.toggleControlVisibility();
      };

      if (this.growsFromItsPlace()) {
        App.MapLargerView.shrink(this.element, collapse);
      } else {
        collapse();
      }
    }

    // In the redesigned frontend the map grows out of its place into a sheet and shrinks
    // back into it (custom/map_larger_view.js).
    growsFromItsPlace() {
      return !!(App.MapLargerView && App.MapLargerView.handles(this.element));
    }

    updateExpandButton(expanded) {
      const button = this.element.querySelector('.vc-expand-button');

      if (button) {
        button.innerHTML = '<i class="fas ' + (expanded ? 'fa-compress' : 'fa-expand') + '"></i>';
      }
    }

    resizeMap() {
      const widget = this.map && (this.map.getCesiumWidget ? this.map.getCesiumWidget() : this.map.cesiumWidget);

      if (widget && widget.resize) widget.resize();
    }

    // The knobs of the redesigned pages in place of the rows of buttons of VirtualCity,
    // which stay in the page and do the work (custom/map_knobs.js).
    arrangeControls() {
      if (!App.MapKnobs || !App.MapKnobs.applies(this.element)) return;

      const instance = this;

      if (this.knobs) this.knobs.release();

      this.knobs = App.MapKnobs.virtualcity({
        element: this.element,
        editable: Boolean(this.editable),
        finish: function() { instance.finishDrawing(); },
        cancel: function() { instance.cancelDrawing(); }
      });
    }

    // setupLayers() {
    // }

    // createLayer(item) {
    // }

    addAdminFeaturesAsLayer() {
      const instance = this;

      if (Array.isArray(instance.adminFeatures)) {
        instance.adminFeatures.forEach(function(featuresCollection) {
          featuresCollection.features.forEach(function(feature) {
            instance.drawPredefinedFeature(feature, '_adminFeaturesLayer', '#008000');
          });
        });
      } else if (instance.adminFeatures.type === 'FeatureCollection') {
        instance.adminFeatures.features.forEach(function(feature) {
          instance.drawPredefinedFeature(feature, '_adminFeaturesLayer', '#008000');
        });
      } else if (instance.adminFeatures.type === 'Feature') {
        instance.drawPredefinedFeature(instance.adminFeatures, '_adminFeaturesLayer', '#008000');
      }
    }

    addHintAboutEditableLayersLimit() {
      const hintControl = document.createElement('div');
      hintControl.className = 'controls feature-limit-hint-control';
      hintControl.innerHTML = 'Sie dürfen insgesamt ' + this.editableLayersLimit + ' Pins setzen.'

      this.element.appendChild(hintControl);
    }

    renderAdminFeaturesNote() {
    }

    setupPlugins() {
    }

    renderFeatures() {
      if (!this.app || !this.map) return;

      if (this.features && Object.keys(this.features).length > 0) {
        const instance = this;
        const layerName = instance.editable ? '_editorLayer' : '_predefinedFeaturesLayer';

        if (Array.isArray(instance.features)) {
          instance.features.forEach(function(element) {
            if (element.type === 'FeatureCollection') {
              element.features.forEach(function(feature) {
                instance.drawPredefinedFeature(feature, layerName, instance.defaultFeatureColor);
              });
            } else if (element.type === 'Feature') {
              instance.drawPredefinedFeature(element, layerName, instance.defaultFeatureColor);
            }
          });
        } else if (instance.features.type === 'FeatureCollection') {
          instance.features.features.forEach(function(feature) {
            instance.drawPredefinedFeature(feature, layerName, instance.defaultFeatureColor);
          });
        } else if (instance.features.type === 'Feature') {
          instance.drawPredefinedFeature(instance.features, layerName, instance.defaultFeatureColor);
        }
      }
    }

    // A category with an uploaded icon shows that icon instead of the dot, once
    // it has loaded; the dot stays when it does not load.
    showIconMarker(vcfeature, iconUrl) {
      App.Utils
        .getVirtualcityIconMarker(iconUrl)
        .then((src) => {
          const iconStyle = new vcs.VectorStyleItem({});
          iconStyle.image = new ol.style.Icon({ src: src });
          vcfeature.setStyle(iconStyle.style);
        })
        .catch(() => {});
    }

    drawPredefinedFeature(feature, layerName, color) {
      const layer = this.app.layers.getByKey(layerName) || this.createMapLayer(layerName);
      let vcfeature;

      if (feature.geometry.type === 'Point') {
        vcfeature = new ol.Feature({ geometry: new ol.geom.Point([
          feature.geometry.coordinates[0],
          feature.geometry.coordinates[1],
          feature.geometry.coordinates[2]
        ])});

        const pinStyle = new vcs.VectorStyleItem({});
        pinStyle.image = new ol.style.Icon({
          src: App.Utils.getVirtualcityMarkerHTML(color, (feature.properties || {}).feature_icon_unicode)
        });

        vcfeature.setStyle(pinStyle.style);
        vcfeature.set('olcs_altitudeMode', 'absolute');

        if (feature.properties && feature.properties.feature_icon_url) {
          this.showIconMarker(vcfeature, feature.properties.feature_icon_url);
        }

        vcfeature.data = {
          resource_type: feature.properties.resource_type,
          resource_id: feature.properties.id,
          id: feature.properties.id
        }

        layer.addFeatures([vcfeature]);

      } else if (feature.geometry.type === 'Polygon') {
        const vcfeature_coordinates = feature.geometry.coordinates[0].map(function(c) {
          return [c[0], c[1], c[2]];
        });
        vcfeature = new ol.Feature({ geometry: new ol.geom.Polygon([vcfeature_coordinates])});

        const polygonStyle = new vcs.VectorStyleItem({});
        polygonStyle.fillColor = App.Utils.hexToRgba(color, 0.3);
        polygonStyle.stroke = new ol.style.Stroke({
          color: "#ffffff",
          width: 3
        });

        vcfeature.setStyle(polygonStyle.style);
        vcfeature.set('olcs_altitudeMode', 'relativeToGround');

        vcfeature.data = {
          resource_type: feature.properties.resource_type,
          resource_id: feature.properties.id,
          id: feature.properties.id
        }


        layer.addFeatures([vcfeature]);
      }
    }

    createFeatureInfoSession() {
      const instance = this;

      function CustomFeatureInfoInteraction(instance) {
        window.vcs.AbstractInteraction.call(
          this,
          window.vcs.EventType.CLICK,
          window.vcs.ModificationKeyType.NONE
        );

        this.instance = instance;
        this.layerName = '_popupLayer';
        window.vcs.AbstractInteraction.prototype.setActive.call(this);
      }

      CustomFeatureInfoInteraction.prototype = Object.create(window.vcs.AbstractInteraction.prototype);
      CustomFeatureInfoInteraction.prototype.constructor = CustomFeatureInfoInteraction;

      CustomFeatureInfoInteraction.prototype.pipe = function(event) {
        const feature = event.feature
        const featureLayerName = feature[window.vcs.vcsLayerName]
        const editable = this.instance.editable

        if (feature && !editable && featureLayerName == '_predefinedFeaturesLayer') {
          this.instance.openMarkerPopup(feature);
        }
        return event;
      };

      const eventHandler = this.app.maps.eventHandler;
      let stop;

      const interaction = new CustomFeatureInfoInteraction(instance);

      const listener = eventHandler.addExclusiveInteraction(interaction, function() {
        if (stop) stop();
      });

      const currentType = eventHandler.featureInteraction.active;
      eventHandler.featureInteraction.setActive(window.vcs.EventType.CLICK);

      const stopped = new window.vcs.VcsEvent();

      stop = function() {
        listener();
        interaction.destroy();
        eventHandler.featureInteraction.setActive(currentType);
        stopped.raiseEvent();
        stopped.destroy();
      };

      return { stopped, stop };
    }

    openMarkerPopup(feature) {
      const instance = this;

      const existing = document.getElementById('vc-popup');
      if (existing) existing.remove();

      const popup = document.createElement('div');
      popup.id = 'vc-popup';
      popup.className = 'leaflet-popup-content-wrapper';

      const popupContent = document.createElement('div');
      popupContent.id = "vc-popup-content"
      popupContent.className = 'leaflet-popup-content';

      const closeButton = document.createElement('a');
      closeButton.className = 'popup-close-button';
      closeButton.href = '#close';
      closeButton.style.outline = 'none';
      closeButton.innerHTML = '×';
      closeButton.onclick = function(e) { e.preventDefault(); $("#vc-popup").remove(); };

      popup.appendChild(closeButton);
      popup.appendChild(popupContent);

      const resourceType = feature.data.resource_type;
      const resourceId = feature.data.id;
      const popupDataUrl = App.MapPopup.getPopupDataUrl(resourceType, feature.data);

      if (!popupDataUrl) { return };

      $.ajax(popupDataUrl, {
        type: "GET",
        dataType: "json",
        success: function(data) {
          popupContent.innerHTML = App.MapPopup.generatePopupContent(data, resourceType);
          instance.element.appendChild(popup);
        }
      });
    }

    createMapLayer(layerName) {
      const layer = new vcs.VectorLayer({
        name: layerName,
        projection: vcs.wgs84Projection.toJSON(),
        zIndex: vcs.maxZIndex - 1,
        vectorProperties: {
          altitudeMode: 'relativeToGround'
        }
      });

      // layer will not be serialized
      vcs.markVolatile(layer);
    
      // activate and add layer
      layer.activate();
      this.app.layers.add(layer);

      return layer;
    }

    setupEditingControls() {
      if (!this.editable)  return;

      const instance = this;

      instance.drawButtons = {};

      function drawFeature(geometryType) {
        const layer = instance.app.layers.getByKey('_editorLayer') || instance.createMapLayer('_editorLayer');
        layer.activate();

        const session = vcs.startCreateFeatureSession(instance.app, layer, geometryType);
        const button = instance.drawButtons[geometryType];

        // The button of the tool in use carries "active", for the knobs of the redesigned
        // pages. A new session stops the one before.
        instance.drawSession = session;
        instance.drawingFeature = null;
        if (button) button.classList.add('active');

        session.stopped.addEventListener(function() {
          if (button) button.classList.remove('active');

          if (instance.drawSession === session) {
            instance.drawSession = null;
            instance.drawingFeature = null;
          }
        });

        session.featureCreated.addEventListener(function(feature) {
          instance.drawingFeature = feature;

          if ( feature.getGeometry() instanceof ol.geom.Polygon ) {
            feature.set('olcs_altitudeMode', 'relativeToGround');
            const polygonStyle = new vcs.VectorStyleItem({});
            polygonStyle.fillColor = App.Utils.hexToRgba(instance.defaultFeatureColor, 0.3);
            polygonStyle.stroke = new ol.style.Stroke({
              color: "#fff",
              width: 2
            });
            feature.setStyle(polygonStyle.style);
          } else if ( feature.getGeometry() instanceof ol.geom.Point ) {
            feature.set('olcs_altitudeMode', 'relativeToGround');
            const editorPinStyle = new vcs.VectorStyleItem({});
            editorPinStyle.image = new ol.style.Icon({
              src: App.Utils.getVirtualcityMarkerHTML(instance.defaultFeatureColor)
            });
            feature.setStyle(editorPinStyle.style);
          }
        });

        session.creationFinished.addEventListener(function(feature) {
          instance.drawingFeature = null;

          if ( !feature ) { return; }

          // The limit counts finished shapes: a shape given up takes nothing away.
          if (!instance.adminEditor) {
            const others = layer.getFeatures().filter(function(other) { return other !== feature; });
            const surplus = others.length + 1 - instance.editableLayersLimit;

            if (surplus > 0) {
              layer.removeFeaturesById(others.slice(0, surplus).map(function(other) { return other.getId(); }));
            }
          }

          instance.writeFeatures(layer);
        });
      }

      const editingControlContainer = document.createElement('div');
      editingControlContainer.className = 'controls editing-controls';
      instance.element.appendChild(editingControlContainer);

      const drawPointControl = document.createElement('button');
      drawPointControl.type = 'button';
      drawPointControl.className = 'vc-draw-point';
      drawPointControl.innerHTML = '<i class="fas fa-map-marker-alt"></i>';
      drawPointControl.title = 'Pin setzen';
      editingControlContainer.appendChild(drawPointControl);
      instance.drawButtons[vcs.GeometryType.Point] = drawPointControl;

      drawPointControl.addEventListener('click', function(e) {
        e.preventDefault();
        drawFeature(vcs.GeometryType.Point)
      });

      const drawPolygonControl = document.createElement('button');
      drawPolygonControl.type = 'button';
      drawPolygonControl.className = 'vc-draw-polygon';
      drawPolygonControl.innerHTML = '<i class="fas fa-draw-polygon"></i>';
      drawPolygonControl.title = 'Fläche zeichnen';
      editingControlContainer.appendChild(drawPolygonControl);
      instance.drawButtons[vcs.GeometryType.Polygon] = drawPolygonControl;

      drawPolygonControl.addEventListener('click', function(e) {
        e.preventDefault();
        drawFeature(vcs.GeometryType.Polygon)
      });

      const clearControl = document.createElement('button');
      clearControl.type = 'button';
      clearControl.className = 'vc-clear';
      clearControl.innerHTML = '<i class="fas fa-trash-alt"></i>';
      clearControl.title = 'Alle Objekte entfernen';
      editingControlContainer.appendChild(clearControl);

      clearControl.addEventListener('click', function(e) {
        e.preventDefault();
        const layer = instance.app.layers.getByKey('_editorLayer') || instance.createMapLayer('_editorLayer');
        instance.app.layers.remove(layer)
        instance.featuresInput.value = JSON.stringify({ type: "FeatureCollection", features: [] });
      });
    }

    // "Fertig" in the bar of the knobs: the shape is done.
    finishDrawing() {
      const session = this.drawSession;

      if (!session) return;

      session.finish();
      session.stop();
    }

    // "Abbrechen": the shape in the making goes, what was drawn before stays.
    cancelDrawing() {
      const session = this.drawSession;

      if (!session) return;

      const feature = this.drawingFeature;
      const layer = this.app && this.app.layers.getByKey('_editorLayer');

      session.stop();

      if (feature && layer) {
        layer.removeFeaturesById([feature.getId()]);
        this.writeFeatures(layer);
      }
    }

    writeFeatures(layer) {
      if (!this.featuresInput) return;

      const instance = this;

      this.featuresInput.value = JSON.stringify({
        type: "FeatureCollection",
        features: layer.getFeatures().map(function(feature) {
          return instance.toGeoJSONFeature(feature);
        })
      });
    }

    toGeoJSONFeature(feature) {
      const geometry = feature.getGeometry();
      let geoJSONFeature = {
        type: "Feature",
        geometry: {},
        properties: {}
      };

      if (geometry instanceof ol.geom.Point) {
        const wgs84coordinates = vcs.Projection.mercatorToWgs84(geometry.getCoordinates());

        geoJSONFeature.geometry.type = 'Point';
        geoJSONFeature.geometry.coordinates = [wgs84coordinates[0], wgs84coordinates[1], wgs84coordinates[2]];

      } else if (geometry instanceof ol.geom.Polygon) {
        const wgs84coordinates = geometry.getLinearRing(0).getCoordinates().map(function(c) {
          return vcs.Projection.mercatorToWgs84(c);
        });

        geoJSONFeature.geometry.type = 'Polygon';
        geoJSONFeature.geometry.coordinates = [wgs84coordinates];
      }
      return geoJSONFeature;
    }

    placeCenterMarker(centerLatLng, instance) {
      /// if (instance.centerMarker) {
      ///   instance.map.removeLayer(instance.centerMarker);
      /// }

      /// const centerMarker = L.marker(centerLatLng, {
      ///   draggable: true,
      ///   icon: App.Utils.getVirtualcityMarkerHTML()
      /// })

      /// instance.centerMarker = centerMarker;
      /// instance.map.addLayer(centerMarker);
      /// instance.latitudeInput.value = centerMarker.getLatLng().lat.toFixed(6);
      /// instance.longitudeInput.value = centerMarker.getLatLng().lng.toFixed(6);
    }

    setupEventListenersForEditableFeature(map, layer) {
      /// layer.on('click', function() {
      ///   if (!map.pm.globalDrawModeEnabled() && !map.pm.globalDragModeEnabled() && !layer.pm.enabled()) {
      ///     layer.pm.enable({ allowSelfIntersection: false });
      ///   }
      /// });

      /// map.on('click', function(e) {
      ///   const isMarker = layer instanceof L.Marker;

      ///   if (!isMarker && layer.pm.enabled() && !layer.getBounds().contains(e.latlng)) {
      ///     layer.pm.disable();
      ///   }
      /// });

      /// layer.on("pm:drawstart", function() { layer.pm.disable() });
      /// layer.on("pm:dragenable", function() { layer.pm.disable() });
    }

    setupEventListenersForUpdatingFormInputs() {
      /// if (!this.editable) return;

      /// const self = this;

      /// this.map.on('move', function() {
      ///   if (!self.editingProjektMap) {
      ///     self.latitudeInput.value = self.map.getCenter().lat.toFixed(6);
      ///     self.longitudeInput.value = self.map.getCenter().lng.toFixed(6);
      ///     self.zoomInput.value = self.map.getZoom();
      ///   }
      /// });

      /// this.map.on('zoomend', function() {
      ///   self.zoomInput.value = self.map.getZoom();
      /// });

      /// this.map.on('pm:create', function(e) {
      ///   if (!self.adminEditor && self.editableLayers.length >= self.editableLayersLimit) {
      ///     self.map.removeLayer(self.editableLayers.pop());
      ///   }

      ///   self.editableLayers.push(e.layer);

      ///   e.layer.on('pm:edit', function(e) {
      ///     self.updateFeaturesInput(self.featuresInput, self.editableLayers);
      ///   });

      ///   self.updateFeaturesInput(self.featuresInput, self.editableLayers);
      ///   self.zoomInput.value = self.map.getZoom();
      /// });

      /// this.map.on('pm:dragend', function(e) {
      ///   if (!self.editingProjektMap) {
      ///     self.latitudeInput.value = self.map.getCenter().lat.toFixed(6);
      ///     self.longitudeInput.value = self.map.getCenter().lng.toFixed(6);
      ///     self.zoomInput.value = self.map.getZoom();
      ///   }
      /// });
    }

    updateFeaturesInput(featuresInput, editableLayers) {
      /// L.Layer.include({
      ///   toGeoJSONWithOptions: function() {
      ///     const layer = this;
      ///     const allowedOptions = ['feature_color', 'feature_icon_name', 'feature_category_name'];
      ///     const geojson = this.toGeoJSON();
      ///     geojson.properties = geojson.properties || {};

      ///     allowedOptions.forEach( function(option) {
      ///       if ( option in layer.options ) {
      ///         geojson.properties[option] = layer.options[option];
      ///       }
      ///     })
      ///     return geojson;
      ///   }
      /// })

      /// const featuresData = editableLayers.map(function(layer) {
      ///   if ( layer.options.shape == 'Circle' ) {
      ///     return L.PM.Utils.circleToPolygon(layer, 60).toGeoJSONWithOptions();
      ///   } else {
      ///     return layer.toGeoJSONWithOptions();
      ///   }
      /// })

      /// var featureCollection = {
      ///   type: 'FeatureCollection',
      ///   features: featuresData
      /// };

      /// featuresInput.value = JSON.stringify(featureCollection);
    }

    toggleControlVisibility() {
      // const layerControl = this.element.querySelector('.leaflet-control-layers');
      // const locateControl = this.element.querySelector('.leaflet-control-locate');
      // const geoSearchControl = this.element.querySelector('.leaflet-control-container > .leaflet-control-geosearch.leaflet-geosearch-bar');

      // if ( this.element.offsetWidth < 700 ) {
      //   [layerControl, locateControl, geoSearchControl].forEach(control => {
      //     if (control) control.style.display = 'none';
      //   });
      // } else {
      //   [layerControl, locateControl, geoSearchControl].forEach(control => {
      //     if (control) control.style.display = '';
      //   });
      // }
    }

    setupEventListenersForUpdatingMapCenter() {
      /// if (!this.editable) return;

      /// const selectElement = document.querySelector('.js-update-map-center');
      /// if ( !selectElement ) return;

      /// selectElement.addEventListener('change', (event) => {
      ///   const selectedOption = event.target.selectedOptions[0];
      ///   const latitude = selectedOption.dataset.latitude || event.target.dataset.defaultLatitude || this.mapCenterLatitude;
      ///   const longitude = selectedOption.dataset.longitude || event.target.dataset.defaultLongitude || this.mapCenterLongitude;

      ///   if (latitude && longitude) {
      ///     const newCenter = new L.LatLng(latitude, longitude);
      ///     this.map.setView(newCenter, this.map.getZoom());
      ///   }
      /// });
    }
  }

  window.App.VirtualcityMapController = VirtualcityMapController;
}).call(this);
