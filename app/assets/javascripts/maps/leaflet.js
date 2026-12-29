(function() {
  "use strict";

  const SEARCH_COUNTRY_CODES = "de";
  const SEARCH_BIAS_DEGREES = 0.3;
  const ADDRESS_MARKER_MIN_ZOOM = 16;

  class AddressTableProvider {
    constructor(url) {
      this.url = url;
      this.options = { params: {} };
    }

    search({ query }) {
      const separator = this.url.indexOf("?") === -1 ? "?" : "&";

      return fetch(this.url + separator + "query=" + encodeURIComponent(query), {
        credentials: "same-origin",
        headers: { Accept: "application/json" }
      })
        .then((response) => response.ok ? response.json() : [])
        .then((items) => items.map((item) => ({
          x: item.lng,
          y: item.lat,
          label: item.label,
          bounds: null,
          raw: item
        })));
    }
  }

  class LeafletMapController {
    constructor(element) {
      this.element = element;

      this.initializeProperties();
      this.bindEventListeners();

      this.createMap();
      this.setupExpandControl();
      this.addResetViewControl();
      this.setupLayers();
      this.setupPlugins();
      this.renderFeatures();
      this.setupEditingControls();
      this.setupEventListenersForUpdatingFormInputs();
      this.setupAddressInput();

      // A map to look at has its knobs in the column of a map to draw on, without the tools.
      if (App.MapToolColumn) {
        App.MapToolColumn.arrangeView(this);
      }

      this.toggleControlVisibility();
      this.setupEventListenersForUpdatingMapCenter();

      // On the redesigned pages the credits of the map fold into a knob (custom/map_credit.js).
      if (App.MapCredit && App.MapCredit.applies(this)) {
        this.credit = App.MapCredit.setup(this);
      }

      // There the knobs are named by hints in the look of the pages (custom/map_hints.js).
      if (App.MapHints && App.MapHints.applies(this)) {
        this.hints = App.MapHints.setup(this);
      }

      this.placeCenterMarker = this.placeCenterMarker.bind(this)

      if (!this.editable) {
        App.MapKeyboardFocus.neutralize(this.element);
      }
    }

    initializeProperties() {
      const $element = $(this.element);

      // Map configuration
      this.mapCenterLatitude = $element.data("map-center-latitude");
      this.mapCenterLongitude = $element.data("map-center-longitude");
      this.mapCenterLatLng = new L.LatLng(this.mapCenterLatitude, this.mapCenterLongitude);
      this.zoom = $element.data("map-zoom");
      this.placement = $element.data("placement");

      // Layer configuration
      this.layersData = $element.data('layers-data');
      this.baseLayers = {};
      this.overlayLayers = {};
      this.adminFeatures = $element.data("admin-features");
      this.masterportalPinsLayerLabel = $element.data("masterportal-pins-layer-label") || "Masterportal-Pins";
      this.masterportalDefaultIconUrl = $element.data("masterportal-default-icon-url");
      this.expandLabel = $element.data("expand-label") || "Karte vergrößern";
      this.collapseLabel = $element.data("collapse-label") || "Karte verkleinern";
      this.placeByKeyboardLabel = $element.data("place-by-keyboard-label");
      this.markerPlacedLabel = $element.data("marker-placed-label");
      this.masterportalImageIcons = {};
      this.masterportalPinsClusterGroup = null;
      this.hasMasterportalPins = false;
      this.layerControl = null;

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
      this.markedAreasCheckUrl = $element.data("marked-areas-check-url");
      this.addressSearchUrl = $element.data("address-search-url");
      this.markedAreasOutsideText = $element.data("marked-areas-outside-text");
      this.centerMarker = null;
      this.defaultFeatureColor = this.adminEditor ? "#ff0000" : App.Utils.getBrandColor();
      this.featureColor = null;
      this.featureIconName = null;
      this.featureCategoryName = null;

      // Form inputs
      this.latitudeInput = document.querySelector('[data-latitude-input-for="' + this.element.id + '"]');
      this.longitudeInput = document.querySelector('[data-longitude-input-for="' + this.element.id + '"]');
      this.zoomInput = document.querySelector('[data-zoom-input-for="' + this.element.id + '"]');
      this.featuresInput = document.querySelector('[data-features-input-for="' + this.element.id + '"]');
      this.markedAreasStatus = document.querySelector('[data-marked-areas-status-for="' + this.element.id + '"]');
      this.addressInput = document.querySelector('[data-address-input-for="' + this.element.id + '"]');
      this.addressStatus = document.querySelector('[data-address-status-for="' + this.element.id + '"]');
      this.addressSuggestions = document.querySelector('[data-address-suggestions-for="' + this.element.id + '"]');
    }

    bindEventListeners() {
      this.openMarkerPopup = this.openMarkerPopup.bind(this);
    }

    createMap() {
      this.map = L.map(this.element.id, {
        gestureHandling: true,
        maxZoom: App.MapZoom.MAX,
        zoomControl: false,
        keyboard: !!this.editable
      }).setView(this.mapCenterLatLng, this.zoom);

      const zoomControl = L.control.zoom({
        zoomInTitle: 'Hineinzoomen',
        zoomOutTitle: 'Herauszoomen'
      });

      this.map.addControl(zoomControl);

      this.setupEscKeyHandler();

      // The redesigned frontend draws its areas and lines rounder and with a light edge; the
      // drag handles take the colour of the map from this property (custom_new_design/map_shapes.scss).
      this.newDesign = !!this.element.closest('body.custom-new-design');
      if (this.newDesign) {
        this.element.style.setProperty('--map-feature-color', this.defaultFeatureColor);
      }

      this.map.pm.setGlobalOptions({
        markerStyle: {
          icon: App.Utils.getLeafletMarkerHTML(this.defaultFeatureColor),
        },
        pathOptions: this.shapeStyle(this.defaultFeatureColor, 'Polygon'),
        templineStyle: this.drawLineStyle('templine'),
        hintlineStyle: this.drawLineStyle('hintline')
      });

      if (this.editableLayersLimit && this.editableLayersLimit > 1) {
        this.addHintAboutEditableLayersLimit();
      }
    }

    // How an area or a line looks on the map. A line is a little thicker than the outline of an
    // area, so that it reads as a route and not as a border. Corners are drawn as small arcs
    // (custom/map_shapes.js).
    shapeStyle(color, type) {
      if (!this.newDesign) {
        return { weight: 2, color: color, opacity: 1, fillColor: color, fillOpacity: 0.2 };
      }

      const line = /^(Line|LineString|MultiLineString)$/.test(type);

      return {
        weight: line ? 4 : 3,
        color: color,
        opacity: 1,
        fillColor: color,
        fillOpacity: 0.12,
        lineCap: 'round',
        lineJoin: 'round',
        cornerRadius: 12,
        className: line ? 'dt-shape dt-shape-line' : 'dt-shape dt-shape-area'
      };
    }

    // While drawing: the sections already set are solid, the line to the pointer is dotted.
    drawLineStyle(kind) {
      const color = this.defaultFeatureColor;

      if (!this.newDesign) {
        return { color: color, dashArray: '5, 10' };
      }

      if (kind === 'hintline') {
        return { color: color, weight: 3, opacity: 0.9, dashArray: '0.1, 8', lineCap: 'round' };
      }

      return { color: color, weight: 3, lineCap: 'round', lineJoin: 'round', cornerRadius: 12 };
    }

    // Geoman draws every shape with the area style; a finished line gets the line style.
    styleDrawnLine(layer, shape) {
      if (!this.newDesign || shape !== 'Line' || !layer.setStyle) return;

      const style = this.shapeStyle(layer.options.color || this.defaultFeatureColor, 'Line');
      layer.setStyle({ weight: style.weight });
      layer.options.className = style.className;

      if (layer._path) {
        layer._path.classList.remove('dt-shape-area');
        layer._path.classList.add('dt-shape-line');
      }
    }

    setupEscKeyHandler() {
      const map = this.map;

      $(this.element).on('keydown', function(event) {
        if (event.which === 27) {
          map.closePopup();
        }
      });
    }

    whenIdle() {
      const instance = this;

      return new Promise((resolve) => {
        if (!instance.map) {
          resolve();
          return;
        }

        instance.map.whenReady(() => {
          const tileLayers = [];
          instance.map.eachLayer((layer) => {
            if (layer instanceof L.TileLayer) {
              tileLayers.push(layer);
            }
          });

          if (tileLayers.length === 0) {
            resolve();
            return;
          }

          let pending = tileLayers.length;
          tileLayers.forEach((layer) => {
            if (layer._loading === false) {
              pending -= 1;
              if (pending === 0) resolve();
              return;
            }

            layer.once('load', () => {
              pending -= 1;
              if (pending === 0) resolve();
            });
          });
        });
      });
    }

    // Who works the map with the keyboard moves it with the arrow keys and sets the marker
    // in its middle with Enter or Space. The marker that follows the mouse is no stop of
    // the Tab key: it has no name and nothing to do for the keyboard. While the map has the
    // keyboard focus it stands in the middle and shows where the marker will be set.
    setupKeyboardPlacing() {
      const map = this.map;
      const container = map.getContainer();
      let hint = null;
      let status = null;

      const quiet = () => {
        const element = hint && hint.getElement ? hint.getElement() : null;

        if (!element) return;

        element.setAttribute('tabindex', '-1');
        element.setAttribute('aria-hidden', 'true');
        element.removeAttribute('role');
      };

      const centre = () => {
        if (hint && hint._map && document.activeElement === container) {
          hint.setLatLng(map.getCenter());
        }
      };

      map.on('pm:drawstart', (event) => {
        if (event.shape !== 'Marker' || !(event.workingLayer instanceof L.Marker)) return;

        hint = event.workingLayer;
        // A new picture of the marker (another category) is not made a stop of the Tab key.
        hint.options.keyboard = false;
        quiet();
      });

      map.on('pm:globaloptionschanged', quiet);
      map.on('move', centre);
      container.addEventListener('focus', centre);

      if (this.placeByKeyboardLabel) {
        const note = document.createElement('p');

        note.id = container.id + '-keyboard-hint';
        note.className = 'show-for-sr';
        note.textContent = this.placeByKeyboardLabel;
        container.parentNode.insertBefore(note, container.nextSibling);
        container.setAttribute('aria-describedby', note.id);
      }

      if (this.markerPlacedLabel) {
        status = document.createElement('p');
        status.className = 'show-for-sr';
        status.setAttribute('role', 'status');
        container.parentNode.insertBefore(status, container.nextSibling);
      }

      container.addEventListener('keydown', (event) => {
        if (event.target !== container || event.altKey || event.ctrlKey || event.metaKey) return;
        if (event.key !== 'Enter' && event.key !== ' ') return;

        const draw = map.pm.Draw.Marker;

        if (!draw || !draw.enabled()) return;

        event.preventDefault();
        draw._createMarker({ latlng: map.getCenter() });

        if (status) {
          status.textContent = '';
          window.setTimeout(() => { status.textContent = this.markerPlacedLabel; }, 50);
        }
      });
    }

    setupEventListenersForNewFeatures() {
      const instance = this;

      instance.map.on('pm:create', function(e) {
        if (e.shape === 'Circle') {
          e.layer.options.shape = 'Circle';
        }

        instance.styleDrawnLine(e.layer, e.shape);

        e.layer.options.feature_color = instance.featureColor;
        e.layer.options.feature_icon_name = instance.featureIconName;
        e.layer.options.feature_category_name = instance.featureCategoryName;

        instance.setupEventListenersForEditableFeature(instance.map, e.layer);
      })
    }

    // Public Interface method for assistant map update and external use
    // DO NOT DELETE
    setMarkerTo(lat, lng, shouldScroll) {
      this.map.panTo(new L.LatLng(lat, lng));

      if (this.editingProjektMap) {
        this.placeCenterMarker([lat, lng])
      } else {
        const marker = L.marker([lat, lng], {
          icon: App.Utils.getLeafletMarkerHTML(this.defaultFeatureColor)
        });
        marker.addTo(this.map);
        this.map.fire('pm:create', { layer: marker, shape: 'Marker' });
      }

      if (shouldScroll) {
        this.map.getContainer().scrollIntoView({
          block: "center", inline: "nearest"
        })
      }
    }

    setupExpandControl() {
      const instance = this;

      L.Control.Expand = L.Control.extend({
        onAdd: function() {
          let container = document.createElement('div');
          container.className = 'control-container';

          let button = document.createElement('button');
          button.type = 'button';
          button.className = 'control-button js-map-expand-toggle';
          button.innerHTML = '<i class="fas fa-expand" aria-hidden="true"></i>';
          button.title = instance.expandLabel;
          button.setAttribute('aria-label', instance.expandLabel);

          container.appendChild(button);

          instance.expandButton = button;

          L.DomEvent.disableClickPropagation(container);

          container.addEventListener('click', (e) => {
            L.DomEvent.stopPropagation(e);

            instance.toggleExpand();
          });

          return container;
        },

        onRemove() {}
      })

      const expandControl = new L.Control.Expand({ position: 'topright' })
      this.map.addControl(expandControl);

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
      this.map.invalidateSize();
      this.toggleControlVisibility();

      if (grows) {
        App.MapLargerView.grow(this.element);
      }
    }

    collapseMap() {
      if (!this.element.classList.contains('expanded')) return;

      const collapse = () => {
        this.element.classList.remove('expanded');
        this.updateExpandButton(false);
        this.map.invalidateSize();
        this.toggleControlVisibility();
      };

      if (this.growsFromItsPlace()) {
        App.MapLargerView.shrink(this.element, collapse);
      } else {
        collapse();
      }
    }

    // In the redesigned frontend the map does not cover the whole screen: it grows out of
    // its place into a sheet and shrinks back into it (custom/map_larger_view.js).
    growsFromItsPlace() {
      return !!(App.MapLargerView && App.MapLargerView.handles(this.element));
    }

    updateExpandButton(expanded) {
      if (!this.expandButton) return;

      const iconClass = expanded ? 'fa-compress' : 'fa-expand';
      const label = expanded ? this.collapseLabel : this.expandLabel;

      this.expandButton.innerHTML = `<i class="fas ${iconClass}" aria-hidden="true"></i>`;
      this.expandButton.title = label;
      this.expandButton.setAttribute('aria-label', label);
    }

    addResetViewControl() {
      const instance = this;

      L.Control.ResetView = L.Control.extend({
        onAdd: function() {
          let container = document.createElement('div');
          container.className = 'control-container';

          let button = document.createElement('button');
          button.type = 'button';
          button.className = 'control-button';
          button.innerHTML = '<i class="fas fa-home"></i>';
          button.title = 'Ansicht zurücksetzen';

          container.appendChild(button);

          L.DomEvent.disableClickPropagation(container);

          container.addEventListener('click', function(e) {
            L.DomEvent.stopPropagation(e);
            instance.map.setView(instance.mapCenterLatLng, instance.zoom, { animate: true });
          });

          return container;
        },

        onRemove() {}
      });

      const resetControl = new L.Control.ResetView({ position: 'topright' });
      this.map.addControl(resetControl);
    }

    setupLayers() {
      if (this.adminFeatures && Object.keys(this.adminFeatures).length > 0) {
        this.addAdminFeaturesAsLayer();
      };

      // Create layers
      if (typeof this.layersData !== "undefined") {
        this.layersData.forEach((item) => this.createLayer(item));
      }

      // Ensure at least one base layer existance and add it to the map
      this.ensureBaseLayerExistence();
      this.baseLayers[Object.keys(this.baseLayers)[0]].addTo(this.map);

      // Add to map overlay layers that should be visible by default
      for (let key of Object.keys(this.overlayLayers)) {
        if (this.overlayLayers[key].options.show_by_default === true) {
          this.overlayLayers[key].addTo(this.map);
        }
      }

      // Set up the toggleable Masterportal pins overlay (only when pins exist)
      this.setupMasterportalPinsOverlay();

      // Add layer control if needed
      this.addLayerControl();
    }

    setupMasterportalPinsOverlay() {
      if (this.editable) return;
      if (this.masterportalPinsClusterGroup) return;

      const split = App.Map.splitMasterportalFeatures(this.features);
      if (split.masterportal.features.length === 0) return;

      this.hasMasterportalPins = true;
      this.masterportalPinsClusterGroup = L.markerClusterGroup({ removeOutsideVisibleBounds: false });
      this.masterportalPinsClusterGroup.options.show_by_default = true;
      this.masterportalPinsClusterGroup.addTo(this.map);
      this.overlayLayers[this.masterportalPinsLayerLabel] = this.masterportalPinsClusterGroup;

      if (this.layerControl) {
        this.layerControl.addOverlay(this.masterportalPinsClusterGroup, this.masterportalPinsLayerLabel);
      }
    }

    createLayer(item) {
      const zoomLimits = App.MapZoom;
      let layer;

      if (item.protocol === 'wms') {
        layer = L.tileLayer.wms(item.provider, {
          attribution: item.attribution,
          layers: item.layer_names,
          format: (item.transparent ? 'image/png' : 'image/jpeg'),
          transparent: (item.transparent),
          show_by_default: (item.show_by_default),
          opacity: (item.opacity ? item.opacity : 1),
          maxZoom: zoomLimits.MAX
        });
      } else if (item.protocol === 'geojson') {
        layer = this.createGeoJsonOverlay(item);
      } else {
        layer = App.MapTiles.guard(L.tileLayer(item.provider, {
          attribution: item.attribution,
          maxZoom: zoomLimits.MAX,
          maxNativeZoom: zoomLimits.nativeTileLimit(item.provider)
        }));
      }

      if (item.base) {
        this.baseLayers[item.name] = layer;
      } else {
        this.overlayLayers[item.name] = layer;
      }
    }

    createGeoJsonOverlay(item) {
      const group = L.layerGroup();
      group.options.show_by_default = item.show_by_default;
      group._geojsonLoaded = false;

      // Lazy-load on first display: default-on layers fetch immediately (setupLayers
      // adds them), toggled-off layers fetch only when first enabled.
      group.on("add", () => {
        if (!group._geojsonLoaded) {
          group._geojsonLoaded = true;
          this.loadGeoJsonInto(group, item);
        }
      });

      return group;
    }

    loadGeoJsonInto(group, item) {
      if (!item.data_url) return;

      fetch(item.data_url)
        .then((response) => response.json())
        .then((data) => {
          const cfg = item.config || {};
          // Overlays are non-interactive: an interactive Leaflet canvas layer blocks
          // map dragging everywhere except directly on a feature. pmIgnore keeps
          // Geoman from treating the overlay as an editable shape.
          const gj = L.geoJSON(data, {
            renderer: L.canvas({ padding: 0.5 }),
            interactive: false,
            pmIgnore: true,
            style: (feature) => this.geoJsonStyle(feature, cfg)
          });

          gj.addTo(group);

          if (cfg.choropleth && cfg.choropleth.enabled) {
            this.addChoroplethLegend(cfg);
          }
        })
        .catch((err) => console.error("Failed to load GeoJSON layer", item.name, err));
    }

    geoJsonStyle(feature, cfg) {
      const style = cfg.style || {};

      let fillColor = style.fillColor || "#3366CC";
      const fillOpacity = App.Map.numberOrDefault(style.fillOpacity, 0.3);
      const color = style.color || "#1A3C8C";
      const weight = App.Map.numberOrDefault(style.weight, 1);

      if (cfg.choropleth && cfg.choropleth.enabled) {
        fillColor = this.choroplethColor(feature.properties[cfg.choropleth.property], cfg.choropleth);
      }

      return { fillColor: fillColor, fillOpacity: fillOpacity, color: color, weight: weight };
    }

    choroplethColor(value, ch) {
      const v = parseFloat(value);
      if (isNaN(v)) return ch.no_data_color || "#cccccc";

      const breaks = ch.breaks || [];
      const colors = ch.colors || [];

      let i = 0;
      while (i < breaks.length && v >= parseFloat(breaks[i])) i++;

      return colors[i] || colors[colors.length - 1] || "#cccccc";
    }

    addChoroplethLegend(cfg) {
      const ch = cfg.choropleth || {};
      const breaks = ch.breaks || [];
      const colors = ch.colors || [];

      const legend = L.control({ position: "bottomright" });

      legend.onAdd = () => {
        const container = L.DomUtil.create("div", "leaflet-control-attribution map-choropleth-legend");
        const rows = [];

        if (ch.legend_title) {
          rows.push('<div class="map-choropleth-legend__title"><strong>' + App.MapPopup.escapeHtml(ch.legend_title) + "</strong></div>");
        }

        for (let i = 0; i < colors.length; i++) {
          let label;
          if (i === 0) {
            label = "< " + App.MapPopup.escapeHtml(breaks[0]);
          } else if (i === colors.length - 1) {
            label = "≥ " + App.MapPopup.escapeHtml(breaks[breaks.length - 1]);
          } else {
            label = App.MapPopup.escapeHtml(breaks[i - 1]) + " – " + App.MapPopup.escapeHtml(breaks[i]);
          }

          const swatch = '<span class="map-choropleth-legend__swatch" style="display:inline-block;width:14px;height:14px;margin-right:6px;background:' + App.MapPopup.escapeHtml(colors[i]) + '"></span>';
          rows.push('<div class="map-choropleth-legend__row">' + swatch + label + "</div>");
        }

        container.innerHTML = rows.join("");
        return container;
      };

      legend.addTo(this.map);
      this._geojsonLegends = this._geojsonLegends || [];
      this._geojsonLegends.push(legend);
    }

    ensureBaseLayerExistence() {
      if (Object.keys(this.baseLayers).length === 0) {
        this.baseLayers['defaultLayer'] = App.MapTiles.standardLayer();
      }
    }

    addLayerControl() {
      let layerControl = null;

      if (Object.keys(this.baseLayers).length > 1 && Object.keys(this.overlayLayers).length > 0) {
        layerControl = L.control.layers(this.baseLayers, this.overlayLayers).addTo(this.map);
      } else if (Object.keys(this.overlayLayers).length > 0) {
        layerControl = L.control.layers({}, this.overlayLayers).addTo(this.map);
      } else if (this.showAdminShape && !this.adminEditor) {
        layerControl = L.control.layers({}, {}).addTo(this.map);
      }

      this.layerControl = layerControl;
    }

    addAdminFeaturesAsLayer() {
      const adminFeaturesLayer = L.geoJSON(this.adminFeatures, {
        pmIgnore: true,
        pointToLayer: function(feature, latlng) {
          return L.marker(latlng, {
            pmIgnore: true,
            icon: App.Utils.getLeafletMarkerHTML('#008000', null, 'Verwaltungseintrag')
          });
        },
        style: (feature) => {
          if (this.newDesign) {
            return this.shapeStyle('#008000', feature.geometry && feature.geometry.type);
          }

          return { color: '#008000', weight: 2, fillOpacity: 0.2 };
        }
      }).addTo(this.map);
      this.adminFeaturesLayer = adminFeaturesLayer;
      this.overlayLayers['Verwaltungseinträge'] = adminFeaturesLayer;
      this.updateAdminFeatureTooltips(this.map.pm.globalDrawModeEnabled());
      this.map.on('pm:globaldrawmodetoggled', (e) => this.updateAdminFeatureTooltips(e.enabled));
      this.renderAdminFeaturesNote();
    }

    updateAdminFeatureTooltips(drawModeEnabled) {
      this.adminFeaturesLayer.eachLayer((layer) => {
        layer.unbindTooltip();

        if (!drawModeEnabled) {
          layer.bindTooltip('Vom System vorgegeben – nicht verschiebbar', {
            direction: 'top',
            sticky: true
          });
        }
      });
    }

    addHintAboutEditableLayersLimit() {
      const hintText = 'Sie dürfen insgesamt ' + this.editableLayersLimit + ' Pins setzen.'
      const hintControl = L.control({
        position: 'bottomleft'
      })

      hintControl.onAdd = () => {
        const container = L.DomUtil.create('div', 'feature-limit-hint');
        container.innerHTML = hintText;
        container.className += ' leaflet-control-attribution';
        container.style.color = '#ff0000';
        return container;
      };

      hintControl.addTo(this.map);
    }

    renderAdminFeaturesNote() {
      const adminShapeExplainerText = 'Alle markierten Flächen und Pins in grün sind vom System vorgegeben';
      const adminShapeExplainer = L.control({
        position: 'bottomleft'
      });

      adminShapeExplainer.onAdd = () => {
        const container = L.DomUtil.create('div', 'my-attribution');
        container.innerHTML = adminShapeExplainerText;
        container.className += ' leaflet-control-attribution';
        container.style.color = '#008000';
        return container;
      };

      adminShapeExplainer.addTo(this.map);
    }

    setupPlugins() {
      // The plugin's own waiting sign needs its stylesheet, which is not loaded: without
      // a sign of ours the button would be empty while the position is being looked up.
      var locateControl = L.control.locate({
        icon: 'fa fa-map-marker',
        iconLoading: 'fa fa-spinner fa-spin',
        strings: {
          title: 'Meine Position anzeigen'
        }
      }).addTo(this.map);

      var locateButton = locateControl.getContainer().querySelector('a');
      if (locateButton) {
        locateButton.setAttribute('aria-label', 'Meine Position anzeigen');
        locateButton.querySelector('.fa').setAttribute('aria-hidden', 'true');
      }

      const provider = this.addressSearchUrl ?
        new AddressTableProvider(this.addressSearchUrl) :
        new GeoSearch.OpenStreetMapProvider({
          params: { countrycodes: SEARCH_COUNTRY_CODES }
        });

      this.searchProvider = provider;
      if (!this.addressSearchUrl) {
        this.updateSearchViewbox(provider);
        this.map.on('moveend', () => this.updateSearchViewbox(provider));
      }

      const searchControl = new GeoSearch.GeoSearchControl({
        provider: provider,
        style: 'bar',
        showMarker: false,
        searchLabel: 'Nach Adresse suchen',
        notFoundMessage: 'Entschuldigung! Die Adresse wurde nicht gefunden.',
        clearSearchLabel: 'Suche zurücksetzen'
      });
      this.map.addControl(searchControl);

      const searchInput = this.element.querySelector('.leaflet-control-geosearch input[type="text"]');
      if (searchInput) {
        searchInput.setAttribute('title', 'Nach Adresse suchen');
        searchInput.setAttribute('aria-label', 'Nach Adresse suchen');
      }

      this.clusterGroup = L.markerClusterGroup({ removeOutsideVisibleBounds: false });

      // Leaflet.Deflate plugin
      this.deflateFeatures = L.deflate({
        minSize: 30,
        markerLayer: this.clusterGroup,
        markerOptions: (shape) => {
          var title = shape.feature.properties.feature_category_name || shape.feature.properties.title || "Kartenmarkierung";

          return {
            icon: App.Utils.getLeafletMarkerHTML(shape.feature.properties.color || this.defaultFeatureColor, shape.feature.properties.feature_icon_name, title),
          }
        }

      });

      this.deflateFeatures.addTo(this.map);
    }

    updateSearchViewbox(provider) {
      const center = this.map.getCenter();
      const latitudeDelta = SEARCH_BIAS_DEGREES;
      const longitudeDelta = latitudeDelta / Math.max(Math.cos(center.lat * Math.PI / 180), 0.1);

      provider.options.params.viewbox = [
        center.lng - longitudeDelta,
        center.lat + latitudeDelta,
        center.lng + longitudeDelta,
        center.lat - latitudeDelta
      ].map((coordinate) => coordinate.toFixed(6)).join(',');
    }

    renderFeatures() {
      if (this.features && Object.keys(this.features).length > 0) {
        this.setupMasterportalPinsOverlay();

        const split = App.Map.splitMasterportalFeatures(this.features);

        this.renderFeatureCollection(split.regular, this.clusterGroup);

        if (this.masterportalPinsClusterGroup) {
          this.renderFeatureCollection(split.masterportal, this.masterportalPinsClusterGroup);
        }
      }
      if (this.editingProjektMap) {
        this.placeCenterMarker(this.mapCenterLatLng);
      }
    }

    createMasterportalImageIcon(iconUrl) {
      if (!this.masterportalImageIcons[iconUrl]) {
        this.masterportalImageIcons[iconUrl] = L.icon({
          iconUrl: encodeURI(iconUrl),
          iconSize: [36, 36],
          iconAnchor: [18, 18]
        });
      }

      return this.masterportalImageIcons[iconUrl];
    }

    createUserImageIcon(iconUrl) {
      var imgHtml = "<img src='" + encodeURI(iconUrl) + "' alt='' referrerpolicy='no-referrer'>";
      var shape = "<svg class='map-user-pin--shape' viewBox='0 0 40 52' aria-hidden='true'>" +
        "<path d='M20 0C9 0 0 9 0 20c0 11 20 32 20 32s20-21 20-32C40 9 31 0 20 0z'/></svg>";
      var head = "<span class='map-user-pin--icon'>" + imgHtml + "</span>";

      return L.divIcon({
        className: "map-user-pin",
        html: "<span class='map-user-pin--teardrop'>" + shape + head + "</span>",
        iconSize: [46, 60],
        iconAnchor: [23, 60],
        popupAnchor: [0, -54]
      });
    }

    renderFeatureCollection(featureCollection, pointCluster) {
      if (!featureCollection || featureCollection.features.length === 0) return;
      const self = this;

      L.geoJSON(featureCollection, {
        pointToLayer: function(feature, latlng) {
          var markerTitle = feature.properties.feature_category_name || feature.properties.title || "Kartenmarkierung";
          var icon;

          if (feature.properties.feature_icon_url) {
            if (self.hasMasterportalPins && feature.properties.resource_type !== "masterportal_pin") {
              icon = self.createUserImageIcon(feature.properties.feature_icon_url);
            } else {
              icon = self.createMasterportalImageIcon(feature.properties.feature_icon_url);
            }
          } else if (feature.properties.resource_type === "masterportal_pin") {
            icon = App.Utils.getMasterportalDotMarker(feature.properties.feature_color || self.defaultFeatureColor);
          } else {
            var markerColor = feature.properties.feature_color || feature.properties.color || self.defaultFeatureColor;
            var rating = self.pinRating(feature.properties);

            icon = App.Utils.getLeafletMarkerHTML(markerColor, feature.properties.feature_icon_name, markerTitle, rating);

            if (rating) {
              var ratedMarker = L.marker(latlng, { icon: icon });

              self.rememberRatedPin(feature.properties.id, ratedMarker, function(newRating) {
                return App.Utils.getLeafletMarkerHTML(markerColor, feature.properties.feature_icon_name, markerTitle, newRating);
              });

              return ratedMarker;
            }
          }

          return L.marker(latlng, { icon: icon });
        },
        style: function (feature) {
          var color = feature.properties.feature_color || feature.properties.color || self.defaultFeatureColor;

          if (self.newDesign) {
            return self.shapeStyle(color, feature.geometry && feature.geometry.type);
          }

          return { weight: 2, color: color };
        },
        onEachFeature: function (feature, layer) {
          if (self.editable) {
            self.setupEventListenersForEditableFeature(self.map, layer)
            self.editableLayers.push(layer);

            layer.addTo(self.map);
            self.rememberMarkedAreasGeometry(layer);

            layer.on('pm:edit', function(e) {
              self.updateFeaturesInput(self.featuresInput, self.editableLayers);
              self.checkEditedLayerInsideMarkedAreas(layer);
            });
          } else {
            if (feature.geometry.type === 'Point') {
              pointCluster.addLayer(layer);
            } else {
              self.deflateFeatures.addLayer(layer);
            }

            if (self.process && App.MapPopup.excludedProcesses.indexOf(self.process) === -1) {
              layer.options.resource_type = feature.properties.resource_type || null;
              layer.options.id = feature.properties.id || null;
              layer.options.feature_color = feature.properties.feature_color || self.defaultFeatureColor;
              layer.options.feature_icon_name = feature.properties.feature_icon_name || 'circle';
              layer.options.feature_category_name = feature.properties.feature_category_name || null;
              layer.options.has_masterportal_context = self.hasMasterportalPins;

              App.MapPopupCard.onActivate(layer, self.openMarkerPopup);
            }
          }
        }
      });
    }

    // The counts of a point of interest in a phase with ratings, else null.
    pinRating(properties) {
      if (properties.resource_type !== "projekt_point_of_interest_pin" || !("rating_up" in properties)) {
        return null;
      }

      return { up: properties.rating_up, down: properties.rating_down };
    }

    // Keeps the marker of a rated pin, so that a rating in its popup can
    // redraw the badges without a reload.
    rememberRatedPin(id, marker, iconFor) {
      if (!this.ratedPins) {
        this.ratedPins = {};

        document.addEventListener("pin-rating:changed", (event) => {
          const entry = this.ratedPins[event.detail.id];

          if (entry) {
            entry.marker.setIcon(entry.iconFor({ up: event.detail.up, down: event.detail.down }));
          }
        });
      }

      this.ratedPins[id] = { marker: marker, iconFor: iconFor };
    }

    // The card of a marker (App.MapPopupCard): the server says what it shows.
    openMarkerPopup(e) {
      const layer = e.target;
      const map = this.map;
      const route = App.MapPopup.getPopupDataUrl(layer.options.resource_type, layer.options);

      if (!route || App.MapPopupCard.closeIfOpen(map, layer)) return;

      $.ajax(route, {
        type: "GET",
        dataType: "json",
        success: (data) => {
          const card = App.MapPopup.card(data);

          if (card && map.hasLayer(layer)) {
            App.MapPopupCard.open(map, layer, card, { focus: e.type === "keypress" });
          }
        }
      });
    }

    setupEditingControls() {
      if (!this.editable)  return;

      const self = this;

      // The stock German texts address the user informally ("Platziere …") and speak
      // of "Vertex", "Layer" and "Polyline".
      this.map.pm.setLang('de', {
        tooltips: {
          placeMarker: 'Marker per Klick platzieren',
          placeMarkerTouch: 'Tippen Sie auf die Karte, um den Marker zu setzen',
          firstVertex: 'Ersten Punkt per Klick setzen',
          continueLine: 'Nächsten Punkt per Klick setzen',
          finishLine: 'Zum Abschließen den letzten Punkt noch einmal anklicken',
          finishPoly: 'Zum Abschließen den ersten Punkt anklicken',
          finishRect: 'Per Klick abschließen',
          startCircle: 'Mittelpunkt per Klick setzen',
          finishCircle: 'Kreis per Klick abschließen'
        },
        actions: {
          finish: 'Fertig',
          cancel: 'Abbrechen',
          removeLastVertex: 'Letzten Punkt entfernen'
        },
        buttonTitles: {
          drawMarkerButton: 'Marker setzen',
          drawLineButton: 'Linie zeichnen',
          drawRectButton: 'Rechteck zeichnen',
          drawPolyButton: 'Fläche zeichnen',
          drawCircleButton: 'Kreis zeichnen',
          editButton: 'Form bearbeiten',
          cutButton: 'Fläche ausschneiden',
          rotateButton: 'Form drehen'
        }
      }, 'de');

      this.map.pm.Toolbar.setBlockPosition('custom', 'topright');
      this.map.pm.Toolbar.setBlockPosition('draw', 'topright');
      this.map.pm.Toolbar.setBlockPosition('edit', 'topright');

      // Ads geoman controls to the map, changing some defaults
      this.map.pm.addControls({
        drawCircleMarker: false,
        drawText: false,
        removalMode: false,
        drawPolyline: this.enableShapes,
        drawRectangle: this.enableShapes,
        drawPolygon: this.enableShapes,
        drawCircle: this.enableShapes,
        editMode: this.enableShapes,
        dragMode: false,
        cutPolygon: this.enableShapes,
        rotateMode: this.enableShapes
      })

      // Marker drawing is switched on from the start, so its "Abbrechen" action
      // would be on screen before anything has been started. Esc, the button
      // itself and the selection mode still leave the drawing mode.
      this.map.pm.Toolbar.changeActionsOfControl('drawMarker', []);

      this.setupKeyboardPlacing();
      this.map.pm.enableDraw('Marker');

      if (this.editingProjektMap) {
        this.map.pm.Toolbar.createCustomControl({
          name: 'centerMarker',
          className: 'control-icon circle leaflet-pm-icon-circle-marker',
          title: 'Zentrum markieren',
          block: 'custom',
          toggle: true,
          onClick: () => {
            const isToggled = !this.map.pm.Toolbar.buttons.centerMarker.toggled();

            if (isToggled) {
              this.map.on('click', function(e) {
                self.placeCenterMarker(e.latlng);
              });
            } else {
              this.map.off('click');
            }
          }
        })
      }

      this.map.pm.Toolbar.createCustomControl({
        name: 'customDragMode',
        className: 'control-icon leaflet-pm-icon-custom-drag',
        block: 'edit',
        title: 'Auswahlmodus',
        disableGlobalEditMode: true
      });

      this.map.pm.Toolbar.createCustomControl({
        name: 'clearMap',
        className: 'control-icon leaflet-pm-icon-delete',
        title: 'Karte zurücksetzen',
        block: 'edit',
        onClick: () => {
          self.editableLayers.forEach(function(layer) {
            self.map.removeLayer(layer);
          });

          self.editableLayers = [];
          self.featuresInput.value = JSON.stringify({});
        }
      });

      this.rearrangeEditingControls();
      this.labelEditingControls();

      // On the redesigned pages every control stands in one column at the right edge
      // and the tools fold into a knob per group (custom/map_tool_column.js).
      if (App.MapToolColumn && App.MapToolColumn.applies(this)) {
        this.toolColumn = App.MapToolColumn.setup(this);
      }

      App.Map.setupEventListenersForMarkerStyleChanges(this);
      this.setupEventListenersForNewFeatures();
    }

    rearrangeEditingControls() {
      const editToolbar = this.element.querySelector('.leaflet-pm-toolbar.leaflet-pm-edit')
      if ( !editToolbar ) return;

      const customDragButtonContainer = editToolbar.querySelector('.leaflet-pm-icon-custom-drag').closest('.button-container');
      if ( !customDragButtonContainer ) return;

      editToolbar.insertBefore(customDragButtonContainer, editToolbar.firstChild);
    }

    // The toolbar buttons are icon-only links; their name sits on the wrapping
    // element, where neither screen readers nor keyboard users get it.
    labelEditingControls() {
      this.element.querySelectorAll('.leaflet-pm-toolbar .button-container').forEach(function(container) {
        const button = container.querySelector('.leaflet-buttons-control-button');
        const title = container.getAttribute('title');

        if (button && title) {
          button.setAttribute('title', title);
          button.setAttribute('aria-label', title);
        }
      });
    }

    setupAddressInput() {
      if (!this.editable || !this.addressInput || !this.searchProvider) return;

      const self = this;
      const input = this.addressInput;
      const list = this.addressSuggestions;
      let lastQuery = null;
      let active = -1;
      let results = [];

      if (list) {
        this.searchProvider.options.params.addressdetails = 1;
      }

      const placeAt = function(result) {
        const zoom = Math.max(self.map.getZoom(), ADDRESS_MARKER_MIN_ZOOM);

        self.map.setView([result.y, result.x], zoom, { animate: false });
        self.setMarkerTo(result.y, result.x, false);
      };

      const close = function() {
        if (!list) return;

        list.hidden = true;
        list.innerHTML = "";
        input.setAttribute('aria-expanded', 'false');
        input.removeAttribute('aria-activedescendant');
        active = -1;
      };

      const highlight = function(index) {
        const items = list.querySelectorAll('li');

        active = index;
        items.forEach(function(item, position) {
          item.classList.toggle('-active', position === index);
          item.setAttribute('aria-selected', position === index ? 'true' : 'false');
        });

        if (items[index]) {
          input.setAttribute('aria-activedescendant', items[index].id);
        }
      };

      const choose = function(index) {
        const result = results[index];
        if (!result) return;

        input.value = self.shortAddress(result).main;
        lastQuery = input.value.trim();
        placeAt(result);
        close();
        input.dispatchEvent(new Event('input', { bubbles: true }));
      };

      const offer = function(found) {
        results = [];
        const seen = {};

        found.forEach(function(result) {
          const label = self.shortAddress(result);
          const key = label.main + "|" + label.detail;

          if (!seen[key]) {
            seen[key] = true;
            results.push(result);
          }
        });

        if (results.length < 2) {
          close();
          return;
        }

        list.innerHTML = "";
        results.forEach(function(result, index) {
          const label = self.shortAddress(result);
          const item = document.createElement('li');
          const detail = document.createElement('small');

          item.id = list.id + '-' + index;
          item.setAttribute('role', 'option');
          item.setAttribute('aria-selected', 'false');
          item.textContent = label.main;
          detail.textContent = label.detail;
          if (label.detail) item.appendChild(detail);

          item.addEventListener('mousedown', function(event) {
            event.preventDefault();
            choose(index);
          });

          list.appendChild(item);
        });

        list.hidden = false;
        input.setAttribute('aria-expanded', 'true');
      };

      const search = function() {
        const query = input.value.trim();

        if (query === lastQuery) return;

        lastQuery = query;
        self.setAddressMessage("");
        close();
        if (!query) return;

        self.searchProvider.search({ query: query }).then(function(found) {
          if (input.value.trim() !== query) return;

          if (!found.length) {
            self.setAddressMessage(input.dataset.addressNotFoundText);
            return;
          }

          placeAt(found[0]);
          if (list) offer(found);
        }, function() {
          self.setAddressMessage(input.dataset.addressNotFoundText);
        });
      };

      input.addEventListener('change', search);

      if (!list) return;

      input.addEventListener('keydown', function(event) {
        const open = !list.hidden;

        if (event.key === 'Enter') {
          event.preventDefault();

          if (open && active >= 0) {
            choose(active);
          } else {
            search();
          }
        } else if (event.key === 'ArrowDown' && open) {
          event.preventDefault();
          highlight(Math.min(active + 1, results.length - 1));
        } else if (event.key === 'ArrowUp' && open) {
          event.preventDefault();
          highlight(Math.max(active - 1, 0));
        } else if (event.key === 'Escape' && open) {
          event.preventDefault();
          close();
        }
      });

      input.addEventListener('input', function() {
        if (input.value.trim() !== lastQuery) close();
      });

      document.addEventListener('click', function(event) {
        if (!list.hidden && event.target !== input && !list.contains(event.target)) close();
      });
    }

    // A short name for a match: street and number with postcode and town, the
    // district and state as a second line. Falls back to the full label.
    shortAddress(result) {
      const address = (result.raw && result.raw.address) || {};
      const street = [address.road || address.pedestrian || address.footway || address.square, address.house_number]
        .filter(Boolean).join(' ');
      const town = [address.postcode, address.city || address.town || address.village || address.municipality]
        .filter(Boolean).join(' ');
      const name = result.raw && result.raw.name && result.raw.name !== address.road ? result.raw.name : '';
      const main = [name || street, town].filter(Boolean).join(', ');
      const detail = [name ? street : '', address.suburb || address.city_district, address.state]
        .filter(Boolean).join(' · ');

      return { main: main || result.label, detail: main ? detail : '' };
    }

    setAddressMessage(text) {
      const message = this.addressStatus && this.addressStatus.querySelector(".form-error");
      if (!message) return;

      message.textContent = text || "";
      message.classList.toggle("is-visible", !!text);
    }

    placeCenterMarker(centerLatLng) {
      if (this.centerMarker) {
        this.map.removeLayer(this.centerMarker);
      }

      const centerMarker = L.marker(centerLatLng, {
        draggable: true,
        icon: App.Utils.getLeafletMarkerHTML()
      })

      this.centerMarker = centerMarker;
      this.map.addLayer(centerMarker);
      this.latitudeInput.value = centerMarker.getLatLng().lat.toFixed(6);
      this.longitudeInput.value = centerMarker.getLatLng().lng.toFixed(6);
    }

    setupEventListenersForEditableFeature(map, layer) {
      layer.on('click', function() {
        if (!map.pm.globalDrawModeEnabled() && !map.pm.globalDragModeEnabled() && !layer.pm.enabled()) {
          layer.pm.enable({ allowSelfIntersection: false });
        }
      });

      map.on('click', function(e) {
        const isMarker = layer instanceof L.Marker;

        if (!isMarker && layer.pm.enabled() && !layer.getBounds().contains(e.latlng)) {
          layer.pm.disable();
        }
      });

      layer.on("pm:drawstart", function() { layer.pm.disable() });
      layer.on("pm:dragenable", function() { layer.pm.disable() });
    }

    setupEventListenersForUpdatingFormInputs() {
      if (!this.editable) return;

      const self = this;

      this.map.on('move', function() {
        if (!self.editingProjektMap) {
          self.latitudeInput.value = self.map.getCenter().lat.toFixed(6);
          self.longitudeInput.value = self.map.getCenter().lng.toFixed(6);
          self.zoomInput.value = self.map.getZoom();
        }
      });

      this.map.on('zoomend', function() {
        self.zoomInput.value = self.map.getZoom();
      });

      this.map.on('pm:create', function(e) {
        const layer = e.layer;
        let replacedLayer = null;

        if (!self.adminEditor && self.editableLayers.length >= self.editableLayersLimit) {
          replacedLayer = self.editableLayers.pop();
          self.map.removeLayer(replacedLayer);
        }

        self.editableLayers.push(layer);

        layer.on('pm:edit', function(e) {
          self.updateFeaturesInput(self.featuresInput, self.editableLayers);
          self.checkEditedLayerInsideMarkedAreas(layer);
        });

        self.updateFeaturesInput(self.featuresInput, self.editableLayers);
        self.zoomInput.value = self.map.getZoom();
        self.checkLayerInsideMarkedAreas(layer, replacedLayer);
      });

      this.map.on('pm:dragend', function(e) {
        if (!self.editingProjektMap) {
          self.latitudeInput.value = self.map.getCenter().lat.toFixed(6);
          self.longitudeInput.value = self.map.getCenter().lng.toFixed(6);
          self.zoomInput.value = self.map.getZoom();
        }
      });
    }

    updateFeaturesInput(featuresInput, editableLayers) {
      L.Layer.include({
        toGeoJSONWithOptions: function() {
          const layer = this;
          const allowedOptions = ['feature_color', 'feature_icon_name', 'feature_category_name'];
          const geojson = this.toGeoJSON();
          geojson.properties = geojson.properties || {};

          allowedOptions.forEach( function(option) {
            if ( option in layer.options ) {
              geojson.properties[option] = layer.options[option];
            }
          })
          return geojson;
        }
      })

      const featuresData = editableLayers.map(function(layer) {
        if ( layer.options.shape == 'Circle' ) {
          return L.PM.Utils.circleToPolygon(layer, 60).toGeoJSONWithOptions();
        } else {
          return layer.toGeoJSONWithOptions();
        }
      })

      var featureCollection = {
        type: 'FeatureCollection',
        features: featuresData
      };

      featuresInput.value = JSON.stringify(featureCollection);
    }

    checkEditedLayerInsideMarkedAreas(layer) {
      if (!this.map.hasLayer(layer)) return;

      this.checkLayerInsideMarkedAreas(layer);
    }

    checkLayerInsideMarkedAreas(layer, replacedLayer) {
      if (!this.markedAreasCheckUrl) return;

      const self = this;
      const geometry = this.captureLayerGeometry(layer);
      const checkId = (layer._markedAreasCheckId || 0) + 1;

      layer._markedAreasCheckId = checkId;

      if (replacedLayer) {
        layer._markedAreasReplacedLayer = replacedLayer;
      }

      this.setMarkedAreasMessage("");

      this.requestMarkedAreasCheck(layer).then(function(inside) {
        if (layer._markedAreasCheckId !== checkId) return;
        if (self.editableLayers.indexOf(layer) === -1) return;

        if (inside) {
          layer._markedAreasAcceptedGeometry = geometry;
          delete layer._markedAreasReplacedLayer;
          self.setMarkedAreasMessage("");
        } else {
          self.rejectMarkedAreasLayer(layer);
          self.updateFeaturesInput(self.featuresInput, self.editableLayers);
          self.setMarkedAreasMessage(self.markedAreasOutsideText);
        }
      }, function() {});
    }

    requestMarkedAreasCheck(layer) {
      const token = document.querySelector("meta[name=csrf-token]");
      const geometryLayer = layer.options.shape == 'Circle' ? L.PM.Utils.circleToPolygon(layer, 60) : layer;
      const featureCollection = {
        type: 'FeatureCollection',
        features: [geometryLayer.toGeoJSON()]
      };

      return fetch(this.markedAreasCheckUrl, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          "Accept": "application/json",
          "X-CSRF-Token": token ? token.getAttribute("content") : ""
        },
        body: JSON.stringify({ features: JSON.stringify(featureCollection) })
      }).then(function(response) {
        if (!response.ok) throw new Error(response.statusText);

        return response.json();
      }).then(function(body) {
        return body.inside !== false;
      });
    }

    rejectMarkedAreasLayer(layer) {
      if (layer._markedAreasAcceptedGeometry) {
        this.restoreLayerGeometry(layer, layer._markedAreasAcceptedGeometry);
        return;
      }

      const index = this.editableLayers.indexOf(layer);
      const replacedLayer = layer._markedAreasReplacedLayer;

      this.map.removeLayer(layer);

      if (replacedLayer && replacedLayer._markedAreasAcceptedGeometry) {
        this.restoreLayerGeometry(replacedLayer, replacedLayer._markedAreasAcceptedGeometry);
        replacedLayer.addTo(this.map);
        this.editableLayers.splice(index, 1, replacedLayer);
      } else {
        this.editableLayers.splice(index, 1);
      }
    }

    rememberMarkedAreasGeometry(layer) {
      if (!this.markedAreasCheckUrl) return;

      layer._markedAreasAcceptedGeometry = this.captureLayerGeometry(layer);
    }

    captureLayerGeometry(layer) {
      const geometry = {};

      if (layer instanceof L.Circle) {
        geometry.latlng = layer.getLatLng().clone();
        geometry.radius = layer.getRadius();
      } else if (layer instanceof L.Marker) {
        geometry.latlng = layer.getLatLng().clone();
      } else {
        geometry.latlngs = this.cloneLatLngs(layer.getLatLngs());
      }

      if (layer.pm && typeof layer.pm.getAngle === "function") {
        geometry.angle = layer.pm.getAngle();
      }

      return geometry;
    }

    restoreLayerGeometry(layer, geometry) {
      const editing = layer.pm.enabled();
      const rotating = typeof layer.pm.rotateEnabled === "function" && layer.pm.rotateEnabled();

      if (editing) layer.pm.disable();
      if (rotating) layer.pm.disableRotate();

      if (layer instanceof L.Circle) {
        layer.setLatLng(geometry.latlng.clone());
        layer.setRadius(geometry.radius);
      } else if (layer instanceof L.Marker) {
        layer.setLatLng(geometry.latlng.clone());
      } else {
        layer.setLatLngs(this.cloneLatLngs(geometry.latlngs));
      }

      if (typeof geometry.angle === "number") {
        layer.pm.setInitAngle(geometry.angle);
      }

      if (rotating) layer.pm.enableRotate();
      if (editing) layer.pm.enable();
    }

    cloneLatLngs(latlngs) {
      if (Array.isArray(latlngs)) {
        return latlngs.map((latlng) => this.cloneLatLngs(latlng));
      }

      return latlngs.clone();
    }

    setMarkedAreasMessage(text) {
      const message = this.markedAreasStatus && this.markedAreasStatus.querySelector(".form-error");
      if (!message) return;

      message.textContent = text || "";
      message.classList.toggle("is-visible", !!text);
    }

    toggleControlVisibility() {
      const layerControl = this.element.querySelector('.leaflet-control-layers');
      const locateControl = this.element.querySelector('.leaflet-control-locate');
      const geoSearchControl = this.element.querySelector('.leaflet-control-container > .leaflet-control-geosearch.leaflet-geosearch-bar');

      const narrow = this.element.offsetWidth < 700;

      // The column of a map to draw on keeps "Meine Position" on a narrow map and
      // folds the address search into a knob there.
      const controls = this.toolColumn ? [layerControl] : [layerControl, locateControl, geoSearchControl];

      controls.forEach(control => {
        if (control) control.style.display = narrow ? 'none' : '';
      });

      if (this.toolColumn) this.toolColumn.fit(narrow);
    }

    setupEventListenersForUpdatingMapCenter() {
      if (!this.editable) return;

      const selectElement = document.querySelector('.js-update-map-center');
      if ( !selectElement ) return;

      selectElement.addEventListener('change', (event) => {
        const selectedOption = event.target.selectedOptions[0];
        const latitude = selectedOption.dataset.latitude || event.target.dataset.defaultLatitude || this.mapCenterLatitude;
        const longitude = selectedOption.dataset.longitude || event.target.dataset.defaultLongitude || this.mapCenterLongitude;

        if (latitude && longitude) {
          const newCenter = new L.LatLng(latitude, longitude);
          this.map.setView(newCenter, this.map.getZoom());
        }
      });
    }
  }

  window.App.LeafletMapController = LeafletMapController;
}).call(this);
