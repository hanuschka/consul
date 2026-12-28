/**
 * Map Utilities
 *
 * Shared utility functions for map adapters.
 */

export function getBrandColor() {
  const style = getComputedStyle(document.documentElement)
  return style.getPropertyValue("--brand-color").trim() || "#004a83"
}

// Parse a style value to a finite number, falling back to a default for blank
// ("") / null / non-numeric input (form fields submit "" when left empty).
export function numberOrDefault(value, fallback) {
  const parsed = parseFloat(value)
  return isNaN(parsed) ? fallback : parsed
}

export function hexToRgba(hex, alpha) {
  hex = hex.replace("#", "")

  const r = parseInt(hex.substring(0, 2), 16)
  const g = parseInt(hex.substring(2, 4), 16)
  const b = parseInt(hex.substring(4, 6), 16)

  return `rgba(${r}, ${g}, ${b}, ${alpha})`
}

// A round dot with a white ring in the given colour, as an image for 3D maps. With the hex
// code of a Font Awesome symbol it carries that symbol, like the dots on the other maps.
// Twin of App.Utils.getVirtualcityMarkerHTML (app/assets/javascripts/custom/utils.js).
export function dotMarkerImage(color, iconUnicode) {
  const size = 30
  const canvas = document.createElement("canvas")
  canvas.width = size
  canvas.height = size
  const context = canvas.getContext("2d")

  context.beginPath()
  context.arc(size / 2, size / 2, 13, 0, 2 * Math.PI)
  context.fillStyle = "#ffffff"
  context.fill()
  context.beginPath()
  context.arc(size / 2, size / 2, 10, 0, 2 * Math.PI)
  context.fillStyle = color || getBrandColor()
  context.fill()

  const font = "900 11px 'Font Awesome 5 Free'"
  if (iconUnicode && document.fonts?.check(font)) {
    context.font = font
    context.fillStyle = "#ffffff"
    context.textAlign = "center"
    context.textBaseline = "middle"
    context.fillText(String.fromCharCode(parseInt(iconUnicode, 16)), size / 2, size / 2)
  }

  return canvas.toDataURL("image/png")
}

const iconMarkerImages = {}

// An uploaded category icon as an image for 3D maps, loaded once per URL.
// Script twin: App.Utils.getVirtualcityIconMarker in app/assets/javascripts/custom/utils.js.
export function iconMarkerImage(iconUrl) {
  if (!iconMarkerImages[iconUrl]) {
    iconMarkerImages[iconUrl] = new Promise((resolve, reject) => {
      const image = new Image()
      image.onload = () => resolve(rasterizeIconMarker(image))
      image.onerror = reject
      image.src = iconUrl
    })
  }

  return iconMarkerImages[iconUrl]
}

function rasterizeIconMarker(image) {
  const size = 36
  const canvas = document.createElement("canvas")
  canvas.width = size
  canvas.height = size

  const naturalWidth = image.naturalWidth || size
  const naturalHeight = image.naturalHeight || size
  const scale = Math.min(size / naturalWidth, size / naturalHeight)
  const drawWidth = naturalWidth * scale
  const drawHeight = naturalHeight * scale

  canvas
    .getContext("2d")
    .drawImage(image, (size - drawWidth) / 2, (size - drawHeight) / 2, drawWidth, drawHeight)

  return canvas.toDataURL("image/png")
}

// The round dot as an element for Mapbox markers, centred on its location.
export function dotMarkerElement(color, iconName = "circle", title = "Kartenmarkierung") {
  const element = document.createElement("div")
  element.className = "map-marker"
  const icon = document.createElement("div")
  icon.className = `map-icon icon-${iconName}`
  icon.setAttribute("role", "img")
  icon.setAttribute("aria-label", title)
  icon.style.backgroundColor = color || getBrandColor()
  element.appendChild(icon)
  return element
}

/**
 * Map Popup utilities for generating popup content and URLs
 */
export const MapPopup = {
  excludedProcesses: ["proposal", "deficiency_report", "idea", "projekt", "projekt_point_of_interest_pin"],

  generatePopupContent(data, resourceType, properties) {
    if (resourceType === "projekt_point_of_interest_pin") {
      return this.pointOfInterestPopupContent(data, properties)
    }
    if (resourceType === "masterportal_pin") {
      return this.masterportalPinPopupContent(data)
    }
    return this.standardResourcePopupContent(data, resourceType)
  },

  getPopupDataUrl(resourceType, properties) {
    switch (resourceType) {
      case "proposal":
        return `/proposals/${properties.id}/json_data`
      case "deficiency_report":
        return `/deficiency_reports/${properties.id}/json_data`
      case "idea":
        return `/ideas/${properties.id}/json_data`
      case "projekt":
        return `/projekts/${properties.id}/json_data`
      case "investment":
        return `/investments/${properties.id}/json_data`
      case "projekt_point_of_interest_pin":
        return `/projekt_point_of_interest_pins/${properties.id}/json_data`
      case "masterportal_pin":
        return `/masterportal_pins/${properties.id}/json_data`
      default:
        return null
    }
  },

  getResourceUrl(data, resourceType) {
    switch (resourceType) {
      case "proposal":
        return `/proposals/${data.id}`
      case "deficiency_report":
        return `/deficiency_reports/${data.id}`
      case "idea":
        return `/ideas/${data.id}`
      case "projekt":
        return `/projekts/${data.id}`
      case "investment":
        return `/budgets/${data.budget_id}/investments/${data.id}`
      default:
        return null
    }
  },

  standardResourcePopupContent(data, resourceType) {
    const url = this.getResourceUrl(data, resourceType)
    let popupHtml = ""

    // Title
    if (url) {
      const finalUrl = data.projekt_phase_id ? `${url}?projekt_phase_id=${encodeURIComponent(data.projekt_phase_id)}` : url
      popupHtml = `<h5><a href="${this.escapeAttribute(finalUrl)}">${this.escapeHtml(data.title)}</a></h5>`
    } else {
      popupHtml = `<h5>${this.escapeHtml(data.title)}</h5>`
    }

    // Image
    if (data.image_url) {
      if (data.cover_video === true) {
        popupHtml += '<span style="position:relative;display:block;">'
        popupHtml += `<img class="resource-map-popup-image" src="${this.escapeAttribute(data.image_url)}" />`
        popupHtml += '<span class="material-symbols-outlined" aria-hidden="true" style="position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);display:flex;align-items:center;justify-content:center;width:48px;height:48px;border-radius:50%;background:rgba(0,0,0,0.6);color:#fff;font-size:32px;pointer-events:none;">play_arrow</span>'
        popupHtml += "</span>"
      } else {
        popupHtml += `<img class="resource-map-popup-image" src="${this.escapeAttribute(data.image_url)}" />`
      }
    }

    // Labels and sentiments
    if ((data.labels?.length || 0) > 0 || (data.sentiment && Object.keys(data.sentiment).length > 0)) {
      popupHtml += '<div class="resource-map-popup-details resource-taggings">'

      if (data.labels?.length) {
        let labels = '<div class="projekt-labels">'
        data.labels.forEach(label => {
          labels += `<span class="projekt-label selected">`
          labels += `<span class="material-symbols-outlined" style="margin-right:4px;font-size:inherit;vertical-align:middle;">${this.escapeHtml(label.icon)}</span>`
          labels += this.escapeHtml(label.name)
          labels += `</span>`
        })
        labels += "</div>"
        popupHtml += labels
      }

      if (data.sentiment && Object.keys(data.sentiment).length) {
        const background = this.cssColor(data.sentiment.backgroundColor)
        const color = this.cssColor(data.sentiment.color)
        const style = [background && `background-color:${background}`, color && `color:${color}`].filter(Boolean).join(";")
        const styleAttribute = style ? ` style="${style}"` : ""
        let sentiments = '<div class="sentiments">'
        sentiments += `<span class="sentiment"${styleAttribute}>${this.escapeHtml(data.sentiment.name)}</span>`
        sentiments += "</div>"
        popupHtml += sentiments
      }

      popupHtml += "</div>"
    }

    return `<div class="proposal-map-popup-content">${popupHtml}</div>`
  },

  // Same fields as the public popup card: only what is filled in, no image area
  // without an image, the category as heading when the pin has no title.
  pointOfInterestPopupContent(data, properties) {
    const category = data.category_name || properties.feature_category_name
    const title = data.title || category || "Ort"
    const color = this.cssColor(properties.feature_color)
    const icon = this.iconName(properties.feature_icon_name)

    let popupHtml = color ? `<h5 style="color:${color}">` : "<h5>"
    popupHtml += `<i style="margin-right: 7px" class="icon-${icon}"></i>`
    popupHtml += `${this.escapeHtml(title)}</h5>`

    if (data.title && category) {
      popupHtml += `<p class="resource-map-popup-category">${this.escapeHtml(category)}</p>`
    }
    if (data.image_url) {
      popupHtml += `<img class="resource-map-popup-image" src="${this.escapeAttribute(data.image_url)}" alt="" />`
    }
    if (data.address) {
      popupHtml += `<p class="resource-map-popup-address">${this.escapeHtml(data.address)}</p>`
    }
    if (data.description) {
      popupHtml += `<p class="resource-map-popup-text" style="white-space: pre-line">${this.escapeHtml(data.description)}</p>`
    }

    return popupHtml
  },

  masterportalPinPopupContent(data) {
    const headerHtml = this.masterportalPinHeader(data)
    const rowsHtml = (data.popup_data || []).map((row) => this.masterportalPinRow(row)).join("")

    let html = `<div class="masterportal-popup">${headerHtml}`
    if (rowsHtml) html += `<dl class="masterportal-popup--rows">${rowsHtml}</dl>`
    html += "</div>"

    return html
  },

  masterportalPinHeader(data) {
    const titleText = data.associated_resource_title || data.title || ""
    if (!titleText) return ""

    const safeTitle = this.escapeHtml(titleText)

    if (data.associated_resource_url) {
      return `<h5 class="masterportal-popup--title">` +
             `<a href="${this.escapeHtml(data.associated_resource_url)}">${safeTitle}</a>` +
             `</h5>`
    }

    return `<h5 class="masterportal-popup--title">${safeTitle}</h5>`
  },

  masterportalPinRow(row) {
    const label = this.escapeHtml(row.label || "")
    const value = row.value == null ? "" : String(row.value)
    const valueHtml = this.masterportalPinValue(row.type, value)

    return `<dt class="masterportal-popup--row-label">${label}</dt>` +
           `<dd class="masterportal-popup--row-value">${valueHtml}</dd>`
  },

  masterportalPinValue(type, value) {
    const safe = this.escapeHtml(value)

    if (type === "email") return `<a href="mailto:${safe}">${safe}</a>`
    if (type === "url") return `<a href="${safe}" target="_blank" rel="noopener noreferrer">${safe}</a>`
    if (type === "phone") return `<a href="tel:${safe}">${safe}</a>`

    return safe
  },

  cssColor(value) {
    const color = String(value == null ? "" : value).trim()

    return /^(#[0-9a-f]{3,8}|[a-z]+|rgba?\([0-9., %]+\))$/i.test(color) ? color : null
  },

  iconName(name) {
    return /^[a-z0-9-]+$/.test(name || "") ? name : "circle"
  },

  escapeHtml(value) {
    const div = document.createElement("div")
    div.textContent = value == null ? "" : String(value)
    return div.innerHTML
  },

  // For values inside a double-quoted attribute.
  escapeAttribute(value) {
    return this.escapeHtml(value).replace(/"/g, "&quot;")
  }
}
