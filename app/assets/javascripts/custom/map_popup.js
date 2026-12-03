App.MapPopup = {
  excludedProcesses: ["proposal", "deficiency_report", "idea", "projekt", "projekt_point_of_interest_pin"],

  generatePopupContent: function(data, resourceType, properties, hasMasterportalContext) {
    if (resourceType == "proposal") {
      return this.standardResourcePopupContent(data, resourceType, hasMasterportalContext);
    } else if (resourceType == "deficiency_report") {
      return this.standardResourcePopupContent(data, resourceType, hasMasterportalContext);
    } else if (resourceType == "idea") {
      return this.standardResourcePopupContent(data, resourceType, hasMasterportalContext);
    } else if (resourceType == "projekt") {
      return this.standardResourcePopupContent(data, resourceType, hasMasterportalContext);
    } else if (resourceType == "projekt_point_of_interest_pin") {
      return App.MapPopupCard.html(this.pointOfInterestCard(data));
    } else if (resourceType == "masterportal_pin") {
      return this.masterportalPinPopupContent(data, hasMasterportalContext);
    } else {
      return this.standardResourcePopupContent(data, resourceType, hasMasterportalContext);
    }
  },

  sourceCaption: function(isMasterportal) {
    var text = isMasterportal ? "Masterportal-Pin" : "Nutzerbeitrag";

    return "<div class='map-popup--source-caption'>" + text + "</div>";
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

  getResourceUrl: function(data, resourceType) {
    switch(resourceType)  {
      case  "proposal":
        return "/proposals/" + data.id
      case  "deficiency_report":
        return "/deficiency_reports/" + data.id;
      case  "idea":
        return "/ideas/" + data.id;
      case "projekt":
        return "/projekts/" + data.id;
      case "investment":
        return "/budgets/" + data.budget_id + "/investments/" + data.id;
    }
  },

  // Popups of Masterportal pins keep their own layout.
  cardResourceType: function(resourceType) {
    return resourceType !== "masterportal_pin";
  },

  // The card (see App.MapPopupCard) of a proposal, idea, deficiency report,
  // investment or projekt.
  standardResourceCard: function(data, resourceType, hasMasterportalContext) {
    var url = this.getResourceUrl(data, resourceType);

    if (url && data.projekt_phase_id) {
      url += "?projekt_phase_id=" + encodeURIComponent(data.projekt_phase_id);
    }

    var card = {
      title: data.title,
      url: url,
      caption: hasMasterportalContext ? "Nutzerbeitrag" : null,
      tagsHtml: this.taggingsHtml(data),
      moreLabel: this.mapLabel("popupMoreLabel")
    };

    if (data.image_url) {
      card.image = {
        url: data.image_url,
        aiLabelHtml: data.image_ai_label_html,
        creditHtml: data.image_credit_html,
        coverVideo: data.cover_video === true
      };
    }

    return card;
  },

  standardResourcePopupContent: function(data, resourceType, hasMasterportalContext) {
    return App.MapPopupCard.html(this.standardResourceCard(data, resourceType, hasMasterportalContext));
  },

  // Class names for the popup that shows the card, nothing for the other popups.
  cardPopupClass: function(data, resourceType) {
    if (!this.cardResourceType(resourceType)) {
      return null;
    }

    if (resourceType === "projekt_point_of_interest_pin") {
      return App.MapPopupCard.popupClass(this.pointOfInterestCard(data));
    }

    return App.MapPopupCard.popupClass(this.standardResourceCard(data, resourceType));
  },

  // Labels and sentiment of a contribution as chips.
  taggingsHtml: function(data) {
    var escape = App.MapPopupCard.escapeHtml;
    var labels = Array.isArray(data.labels) ? data.labels : [];
    var sentiment = data.sentiment && data.sentiment.name ? data.sentiment : null;

    if (!labels.length && !sentiment) {
      return "";
    }

    var html = "<div class=\"map-popup-card--tags resource-taggings\">";

    if (labels.length) {
      html += "<div class=\"projekt-labels\">";

      labels.forEach(function(label) {
        html += "<span class=\"projekt-label selected\">" +
          "<i class=\"fas fa-" + App.MapPopupCard.iconName(label.icon) + "\" aria-hidden=\"true\"></i>" +
          escape(label.name) +
          "</span>";
      });

      html += "</div>";
    }

    if (sentiment) {
      var style = "";
      var background = this.cssColor(sentiment.backgroundColor);
      var color = this.cssColor(sentiment.color);

      if (background) {
        style += "background-color:" + background + ";";
      }

      if (color) {
        style += "color:" + color + ";";
      }

      html += "<div class=\"sentiments\">" +
        "<span class=\"sentiment\" style=\"" + style + "\">" + escape(sentiment.name) + "</span>" +
        "</div>";
    }

    return html + "</div>";
  },

  // Colours end up in a style attribute, so only plain colour values pass.
  cssColor: function(value) {
    var color = String(value === undefined || value === null ? "" : value).trim();

    return /^(#[0-9a-f]{3,8}|[a-z]+|rgba?\([0-9., %]+\))$/i.test(color) ? color : null;
  },

  // The shared maps carry the texts of their popups as data attributes.
  mapLabel: function(name) {
    var map = document.querySelector("[data-map][data-popup-more-label]");

    return map ? map.dataset[name] : null;
  },

  // The card of a point of interest shows only what is filled in. It has no
  // page of its own, so the title is plain text and there is no button; where
  // the phase offers ratings, the thumbs sit at the bottom instead.
  pointOfInterestCard: function(data) {
    var card = {
      title: data.title || data.category_name || "Ort",
      eyebrow: data.title && data.category_name ? [data.category_name] : [],
      meta: data.address ? { icon: "map-marker-alt", label: "Adresse", text: data.address } : null,
      text: data.description,
      footerHtml: data.rating ? App.PinRating.html(data.id, data.rating) : null
    };

    if (data.image_url) {
      card.image = {
        url: data.image_url,
        aiLabelHtml: data.image_ai_label_html,
        creditHtml: data.image_credit_html
      };
    }

    return card;
  },

  masterportalPinPopupContent: function(data, hasMasterportalContext) {
    var headerHtml = this.masterportalPinHeader(data);
    var rowsHtml = (data.popup_data || []).map(this.masterportalPinRow.bind(this)).join("");

    var html = "<div class='masterportal-popup'>";
    html += headerHtml;

    if (hasMasterportalContext) {
      html += this.sourceCaption(true);
    }

    if (rowsHtml) {
      html += "<dl class='masterportal-popup--rows'>" + rowsHtml + "</dl>";
    }

    html += "</div>";

    return html;
  },

  masterportalPinHeader: function(data) {
    var titleText = data.associated_resource_title || data.title || "";
    if (!titleText) return "";

    var safeTitle = this.escapeHtml(titleText);

    if (data.associated_resource_url) {
      return "<h5 class='masterportal-popup--title'>" +
             "<a href='" + this.escapeHtml(data.associated_resource_url) + "'>" + safeTitle + "</a>" +
             "</h5>";
    }

    return "<h5 class='masterportal-popup--title'>" + safeTitle + "</h5>";
  },

  masterportalPinRow: function(row) {
    var label = this.escapeHtml(row.label || "");
    var value = row.value == null ? "" : String(row.value);
    var valueHtml = this.masterportalPinValue(row.type, value);

    return "<dt class='masterportal-popup--row-label'>" + label + "</dt>" +
           "<dd class='masterportal-popup--row-value'>" + valueHtml + "</dd>";
  },

  masterportalPinValue: function(type, value) {
    var safe = this.escapeHtml(value);

    if (type === "email") return "<a href='mailto:" + safe + "'>" + safe + "</a>";
    if (type === "url") return "<a href='" + safe + "' target='_blank' rel='noopener noreferrer'>" + safe + "</a>";
    if (type === "phone") return "<a href='tel:" + safe + "'>" + safe + "</a>";

    return safe;
  },

  escapeHtml: function(value) {
    var div = document.createElement("div");
    div.textContent = value == null ? "" : String(value);
    return div.innerHTML;
  }
}
