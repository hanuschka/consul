import { Controller } from "@hotwired/stimulus"
import { loadLeaflet } from "../../lib/map_vendor_assets"

const DEFAULT_CENTER = [51.163, 10.447]
const DEFAULT_ZOOM = 12

const HEAT_OPTIONS = {
  radius: 40,
  blur: 22,
  minOpacity: 0.45,
  max: 1.0,
  gradient: {
    0.0: "rgba(0, 150, 255, 0.7)",
    0.3: "rgba(0, 255, 200, 0.75)",
    0.5: "rgba(255, 255, 0, 0.8)",
    0.7: "rgba(255, 150, 0, 0.85)",
    1.0: "rgba(255, 0, 0, 0.9)"
  }
}

export default class extends Controller {
  static values = {
    coordinates: Array,
    center: Array,
    zoom: Number,
    emptyText: String,
    baseLayer: Object
  }

  connect() {
    if (this.coordinatesValue.length === 0) {
      this.renderEmpty()

      return
    }

    loadLeaflet()
      .then(() => this.initMap())
      .catch(() => this.renderEmpty())
  }

  disconnect() {
    if (this.map) {
      this.map.remove()
      this.map = null
    }
  }

  initMap() {
    if (this.map) return

    const L = window.L
    const zoomLimits = window.App.MapZoom
    const center = this.centerValue.length === 2 ? this.centerValue : DEFAULT_CENTER
    const zoom = this.zoomValue || DEFAULT_ZOOM

    // The wheel and the fingers as on every map (custom/map_gestures.js).
    const gestures = window.App.MapGestures

    this.map = L.map(this.element, {
      gestureHandling: true,
      ...(gestures ? { gestureHandlingOptions: gestures.leaflet() } : {}),
      zoomControl: false,
      maxZoom: zoomLimits.MAX
    }).setView(center, zoom)

    this.baseTileLayer().addTo(this.map)

    // Zoom knobs, credits and hints as on every other map (adm_map_controls.js).
    window.App.MapDress.apply(this.element, this.map)

    L.heatLayer(this.coordinatesValue, HEAT_OPTIONS).addTo(this.map)

    requestAnimationFrame(() => this.map.invalidateSize())
  }

  baseTileLayer() {
    const L = window.L
    const zoomLimits = window.App.MapZoom
    const item = this.baseLayerValue

    if (item && item.provider && item.protocol === "wms") {
      return L.tileLayer.wms(item.provider, {
        attribution: item.attribution,
        layers: item.layer_names,
        format: item.transparent ? "image/png" : "image/jpeg",
        transparent: item.transparent,
        opacity: item.opacity || 1,
        maxZoom: zoomLimits.MAX
      })
    }

    if (item && item.provider) {
      return L.tileLayer(item.provider, {
        attribution: item.attribution,
        maxZoom: zoomLimits.MAX,
        maxNativeZoom: zoomLimits.MAX_NATIVE_TILE
      })
    }

    return window.App.MapTiles.standardLayer()
  }

  renderEmpty() {
    const message = document.createElement("p")
    message.className = "phase-heatmap__empty"
    message.textContent = this.emptyTextValue
    this.element.appendChild(message)
  }
}
