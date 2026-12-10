App.Utils = {
  getBrandColor() {
    const style = getComputedStyle(document.documentElement)

    return style.getPropertyValue('--brand-color').trim() || '#004a83';
  },

  // The round dot of an entry, centred on its location. The popups of the
  // maps open 30px above the anchor of their marker; the popup anchor brings
  // that down to the upper edge of the dot.
  // A rating ({ up, down }) adds the badges of a rated point of interest.
  getLeafletMarkerHTML(color, iconClass, title, rating) {
    return L.divIcon({
      className: "map-marker",
      iconSize: [30, 30],
      iconAnchor: [15, 15],
      popupAnchor: [0, 15],
      html: App.Utils.markerIconHTML(color, iconClass, title) + App.PinRating.badgesHtml(rating)
    });
  },

  markerIconHTML(color, iconClass, title) {
    color = App.MapPopupCard.cssColor(color) || App.Utils.getBrandColor();
    iconClass = App.MapPopupCard.iconName(iconClass);
    title = App.MapPopupCard.escapeHtml(title || "Kartenmarkierung");

    return '<div class="map-icon icon-' + iconClass + '" role="img" aria-label="' + title + '" style="background-color: ' + color + '"></div>';
  },

  getMasterportalDotMarker(color) {
    color = App.MapPopupCard.cssColor(color) || App.Utils.getBrandColor();
    const size = 20;
    const half = size / 2;
    const title = "Masterportal-Pin";

    return L.divIcon({
      className: "masterportal-dot-marker",
      iconSize: [size, size],
      iconAnchor: [half, half],
      popupAnchor: [0, -half],
      html: '<span role="img" aria-label="' + title + '" title="' + title + '" style="background-color: ' + color + '"></span>'
    });
  },

  // The round dot as an element for Mapbox markers, centred on its location.
  markerElement(color, iconClass, title) {
    var element = document.createElement("div");
    element.className = "map-marker";
    element.innerHTML = App.Utils.markerIconHTML(color, iconClass, title);
    return element;
  },

  // A round dot with a white ring in the given colour, as an image for 3D maps. With the hex
  // code of a Font Awesome symbol it carries that symbol, like the dots on the other maps.
  // ES-module twin: dotMarkerImage in app/javascript/lib/map_adapters/map_utils.js.
  getVirtualcityMarkerHTML(color, iconUnicode) {
    var size = 30;
    var canvas = document.createElement("canvas");
    canvas.width = size;
    canvas.height = size;
    var context = canvas.getContext("2d");

    context.beginPath();
    context.arc(size / 2, size / 2, 13, 0, 2 * Math.PI);
    context.fillStyle = "#ffffff";
    context.fill();
    context.beginPath();
    context.arc(size / 2, size / 2, 10, 0, 2 * Math.PI);
    context.fillStyle = color || App.Utils.getBrandColor();
    context.fill();

    var font = "900 11px 'Font Awesome 5 Free'";
    if (iconUnicode && document.fonts && document.fonts.check(font)) {
      context.font = font;
      context.fillStyle = "#ffffff";
      context.textAlign = "center";
      context.textBaseline = "middle";
      context.fillText(String.fromCharCode(parseInt(iconUnicode, 16)), size / 2, size / 2);
    }

    return canvas.toDataURL("image/png");
  },

  // An uploaded category icon as an image for 3D maps, loaded once per URL.
  // ES-module twin: iconMarkerImage in app/javascript/lib/map_adapters/map_utils.js.
  getVirtualcityIconMarker(iconUrl) {
    App.Utils.virtualcityIconMarkers = App.Utils.virtualcityIconMarkers || {};

    if (!App.Utils.virtualcityIconMarkers[iconUrl]) {
      App.Utils.virtualcityIconMarkers[iconUrl] = new Promise((resolve, reject) => {
        const image = new Image();
        image.onload = () => resolve(App.Utils.rasterizeIconMarker(image));
        image.onerror = reject;
        image.src = iconUrl;
      });
    }

    return App.Utils.virtualcityIconMarkers[iconUrl];
  },

  rasterizeIconMarker(image) {
    const size = 36;
    const canvas = document.createElement("canvas");
    canvas.width = size;
    canvas.height = size;

    const naturalWidth = image.naturalWidth || size;
    const naturalHeight = image.naturalHeight || size;
    const scale = Math.min(size / naturalWidth, size / naturalHeight);
    const drawWidth = naturalWidth * scale;
    const drawHeight = naturalHeight * scale;

    canvas
      .getContext("2d")
      .drawImage(image, (size - drawWidth) / 2, (size - drawHeight) / 2, drawWidth, drawHeight);

    return canvas.toDataURL("image/png");
  },

  hexToRgba(hex, alpha) {
    hex = hex.replace('#', '');

    // Parse RGB values
    var r = parseInt(hex.substring(0, 2), 16);
    var g = parseInt(hex.substring(2, 4), 16);
    var b = parseInt(hex.substring(4, 6), 16);

    return 'rgba(' + r + ', ' + g + ', ' + b + ', ' + alpha + ')';
  }
}
