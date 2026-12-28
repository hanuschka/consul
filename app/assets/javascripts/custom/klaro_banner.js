// The parts of the cookie notice that Klaro does not render itself (new design only):
// a title, the row of links below the buttons (settings, privacy policy, imprint) and,
// from two optional services on, one switch per service with "Auswahl speichern".
// With a single optional service the two buttons are the choice.
//
// Klaro renders the notice again whenever its state changes and then drops what was
// added here. App.KlaroAccessibility calls decorate() on every change below #klaro,
// so every step only adds what is missing.
(function() {
  "use strict";

  App.KlaroBanner = {
    focusSettingsNext: false,

    // Set by custom_new_design/components/cookie_banner.scss: without that sheet the
    // notice keeps the markup and the place of Klaro.
    active: function(root) {
      return !!root && window.getComputedStyle(root).getPropertyValue("--dt-cookie-banner").trim() === "1";
    },

    decorate: function(root) {
      if (!root || typeof klaroConfig === "undefined" || typeof klaro === "undefined") return;
      if (!this.active(root)) return;

      var optional = this.optionalServices();
      var mode = optional.length === 0 ? "none" : (optional.length === 1 ? "one" : "many");

      if (root.getAttribute("data-optional-services") !== mode) {
        root.setAttribute("data-optional-services", mode);
      }

      var notice = root.querySelector(".cookie-notice:not(.cookie-modal-notice)");
      if (!notice || mode === "none") return;

      var body = notice.querySelector(".cn-body");
      var actions = notice.querySelector(".cn-ok");
      var buttons = notice.querySelector(".cn-buttons");
      if (!body || !actions || !buttons) return;

      this.ensureTitle(notice, body);

      if (mode === "many") {
        this.ensureChoices(body, actions, optional);
        this.ensureSave(buttons);
      }

      this.ensureLinks(notice, actions);
    },

    optionalServices: function() {
      return klaroConfig.services.filter(function(service) { return !service.required; });
    },

    language: function() {
      var lang = (document.documentElement.lang || "en").slice(0, 2).toLowerCase();

      return klaroConfig.translations[lang] ? lang : "en";
    },

    text: function(key) {
      var translations = klaroConfig.translations[this.language()];

      return (translations.banner || klaroConfig.translations.en.banner)[key];
    },

    serviceText: function(service, key) {
      var lang = this.language();
      var own = service.translations && (service.translations[lang] || service.translations.en);
      var shared = klaroConfig.translations[lang][service.name];

      return (own && own[key]) || (shared && shared[key]) || (key === "title" ? service.name : "");
    },

    ensureTitle: function(notice, body) {
      if (!body.querySelector(".dt-cookie-title")) {
        var title = document.createElement("h2");
        title.className = "dt-cookie-title";
        title.id = "dt-cookie-title";
        title.textContent = this.text("title");
        body.insertBefore(title, body.firstChild);
      }

      if (notice.getAttribute("aria-labelledby") !== "dt-cookie-title") {
        notice.setAttribute("role", "region");
        notice.setAttribute("aria-labelledby", "dt-cookie-title");
      }
    },

    ensureLinks: function(notice, actions) {
      var nav = actions.querySelector(".dt-cookie-links");

      if (!nav) {
        nav = document.createElement("nav");
        nav.className = "dt-cookie-links";
        nav.setAttribute("aria-label", this.text("links"));

        var settings = document.createElement("button");
        settings.type = "button";
        settings.className = "dt-cookie-link dt-cookie-settings";
        settings.textContent = this.text("settings");
        settings.addEventListener("click", function() {
          // Klaro's own link opens the window. It stays in the page, hidden by the stylesheet.
          var learnMore = notice.querySelector(".cn-learn-more");

          App.KlaroBanner.focusSettingsNext = true;

          if (learnMore) {
            learnMore.click();
          } else {
            klaro.show(undefined, true);
          }
        });
        nav.appendChild(settings);

        (klaroConfig.bannerLinks || []).forEach(function(entry) {
          var link = document.createElement("a");
          link.className = "dt-cookie-link";
          link.href = entry.url;
          link.textContent = entry.title || klaroConfig.translations[App.KlaroBanner.language()].privacyPolicy.name;
          nav.appendChild(link);
        });

        actions.appendChild(nav);
      }

      // Back from the window without a decision: the focus returns to where it came from.
      if (this.focusSettingsNext && !document.querySelector("#klaro .cookie-modal")) {
        this.focusSettingsNext = false;
        nav.querySelector(".dt-cookie-settings").focus();
      }
    },

    ensureChoices: function(body, actions, optional) {
      if (body.querySelector(".dt-cookie-choices")) return;

      var manager = klaro.getManager();
      var list = document.createElement("ul");
      list.className = "dt-cookie-choices";

      list.appendChild(this.choiceRow("required", this.text("required"), this.serviceText({ name: "system" }, "description"), null));

      optional.forEach(function(service) {
        var toggle = document.createElement("button");
        toggle.type = "button";
        toggle.className = "dt-cookie-switch";
        toggle.setAttribute("role", "switch");
        toggle.setAttribute("aria-checked", manager.getConsent(service.name) ? "true" : "false");
        toggle.addEventListener("click", function() {
          var value = toggle.getAttribute("aria-checked") !== "true";

          manager.updateConsent(service.name, value);
          toggle.setAttribute("aria-checked", value ? "true" : "false");
        });

        list.appendChild(App.KlaroBanner.choiceRow(
          service.name,
          App.KlaroBanner.serviceText(service, "title"),
          App.KlaroBanner.serviceText(service, "description"),
          toggle
        ));
      });

      body.insertBefore(list, actions);
    },

    choiceRow: function(name, title, description, toggle) {
      var row = document.createElement("li");
      var text = document.createElement("span");
      var titleElement = document.createElement("span");

      row.className = "dt-cookie-choice";
      text.className = "dt-cookie-choice-text";
      titleElement.className = "dt-cookie-choice-title";
      titleElement.id = "dt-cookie-choice-" + name;
      titleElement.textContent = title;
      text.appendChild(titleElement);

      if (description) {
        var descriptionElement = document.createElement("span");
        descriptionElement.className = "dt-cookie-choice-description";
        descriptionElement.id = "dt-cookie-choice-" + name + "-description";
        descriptionElement.textContent = description;
        text.appendChild(descriptionElement);
      }

      row.appendChild(text);

      if (toggle) {
        toggle.setAttribute("aria-labelledby", titleElement.id);
        if (description) toggle.setAttribute("aria-describedby", titleElement.id + "-description");
        row.appendChild(toggle);
      } else {
        var badge = document.createElement("span");
        badge.className = "dt-cookie-badge";
        badge.textContent = this.text("requiredBadge");
        row.appendChild(badge);
      }

      return row;
    },

    ensureSave: function(buttons) {
      if (buttons.querySelector(".dt-cookie-save")) return;

      var save = document.createElement("button");
      save.type = "button";
      save.className = "cm-btn dt-cookie-save";
      save.textContent = this.text("save");
      save.addEventListener("click", function() {
        klaro.getManager().saveAndApplyConsents("save");
        klaro.render(klaroConfig);
      });
      buttons.appendChild(save);
    }
  };
}).call(this);
