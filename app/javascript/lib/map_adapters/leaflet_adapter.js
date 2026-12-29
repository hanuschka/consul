import BaseAdapter from "./base_adapter"
import { loadLeaflet } from "../map_vendor_assets"
import { getBrandColor, MapPopup, numberOrDefault } from "./map_utils"
import AddressTableProvider from "./address_table_provider"

// The stock German texts of the drawing tools address the user informally ("Platziere …")
// and speak of "Vertex", "Layer" and "Polyline". The same words as on the pages of the
// citizens (app/assets/javascripts/maps/leaflet.js).
const DRAWING_TEXTS = {
  tooltips: {
    placeMarker: "Marker per Klick platzieren",
    firstVertex: "Ersten Punkt per Klick setzen",
    continueLine: "Nächsten Punkt per Klick setzen",
    finishLine: "Zum Abschließen den letzten Punkt noch einmal anklicken",
    finishPoly: "Zum Abschließen den ersten Punkt anklicken",
    finishRect: "Per Klick abschließen",
    startCircle: "Mittelpunkt per Klick setzen",
    finishCircle: "Kreis per Klick abschließen"
  },
  actions: {
    finish: "Fertig",
    cancel: "Abbrechen",
    removeLastVertex: "Letzten Punkt entfernen"
  },
  buttonTitles: {
    drawMarkerButton: "Marker setzen",
    drawLineButton: "Linie zeichnen",
    drawRectButton: "Rechteck zeichnen",
    drawPolyButton: "Fläche zeichnen",
    drawCircleButton: "Kreis zeichnen",
    editButton: "Form bearbeiten",
    cutButton: "Fläche ausschneiden",
    rotateButton: "Form drehen"
  }
}

const EXPAND_LABEL = "Karte vergrößern"
const COLLAPSE_LABEL = "Karte verkleinern"
const RESET_VIEW_LABEL = "Ansicht zurücksetzen"
const LOCATE_LABEL = "Meine Position anzeigen"
const SET_CENTER_LABEL = "Kartenmitte per Klick setzen"

/**
 * Leaflet Map Adapter
 *
 * Implements the BaseAdapter interface for Leaflet maps.
 * Scripts are loaded asynchronously on first use.
 *
 * The knobs have the markup of the maps of the citizens (app/assets/javascripts/maps/leaflet.js),
 * so that the same scripts (adm_map_controls.js) and the same look (adm_map_controls.scss)
 * serve both.
 */
export default class LeafletAdapter extends BaseAdapter {
  static searchCountryCodes = "de"
  static searchBiasDegrees = 0.3

  // ===========================================================================
  // 1. INITIALIZATION & CONFIGURATION
  // ===========================================================================

  initialize(container, options) {
    this.container = container
    this.options = options
    this.adminEditor = options.adminEditor || false
    this.masterportalEnabled = options.masterportalEnabled || false
    this.masterportalDefaultIconUrl = options.masterportalDefaultIconUrl || null
    this.defaultFeatureColor = this.getDefaultFeatureColor(this.adminEditor)
    this.featuresLimit = options.featuresLimit || 1
    this.editing = false
    this.toolColumn = null
    this.clusterGroup = null
    this.deflateFeatures = null
    this._geojsonLegends = []

    return this.loadScripts().then(() => {
      this.createMap(container, options)
      this.setupExpandControl()
      this.addResetViewControl()
      this.setupPlugins()
      this.configureGeoman()
      this.observeContainerResize()
    })
  }

  destroy() {
    this.stopObservingContainerResize()
    this.releaseControls()

    if (this._geojsonLegends) {
      this._geojsonLegends.forEach(legend => legend.remove())
      this._geojsonLegends = []
    }
    if (this.map) {
      this.map.off()
      this.map.remove()
      this.map = null
    }
    this.editableLayers = []
    this.baseLayers = {}
    this.overlayLayers = {}
  }

  /**
   * Load Leaflet and all plugins asynchronously
   */
  loadScripts() {
    return loadLeaflet()
  }

  // ===========================================================================
  // 2. MAP CREATION & CONTROLS
  // ===========================================================================

  createMap(container, options) {
    const L = window.L
    const center = [options.latitude, options.longitude]

    this.initialCenter = center
    this.initialZoom = options.zoom

    // The wheel and the fingers as on every map (custom/map_gestures.js).
    const gestures = window.App?.MapGestures

    this.map = L.map(container, {
      gestureHandling: options.gestureHandling !== false,
      ...(gestures ? { gestureHandlingOptions: gestures.leaflet() } : {}),
      maxZoom: window.App.MapZoom.MAX,
      zoomControl: false
    }).setView(center, options.zoom)

    L.control.zoom({
      zoomInTitle: "Hineinzoomen",
      zoomOutTitle: "Herauszoomen"
    }).addTo(this.map)
  }

  setupExpandControl() {
    const L = window.L
    const instance = this

    const ExpandControl = L.Control.extend({
      options: { position: "topright" },

      onAdd() {
        const container = L.DomUtil.create("div", "control-container")
        const button = L.DomUtil.create("button", "control-button js-map-expand-toggle", container)
        button.type = "button"

        instance.expandButton = button
        instance.updateExpandButton(false)

        L.DomEvent.disableClickPropagation(container)
        L.DomEvent.on(button, "click", () => instance.toggleExpand())

        return container
      }
    })

    new ExpandControl().addTo(this.map)

    // Esc leaves the larger view.
    this._collapseOnEscape = (event) => {
      if (event.key === "Escape" && this.container.classList.contains("expanded")) {
        this.toggleExpand()
      }
    }
    document.addEventListener("keydown", this._collapseOnEscape)
  }

  toggleExpand() {
    const expanded = this.container.classList.toggle("expanded")

    this.updateExpandButton(expanded)
    this.map.invalidateSize()
    this.toggleControlVisibility()
  }

  updateExpandButton(expanded) {
    const label = expanded ? COLLAPSE_LABEL : EXPAND_LABEL
    const sign = expanded ? "fa-compress" : "fa-expand"

    this.expandButton.innerHTML = `<i class="fas ${sign}" aria-hidden="true"></i>`
    this.expandButton.title = label
    this.expandButton.setAttribute("aria-label", label)
  }

  addResetViewControl() {
    const L = window.L
    const instance = this

    const ResetViewControl = L.Control.extend({
      options: { position: "topright" },

      onAdd() {
        const container = L.DomUtil.create("div", "control-container")
        const button = L.DomUtil.create("button", "control-button leaflet-control-reset-view", container)
        button.type = "button"
        button.innerHTML = '<i class="fas fa-home" aria-hidden="true"></i>'
        button.title = RESET_VIEW_LABEL
        button.setAttribute("aria-label", RESET_VIEW_LABEL)

        L.DomEvent.disableClickPropagation(container)
        L.DomEvent.on(button, "click", () => {
          instance.map.setView(instance.initialCenter, instance.initialZoom, { animate: true })
        })

        return container
      }
    })

    new ResetViewControl().addTo(this.map)
  }

  toggleControlVisibility() {
    const layers = this.container.querySelector(".leaflet-control-layers")
    const locate = this.container.querySelector(".leaflet-control-locate")
    const search = this.container.querySelector(".leaflet-control-container > .leaflet-control-geosearch")

    const narrow = this.container.offsetWidth < 700

    // The column of a map to draw on keeps "Meine Position" on a narrow map and folds
    // the address search into a knob there.
    const controls = this.toolColumn ? [layers] : [layers, locate, search]

    controls.forEach(control => {
      if (control) control.style.display = narrow ? "none" : ""
    })

    if (this.toolColumn) this.toolColumn.fit(narrow)
  }

  // The knobs of the redesigned pages (adm_map_controls.js): on a map to draw on every
  // control stands in one column and the tools fold into a knob per group, the credits
  // fold into a knob, and the knobs are named by hint cards. Called once every control
  // is on the map.
  arrangeControls() {
    const look = window.App || {}
    const controller = { element: this.container, map: this.map, editable: this.editing }

    if (look.MapToolColumn && look.MapToolColumn.applies(controller)) {
      this.toolColumn = look.MapToolColumn.setup(controller)
      this.placeSetCenterControl()
    } else if (look.MapToolColumn) {
      // A map to look at: the same column, without the tools.
      look.MapToolColumn.arrangeView(controller)
    }

    this.toggleControlVisibility()
    this.watchContainerWidth()

    if (look.MapCredit && look.MapCredit.applies(controller)) {
      controller.credit = look.MapCredit.setup(controller)
    }

    if (look.MapHints && look.MapHints.applies(controller)) {
      look.MapHints.setup(controller)
    }
  }

  // A map in a tab or a folded section is set up before it has a width.
  watchContainerWidth() {
    if (typeof ResizeObserver === "undefined" || this._widthObserver) return

    this._widthObserver = new ResizeObserver(() => {
      if (this.map && this.container.offsetWidth > 0) this.toggleControlVisibility()
    })
    this._widthObserver.observe(this.container)
  }

  // The element of the map stays in the page when the map library is changed: nothing
  // of the knobs stays behind on it.
  releaseControls() {
    if (this._collapseOnEscape) {
      document.removeEventListener("keydown", this._collapseOnEscape)
      this._collapseOnEscape = null
    }

    if (this._widthObserver) {
      this._widthObserver.disconnect()
      this._widthObserver = null
    }

    if (this.toolColumn) {
      this.toolColumn.release()
      this.toolColumn = null
    }

    if (!this.container) return

    this.container.classList.remove(
      "expanded", "dt-map-one-column", "dt-map-narrow", "dt-map-search-open", "dt-map-drawing"
    )
    this.container.querySelectorAll(":scope > .dt-map-hint").forEach(card => card.remove())
  }

  // ===========================================================================
  // 3. LAYER MANAGEMENT
  // ===========================================================================

  setupLayers(layers) {
    const L = window.L

    if (layers && layers.length > 0) {
      layers.forEach(item => this.createLayer(item))
    }

    this.ensureBaseLayerExists()
    this.baseLayers[Object.keys(this.baseLayers)[0]].addTo(this.map)

    // Add overlay layers that should be visible by default
    Object.keys(this.overlayLayers).forEach(key => {
      if (this.overlayLayers[key].options.show_by_default) {
        this.overlayLayers[key].addTo(this.map)
      }
    })

    this.addLayerControl()
  }

  createLayer(item) {
    const L = window.L
    const zoomLimits = window.App.MapZoom
    let layer

    if (item.protocol === "wms") {
      layer = L.tileLayer.wms(item.provider, {
        attribution: item.attribution,
        layers: item.layer_names,
        format: item.transparent ? "image/png" : "image/jpeg",
        transparent: item.transparent,
        show_by_default: item.show_by_default,
        opacity: item.opacity || 1,
        maxZoom: zoomLimits.MAX
      })
    } else if (item.protocol === "geojson") {
      layer = this.createGeoJsonOverlay(item)
    } else {
      layer = window.App.MapTiles.guard(L.tileLayer(item.provider, {
        attribution: item.attribution,
        maxZoom: zoomLimits.MAX,
        maxNativeZoom: zoomLimits.nativeTileLimit(item.provider)
      }))
    }

    if (item.base) {
      this.baseLayers[item.name] = layer
    } else {
      this.overlayLayers[item.name] = layer
    }
  }

  // Build a lazy-loading GeoJSON overlay. The layer group fetches and renders
  // its data the first time it is added to the map (either by default or via
  // the layer control). Returns the group so createLayer can register it as an
  // overlay (geojson layers are never base layers).
  createGeoJsonOverlay(item) {
    const L = window.L
    const group = L.layerGroup()

    group.options.show_by_default = item.show_by_default
    group._geojsonLoaded = false
    group._mapLayerItem = item

    group.on("add", () => {
      if (!group._geojsonLoaded) {
        group._geojsonLoaded = true
        this.loadGeoJsonInto(group, item)
      }
    })

    return group
  }

  loadGeoJsonInto(group, item) {
    fetch(item.data_url)
      .then(response => response.json())
      .then(data => {
        const L = window.L
        const cfg = item.config || {}

        // Overlays are non-interactive: an interactive Leaflet canvas layer blocks
        // map dragging everywhere except directly on a feature. pmIgnore keeps
        // Geoman from treating the overlay as an editable shape.
        const gj = L.geoJSON(data, {
          renderer: L.canvas({ padding: 0.5 }),
          interactive: false,
          pmIgnore: true,
          style: (feature) => this.geoJsonStyle(feature, cfg)
        })

        gj.addTo(group)

        if (cfg.choropleth && cfg.choropleth.enabled) {
          this.addChoroplethLegend(cfg)
        }
      })
      .catch(err => console.error("Failed to load GeoJSON layer", item.name, err))
  }

  geoJsonStyle(feature, cfg) {
    const style = cfg.style || {}

    let fillColor = style.fillColor || "#3366CC"
    const fillOpacity = numberOrDefault(style.fillOpacity, 0.3)
    const color = style.color || "#1A3C8C"
    const weight = numberOrDefault(style.weight, 1)

    if (cfg.choropleth && cfg.choropleth.enabled) {
      fillColor = this.choroplethColor(feature.properties[cfg.choropleth.property], cfg.choropleth)
    }

    return { fillColor, fillOpacity, color, weight }
  }

  choroplethColor(value, ch) {
    const v = parseFloat(value)
    if (isNaN(v)) return ch.no_data_color || "#cccccc"

    const breaks = ch.breaks || []
    const colors = ch.colors || []

    let i = 0
    while (i < breaks.length && v >= parseFloat(breaks[i])) i++

    return colors[i] || colors[colors.length - 1] || "#cccccc"
  }

  addChoroplethLegend(cfg) {
    const L = window.L
    const ch = cfg.choropleth || {}
    const breaks = ch.breaks || []
    const colors = ch.colors || []

    const legend = L.control({ position: "bottomright" })

    legend.onAdd = () => {
      const container = L.DomUtil.create("div", "leaflet-control-attribution map-choropleth-legend")
      const rows = []

      if (ch.legend_title) {
        rows.push(`<div class="map-choropleth-legend__title"><strong>${MapPopup.escapeHtml(ch.legend_title)}</strong></div>`)
      }

      for (let i = 0; i < colors.length; i++) {
        let label
        if (i === 0) {
          label = `< ${MapPopup.escapeHtml(breaks[0])}`
        } else if (i === colors.length - 1) {
          label = `≥ ${MapPopup.escapeHtml(breaks[breaks.length - 1])}`
        } else {
          label = `${MapPopup.escapeHtml(breaks[i - 1])} – ${MapPopup.escapeHtml(breaks[i])}`
        }

        const swatch = `<span class="map-choropleth-legend__swatch" style="display:inline-block;width:14px;height:14px;margin-right:6px;background:${MapPopup.escapeHtml(colors[i])}"></span>`
        rows.push(`<div class="map-choropleth-legend__row">${swatch}${label}</div>`)
      }

      container.innerHTML = rows.join("")
      return container
    }

    legend.addTo(this.map)
    this._geojsonLegends.push(legend)
  }

  ensureBaseLayerExists() {
    if (Object.keys(this.baseLayers).length === 0) {
      this.baseLayers["OpenStreetMap"] = window.App.MapTiles.standardLayer()
    }
  }

  addLayerControl() {
    const L = window.L
    const hasMultipleBaseLayers = Object.keys(this.baseLayers).length > 1
    const hasOverlayLayers = Object.keys(this.overlayLayers).length > 0

    if (hasMultipleBaseLayers && hasOverlayLayers) {
      L.control.layers(this.baseLayers, this.overlayLayers).addTo(this.map)
    } else if (hasOverlayLayers) {
      L.control.layers({}, this.overlayLayers).addTo(this.map)
    }
  }

  // ===========================================================================
  // 4. PLUGINS & ADDITIONAL CONTROLS
  // ===========================================================================

  setupPlugins() {
    this.addLocateControl()
    this.addSearchControl()
    this.setupClustering()
  }

  addLocateControl() {
    const L = window.L

    // The plugin's own waiting sign needs its stylesheet, which is not loaded: without
    // a sign of ours the button would be empty while the position is being looked up.
    const control = L.control.locate({
      icon: "fa fa-map-marker",
      iconLoading: "fa fa-spinner fa-spin",
      strings: { title: LOCATE_LABEL }
    }).addTo(this.map)

    const link = control.getContainer().querySelector("a")
    if (link) {
      link.setAttribute("aria-label", LOCATE_LABEL)
      link.querySelector(".fa")?.setAttribute("aria-hidden", "true")
    }
  }

  addSearchControl() {
    const L = window.L
    const GeoSearch = window.GeoSearch

    const addressSearchUrl = this.options.addressSearchUrl
    const provider = addressSearchUrl
      ? new AddressTableProvider(addressSearchUrl)
      : new GeoSearch.OpenStreetMapProvider({
        params: { countrycodes: LeafletAdapter.searchCountryCodes }
      })

    if (!addressSearchUrl) {
      this.updateSearchViewbox(provider)
      this.map.on("moveend", () => this.updateSearchViewbox(provider))
    }

    const searchControl = new GeoSearch.GeoSearchControl({
      provider: provider,
      style: "bar",
      showMarker: false,
      searchLabel: "Nach Adresse suchen",
      notFoundMessage: "Entschuldigung! Die Adresse wurde nicht gefunden.",
      clearSearchLabel: "Suche zurücksetzen"
    })
    this.map.addControl(searchControl)

    const searchInput = this.container.querySelector('.leaflet-control-geosearch input[type="text"]')
    if (searchInput) {
      searchInput.setAttribute("title", "Nach Adresse suchen")
      searchInput.setAttribute("aria-label", "Nach Adresse suchen")
    }
  }

  updateSearchViewbox(provider) {
    const center = this.map.getCenter()
    const latitudeDelta = LeafletAdapter.searchBiasDegrees
    const longitudeDelta = latitudeDelta / Math.max(Math.cos(center.lat * Math.PI / 180), 0.1)

    provider.options.params.viewbox = [
      center.lng - longitudeDelta,
      center.lat + latitudeDelta,
      center.lng + longitudeDelta,
      center.lat - latitudeDelta
    ].map((coordinate) => coordinate.toFixed(6)).join(",")
  }

  setupClustering() {
    const L = window.L

    this.clusterGroup = L.markerClusterGroup({ removeOutsideVisibleBounds: false })
    this.clusterGroup.addTo(this.map)

    // L.deflate may not be available if the plugin failed to load
    if (typeof L.deflate === "function") {
      this.deflateFeatures = L.deflate({
        minSize: 30,
        markerLayer: this.clusterGroup,
        markerOptions: (shape) => ({
          icon: this.createMarkerIcon(
            shape.feature?.properties?.color || this.defaultFeatureColor,
            shape.feature?.properties?.feature_icon_name,
            null,
            shape.feature
          )
        })
      })
      this.deflateFeatures.addTo(this.map)
    }
  }

  // ===========================================================================
  // 5. FEATURE RENDERING
  // ===========================================================================

  addFeatures(features, options = {}) {
    if (!features || Object.keys(features).length === 0) return

    const L = window.L
    const editable = options.editable === true
    const instance = this

    L.geoJSON(features, {
      pointToLayer(feature, latlng) {
        const color = instance.adminEditor ? "#ff0000" :
                      feature.properties?.feature_color ||
                      feature.properties?.color ||
                      instance.defaultFeatureColor
        var markerTitle = feature.properties?.feature_category_name || "Kartenmarkierung"
        // A marker that can be moved keeps the colour and symbol of its category,
        // also where Masterportal markers are plain dots.
        const iconFeature = editable && !feature.properties?.feature_icon_url ? null : feature
        const icon = instance.createMarkerIcon(color, feature.properties?.feature_icon_name, markerTitle, iconFeature)

        return L.marker(latlng, { icon })
      },

      style(feature) {
        const color = instance.adminEditor ? "#ff0000" :
                      feature.properties?.feature_color ||
                      feature.properties?.color ||
                      instance.defaultFeatureColor
        return {
          weight: 2,
          color: color,
          fillColor: color,
          fillOpacity: 0.2
        }
      },

      onEachFeature(feature, layer) {
        if (editable) {
          layer.addTo(instance.map)
          instance.setupEditableFeatureListeners(layer)
          instance.editableLayers.push(layer)

          layer.on("pm:edit", () => {
            if (instance.callbacks.onEdit) instance.callbacks.onEdit()
          })
        } else {
          // Read-only mode: add to cluster/deflate
          if (feature.geometry.type === "Point") {
            instance.clusterGroup.addLayer(layer)
          } else if (instance.deflateFeatures) {
            instance.deflateFeatures.addLayer(layer)
          } else {
            instance.clusterGroup.addLayer(layer)
          }

          // Set up popup click handler
          layer.options.resource_type = feature.properties?.resource_type || null
          layer.options.id = feature.properties?.id || null
          layer.options.feature_color = feature.properties?.feature_color || instance.defaultFeatureColor
          layer.options.feature_icon_name = feature.properties?.feature_icon_name || "circle"
          layer.options.feature_category_name = feature.properties?.feature_category_name || null
          layer.options.feature_popup_template = feature.properties?.feature_popup_template || null
          layer.options.feature = feature

          layer.on("click", (e) => instance.openFeaturePopup(e))
        }
      }
    })
  }

  addAdminFeatures(features) {
    if (!features || Object.keys(features).length === 0) return

    const L = window.L
    const instance = this

    const adminLayer = L.geoJSON(features, {
      pointToLayer(feature, latlng) {
        return L.marker(latlng, { icon: instance.createMarkerIcon("#ff0000") })
      },
      style: {
        color: "#ff0000",
        weight: 2,
        fillOpacity: 0.2
      },
      onEachFeature(feature, layer) {
        layer.bindPopup('<div class="map-popup-status-message">Alle markierten Flächen und Pins in rot sind vom System vorgegeben</div>')
        layer.pm.disable()
        layer.pm.setOptions({ draggable: false, editable: false })
      }
    }).addTo(this.map)

    this.overlayLayers["Verwaltungseinträge"] = adminLayer
    this.renderAdminFeaturesNote()
  }

  renderAdminFeaturesNote() {
    const L = window.L

    const adminNote = L.control({ position: "bottomleft" })
    adminNote.onAdd = () => {
      const container = L.DomUtil.create("div", "leaflet-control-attribution")
      container.innerHTML = "Alle markierten Flächen und Pins in rot sind vom System vorgegeben"
      container.style.color = "#ff0000"
      return container
    }
    adminNote.addTo(this.map)
  }

  createMarkerIcon(color, iconName, title, feature) {
    const L = window.L

    if (feature && feature.properties && feature.properties.feature_icon_url) {
      return this.masterportalImageIcon(feature.properties.feature_icon_url)
    }

    if (this.isMasterportalFeature(feature)) {
      const dotColor = (feature && feature.properties && feature.properties.feature_color) ||
                       this.defaultFeatureColor
      return this.masterportalDotIcon(dotColor)
    }

    // The round dot of an entry, centred on its location. Popups open 30px
    // above the anchor of their marker; the popup anchor brings that down to
    // the upper edge of the dot.
    return L.divIcon({
      className: "map-marker",
      iconSize: [30, 30],
      iconAnchor: [15, 15],
      popupAnchor: [0, 15],
      html: this.markerIconHtml(color, iconName, title)
    })
  }

  markerIconHtml(color, iconName, title) {
    color = MapPopup.cssColor(color) || getBrandColor()
    iconName = MapPopup.iconName(iconName)
    title = MapPopup.escapeAttribute(title || "Kartenmarkierung")

    return `<div class="map-icon icon-${iconName}" role="img" aria-label="${title}" title="${title}" style="background-color: ${color}"></div>`
  }

  isMasterportalFeature(feature) {
    if (!feature || !feature.properties) return false

    return this.masterportalEnabled || feature.properties.resource_type === "masterportal_pin"
  }

  masterportalImageIcon(iconUrl) {
    const L = window.L

    return L.icon({
      iconUrl: encodeURI(iconUrl),
      iconSize: [36, 36],
      iconAnchor: [18, 18],
      popupAnchor: [0, -18]
    })
  }

  // Masterportal pins without a custom image render as a colored dot (pins are
  // reserved for user resources); the color comes from the collection color.
  masterportalDotIcon(color) {
    const L = window.L
    const title = "Masterportal-Pin"
    const safeColor = MapPopup.cssColor(color) || getBrandColor()
    const size = 20
    const half = size / 2

    return L.divIcon({
      className: "masterportal-dot-marker",
      iconSize: [size, size],
      iconAnchor: [half, half],
      popupAnchor: [0, -half],
      html: `<span role="img" aria-label="${title}" title="${title}" style="background-color: ${safeColor}"></span>`
    })
  }

  openFeaturePopup(e) {
    const layer = e.target
    const popupOptions = { autoPanPadding: [0, 80], minWidth: 200, offset: window.L.point(0, -30) }

    const resourceType = layer.options.resource_type
    const properties = {
      id: layer.options.id,
      feature_color: layer.options.feature_color,
      feature_icon_name: layer.options.feature_icon_name,
      feature_category_name: layer.options.feature_category_name
    }

    const route = MapPopup.getPopupDataUrl(resourceType, properties)
    if (!route) return

    fetch(route)
      .then(response => (response.ok ? response.json() : null))
      .then(data => {
        if (!data) return

        const finalOptions = Object.assign({}, popupOptions)

        if (resourceType === "masterportal_pin") {
          finalOptions.className = "masterportal-popup-wrapper"
          finalOptions.minWidth = 260
          finalOptions.maxWidth = 360
          finalOptions.offset = window.L.point(0, 0)
        }

        layer.bindPopup(
          MapPopup.generatePopupContent(data, resourceType, properties),
          finalOptions
        ).openPopup()
      })
  }

  // ===========================================================================
  // 6. EDITING CONTROLS
  // ===========================================================================

  enableEditing(options = {}) {
    const enableShapes = options.enableShapes !== false

    this.configureGeoman()

    this.map.pm.Toolbar.setBlockPosition("custom", "topright")
    this.map.pm.Toolbar.setBlockPosition("draw", "topright")
    this.map.pm.Toolbar.setBlockPosition("edit", "topright")

    this.map.pm.addControls({
      drawCircleMarker: false,
      drawText: false,
      removalMode: false,
      drawPolyline: enableShapes,
      drawRectangle: enableShapes,
      drawPolygon: enableShapes,
      drawCircle: enableShapes,
      editMode: enableShapes,
      dragMode: false,
      cutPolygon: enableShapes,
      rotateMode: enableShapes
    })

    // Marker drawing is switched on from the start, so its "Abbrechen" action would be
    // on screen before anything has been started. Esc, the button itself and the
    // selection mode still leave the drawing mode.
    this.map.pm.Toolbar.changeActionsOfControl("drawMarker", [])

    this.map.pm.enableDraw("Marker")

    this.addClearMapControl()
    this.addCustomDragModeControl(enableShapes)
    this.labelEditingControls()
    this.setupNewFeatureListeners()

    this.editing = true

    if (this.featuresLimit > 1) {
      this.showFeatureLimitHint(this.featuresLimit)
    }
  }

  setupEditingControls(options) {
    this.enableEditing(options)
  }

  addClearMapControl() {
    this.map.pm.Toolbar.createCustomControl({
      name: "clearMap",
      className: "control-icon leaflet-pm-icon-delete",
      title: "Karte zurücksetzen",
      block: "edit",
      onClick: () => {
        this.clearEditableFeatures()
        if (this.callbacks.onClear) this.callbacks.onClear()
      }
    })
  }

  addCustomDragModeControl(enableShapes) {
    if (!enableShapes && !this.adminEditor) return

    this.map.pm.Toolbar.createCustomControl({
      name: "customDragMode",
      className: "control-icon leaflet-pm-icon-custom-drag",
      block: "edit",
      title: "Auswahlmodus",
      disableGlobalEditMode: true
    })

    // Rearrange controls
    const editToolbar = this.container.querySelector(".leaflet-pm-toolbar.leaflet-pm-edit")
    if (!editToolbar) return

    const customDragButton = editToolbar.querySelector(".leaflet-pm-icon-custom-drag")?.closest(".button-container")
    if (customDragButton) {
      editToolbar.insertBefore(customDragButton, editToolbar.firstChild)
    }
  }

  // The toolbar buttons are icon-only links; their name sits on the wrapping element,
  // where neither screen readers nor keyboard users get it.
  labelEditingControls() {
    this.container.querySelectorAll(".leaflet-pm-toolbar .button-container").forEach(wrapper => {
      const button = wrapper.querySelector(".leaflet-buttons-control-button")
      const title = wrapper.getAttribute("title")

      if (button && title) {
        button.setAttribute("title", title)
        button.setAttribute("aria-label", title)
      }
    })
  }

  addSetCenterControl() {
    const L = window.L
    const map = this.map
    const instance = this

    // Render initial center marker at current map center
    const initialCenter = map.getCenter()
    instance.setCenterMarker = L.marker([initialCenter.lat, initialCenter.lng], {
      icon: instance.createMarkerIcon(getBrandColor())
    }).addTo(map)

    const SetCenterControl = L.Control.extend({
      options: { position: "topright" },

      onAdd(map) {
        const container = L.DomUtil.create("div", "control-container leaflet-set-center-control")
        const button = L.DomUtil.create("button", "control-button leaflet-control-set-center", container)
        button.type = "button"
        button.innerHTML = '<i class="fas fa-crosshairs" aria-hidden="true"></i>'
        button.title = SET_CENTER_LABEL
        button.setAttribute("aria-label", SET_CENTER_LABEL)
        button.setAttribute("aria-pressed", "false")

        instance.setCenterMode = false

        L.DomEvent.disableClickPropagation(container)
        L.DomEvent.on(button, "click", () => {
          instance.setCenterMode = !instance.setCenterMode
          button.setAttribute("aria-pressed", String(instance.setCenterMode))

          if (instance.setCenterMode) {
            button.classList.add("active")
            map.getContainer().style.cursor = "crosshair"
            // Disable drawing mode to prevent marker creation
            map.pm.disableDraw()
          } else {
            button.classList.remove("active")
            map.getContainer().style.cursor = ""
          }
        })

        map.on("click", (e) => {
          if (!instance.setCenterMode) return

          const { lat, lng } = e.latlng

          // Update or create marker
          if (instance.setCenterMarker) {
            instance.setCenterMarker.setLatLng([lat, lng])
          } else {
            instance.setCenterMarker = L.marker([lat, lng], {
              icon: instance.createMarkerIcon(getBrandColor())
            }).addTo(map)
          }

          // Pan map to new center with animation
          map.panTo([lat, lng], { animate: true, duration: 0.5 })

          // Update form inputs via callback (triggered by panTo's move event)

          // Exit set center mode
          instance.setCenterMode = false
          button.classList.remove("active")
          button.setAttribute("aria-pressed", "false")
          map.getContainer().style.cursor = ""
        })

        return container
      }
    })

    const control = new SetCenterControl()
    control.addTo(this.map)

    this.placeSetCenterControl()
  }

  // The centre of the map belongs to its view: the knob stands after the first view.
  placeSetCenterControl() {
    const firstView = this.container.querySelector(".leaflet-control-reset-view")?.parentElement
    const setCenterControl = this.container.querySelector(".leaflet-set-center-control")

    if (firstView && setCenterControl) {
      firstView.after(setCenterControl)
    }
  }

  setupEditableFeatureListeners(layer) {
    const L = window.L

    layer.on("click", () => {
      if (!this.map.pm.globalDrawModeEnabled() &&
          !this.map.pm.globalDragModeEnabled() &&
          !layer.pm.enabled()) {
        layer.pm.enable({ allowSelfIntersection: false })
      }
    })

    this.map.on("click", (e) => {
      const isMarker = layer instanceof L.Marker
      if (!isMarker && layer.pm.enabled() && !layer.getBounds().contains(e.latlng)) {
        layer.pm.disable()
      }
    })

    layer.on("pm:drawstart", () => layer.pm.disable())
    layer.on("pm:dragenable", () => layer.pm.disable())
  }

  setupNewFeatureListeners() {
    const instance = this

    this.map.on("pm:create", (e) => {
      if (e.shape === "Circle") {
        e.layer.options.shape = "Circle"
      }

      e.layer.options.feature_color = instance.featureColor || instance.defaultFeatureColor
      e.layer.options.feature_icon_name = instance.featureIconName
      e.layer.options.feature_category_name = instance.featureCategoryName

      // Enforce feature limit
      if (!instance.adminEditor && instance.editableLayers.length >= instance.featuresLimit) {
        instance.map.removeLayer(instance.editableLayers.pop())
      }

      instance.setupEditableFeatureListeners(e.layer)
      instance.editableLayers.push(e.layer)

      if (instance.callbacks.onCreate) instance.callbacks.onCreate(e)
    })
  }

  onFeatureCreated(event) {
    // Handled in setupNewFeatureListeners
  }

  configureGeoman() {
    this.map.pm.setLang("de", DRAWING_TEXTS, "de")
    this.map.pm.setGlobalOptions({
      markerStyle: {
        icon: this.createMarkerIcon(this.defaultFeatureColor)
      },
      pathOptions: {
        weight: 2,
        color: this.defaultFeatureColor,
        opacity: 1,
        fillColor: this.defaultFeatureColor,
        fillOpacity: 0.2
      },
      templineStyle: { color: this.defaultFeatureColor, dashArray: "5, 10" },
      hintlineStyle: { color: this.defaultFeatureColor, dashArray: "5, 10" }
    })
  }

  // ===========================================================================
  // 7. FORM INPUT SYNCHRONIZATION
  // ===========================================================================

  onMapChange(callbacks) {
    this.callbacks = { ...this.callbacks, ...callbacks }

    this.map.on("move", () => {
      if (callbacks.onMove) {
        callbacks.onMove(this.getCenter(), this.getZoom())
      }
    })

    this.map.on("zoomend", () => {
      if (callbacks.onZoom) {
        callbacks.onZoom(this.getZoom())
      }
    })

    this.map.on("pm:dragend", () => {
      if (callbacks.onMove) {
        callbacks.onMove(this.getCenter(), this.getZoom())
      }
    })
  }

  getEditableFeatures() {
    const L = window.L

    // Extend L.Layer to include custom properties in GeoJSON
    L.Layer.include({
      toGeoJSONWithOptions() {
        const allowedOptions = ["feature_color", "feature_icon_name", "feature_category_name"]
        const geojson = this.toGeoJSON()
        geojson.properties = geojson.properties || {}

        allowedOptions.forEach(option => {
          if (option in this.options) {
            geojson.properties[option] = this.options[option]
          }
        })

        return geojson
      }
    })

    const featuresData = this.editableLayers.map(layer => {
      if (layer.options.shape === "Circle") {
        return L.PM.Utils.circleToPolygon(layer, 60).toGeoJSONWithOptions()
      }
      return layer.toGeoJSONWithOptions()
    })

    return {
      type: "FeatureCollection",
      features: featuresData
    }
  }

  clearEditableFeatures() {
    this.editableLayers.forEach(layer => this.map.removeLayer(layer))
    this.editableLayers = []
  }

  // ===========================================================================
  // 8. MAP STATE GETTERS/SETTERS
  // ===========================================================================

  getCenter() {
    const center = this.map.getCenter()
    return { lat: center.lat, lng: center.lng }
  }

  getZoom() {
    return this.map.getZoom()
  }

  getAltitude() {
    return 0
  }

  setView(lat, lng, zoom) {
    this.map.setView([lat, lng], zoom)
  }

  // ===========================================================================
  // 9. UI/UX HELPERS
  // ===========================================================================

  showFeatureLimitHint(limit) {
    const L = window.L

    const hintControl = L.control({ position: "bottomleft" })
    hintControl.onAdd = () => {
      const container = L.DomUtil.create("div", "feature-limit-hint leaflet-control-attribution")
      container.innerHTML = `Sie dürfen insgesamt ${limit} Pins setzen.`
      container.style.color = "#ff0000"
      return container
    }
    hintControl.addTo(this.map)
  }

  getDefaultFeatureColor(isAdmin = false) {
    if (isAdmin) return "#ff0000"
    return getBrandColor()
  }

  invalidateSize() {
    this.map.invalidateSize()
  }

  /**
   * Set feature styling for next created features
   */
  setFeatureStyle(color, iconName, categoryName) {
    this.featureColor = color
    this.featureIconName = iconName
    this.featureCategoryName = categoryName

    // Update Geoman global options
    this.map.pm.setGlobalOptions({
      markerStyle: {
        icon: this.createMarkerIcon(color || this.defaultFeatureColor, iconName)
      },
      pathOptions: {
        color: color || this.defaultFeatureColor,
        fillColor: color || this.defaultFeatureColor
      }
    })
  }
}
