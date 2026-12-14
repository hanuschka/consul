// What the maps of the public site need around the popup of a marker: where
// its data comes from and the card it shows. The card itself is put together
// by the server (MapPopupCardsHelper#map_popup_card, the key "card" of the
// popup data) and laid out by App.MapPopupCard, the same for every module.
App.MapPopup = {
  excludedProcesses: ["proposal", "deficiency_report", "idea", "projekt", "projekt_point_of_interest_pin"],

  card: function(data) {
    return data && data.card ? data.card : null;
  },

  generatePopupContent: function(data) {
    var card = this.card(data);

    return card ? App.MapPopupCard.html(card) : "";
  },

  getPopupDataUrl: function(resourceType, properties) {
    if (resourceType == "proposal") {
      return "/proposals/" + properties.id + "/json_data";
    } else if (resourceType == "deficiency_report") {
      return "/deficiency_reports/" + properties.id + "/json_data";
    } else if (resourceType == "idea") {
      return "/ideas/" + properties.id + "/json_data";
    } else if (resourceType == "projekt") {
      return "/projekts/" + properties.id + "/json_data";
    } else if (resourceType == "investment") {
      return "/investments/" + properties.id + "/json_data";
    } else if (resourceType == "projekt_point_of_interest_pin") {
      return "/projekt_point_of_interest_pins/" + properties.id + "/json_data";
    } else if (resourceType == "masterportal_pin") {
      return "/masterportal_pins/" + properties.id + "/json_data";
    }
  },

  // Class names for the popup around the card.
  cardPopupClass: function(data) {
    var card = this.card(data);

    return card ? App.MapPopupCard.popupClass(card) : null;
  },

  // The shared maps carry the texts of their popups as data attributes.
  mapLabel: function(name) {
    var map = document.querySelector("[data-map][data-popup-more-label]");

    return map ? map.dataset[name] : null;
  },

  escapeHtml: function(value) {
    var div = document.createElement("div");
    div.textContent = value == null ? "" : String(value);
    return div.innerHTML;
  }
}
