(function() {
  "use strict";

  // The form for a place in the new design (projekt_point_of_interest_pins/_sheet, decided
  // 09.12.2026, galerie/ort-von-interesse). The card "Vor dem Einreichen" ticks the category
  // and the place as they are entered. Sending the form with one of them missing stops
  // here: the field says what is missing and takes the focus. A marker already on the map
  // takes the look of a category chosen afterwards.
  // The map writes the place into a hidden field without an event, so the field is watched
  // through its value. Without the script the server checks and answers the same way.
  var ROOT = ".js-dt-place-form";

  App.DtPlaceForm = {
    texts: function(root) {
      try {
        return JSON.parse(root.getAttribute("data-texts")) || {};
      } catch (error) {
        return {};
      }
    },

    fill: function(text, values) {
      return (text || "").replace(/%\{(\w+)\}/g, function(match, key) {
        return values[key] === undefined ? match : values[key];
      });
    },

    field: function(root, key) {
      return root.querySelector(".js-dt-place-field[data-field='" + key + "']");
    },

    featuresInput: function(root) {
      return root.querySelector("[data-features-input-for]");
    },

    instance: function(root) {
      return (App.Map && App.Map.maps || []).filter(function(instance) {
        return instance.element && root.contains(instance.element);
      })[0];
    },

    chosen: function(root) {
      return !!root.querySelector(".js-dt-place-category:checked");
    },

    placed: function(root) {
      var input = App.DtPlaceForm.featuresInput(root);
      var data;

      try {
        data = JSON.parse(input.value);
      } catch (error) {
        return false;
      }

      if (!data) {
        return false;
      }

      return data.type === "Feature" || !!(data.features && data.features.length);
    },

    filled: function(root, key) {
      return key === "category" ? App.DtPlaceForm.chosen(root) : App.DtPlaceForm.placed(root);
    },

    items: function(root) {
      return Array.prototype.slice.call(root.querySelectorAll(".js-dt-place-item"));
    },

    state: function(root, key) {
      var field = App.DtPlaceForm.field(root, key);

      if (field && field.classList.contains("-invalid")) {
        return "error";
      }

      return App.DtPlaceForm.filled(root, key) ? "done" : "open";
    },

    refresh: function(root) {
      var form = App.DtPlaceForm;
      var texts = form.texts(root);
      var items = form.items(root);
      var card = root.querySelector(".js-dt-place-checklist");
      var count = root.querySelector(".js-dt-place-count");
      var progress = root.querySelector(".js-dt-place-progress");
      var note = root.querySelector(".js-dt-place-note");
      var done = 0;
      var errors = 0;
      var values, text;

      if (!card || !items.length) {
        return;
      }

      items.forEach(function(item) {
        var state = form.state(root, item.getAttribute("data-item"));
        var label = item.querySelector(".js-dt-place-item-state");

        item.classList.remove("dt-done", "dt-open", "dt-error");
        item.classList.add("dt-" + state);

        if (label) {
          label.textContent = texts[state + "_state"] || "";
        }

        done += state === "done" ? 1 : 0;
        errors += state === "error" ? 1 : 0;
      });

      values = { done: done, total: items.length, count: errors };
      card.classList.toggle("dt-complete", done === items.length);
      card.classList.toggle("dt-has-errors", errors > 0);

      if (count) {
        count.textContent = form.fill(texts.count, values);
      }

      if (progress) {
        progress.setAttribute("aria-valuenow", done);
        progress.setAttribute("aria-label", form.fill(texts.progress_label, values));
        progress.firstElementChild.style.width = Math.round(done * 100 / items.length) + "%";
      }

      if (errors > 0) {
        text = errors === 1 ? texts.note_errors_one : form.fill(texts.note_errors_other, values);
      } else {
        text = done === items.length ? texts.note_complete : texts.note_open;
      }

      // The note is a live region: it speaks only when it changes.
      if (note && note.textContent !== text) {
        note.textContent = text || "";
      }
    },

    group: function(field) {
      return field.querySelector("[role='radiogroup']");
    },

    errorId: function(key) {
      return "dt-place-" + key + "-error";
    },

    describe: function(field, key, add) {
      var group = App.DtPlaceForm.group(field);
      var id = App.DtPlaceForm.errorId(key);
      var ids;

      if (!group) {
        return;
      }

      ids = (group.getAttribute("aria-describedby") || "").split(/\s+/).filter(function(part) {
        return part && part !== id;
      });

      if (add) {
        ids.push(id);
        group.setAttribute("aria-invalid", "true");
      } else {
        group.removeAttribute("aria-invalid");
      }

      group.setAttribute("aria-describedby", ids.join(" "));
    },

    fail: function(root, key) {
      var field = App.DtPlaceForm.field(root, key);
      var error = field.querySelector(".js-dt-place-error");
      var icon, text;

      field.classList.add("-invalid");

      if (!error) {
        error = document.createElement("p");
        error.className = "dt-place-form--error js-dt-place-error";
        error.id = App.DtPlaceForm.errorId(key);
        icon = document.createElement("i");
        icon.className = "fas fa-exclamation-circle";
        icon.setAttribute("aria-hidden", "true");
        text = document.createElement("span");
        text.textContent = App.DtPlaceForm.texts(root)[key + "_error"] || "";
        error.appendChild(icon);
        error.appendChild(text);
        field.appendChild(error);
      }

      App.DtPlaceForm.describe(field, key, true);
    },

    clear: function(root, key) {
      var field = App.DtPlaceForm.field(root, key);
      var error = field && field.querySelector(".js-dt-place-error");

      if (!field || !field.classList.contains("-invalid")) {
        return;
      }

      field.classList.remove("-invalid");

      if (error) {
        error.parentNode.removeChild(error);
      }

      App.DtPlaceForm.describe(field, key, false);
    },

    reducedMotion: function() {
      return window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    },

    // Brings a field below the menu and hands it the focus: the chosen or the first
    // category, the message of the map when there is one, the map itself otherwise.
    visit: function(root, key) {
      var field = App.DtPlaceForm.field(root, key);
      var styles = getComputedStyle(document.body);
      var top = (parseFloat(styles.getPropertyValue("--dt-menu-height")) || 0) +
        (parseFloat(styles.getPropertyValue("--dt-admin-bar-height")) || 0) + 16;
      var target;

      if (!field) {
        return;
      }

      if (key === "category") {
        target = field.querySelector(".js-dt-place-category:checked") || field.querySelector(".js-dt-place-category");
      } else {
        target = field.querySelector(".js-dt-place-error") || field.querySelector(".leaflet-container") || field;
      }

      if (target && !target.hasAttribute("tabindex") && !/^(INPUT|BUTTON|A|TEXTAREA|SELECT)$/.test(target.tagName)) {
        target.setAttribute("tabindex", "-1");
      }

      window.scrollTo({
        top: window.pageYOffset + field.getBoundingClientRect().top - top,
        behavior: App.DtPlaceForm.reducedMotion() ? "auto" : "smooth"
      });

      if (target) {
        target.focus({ preventScroll: true });
      }
    },

    // A marker set before the category was chosen keeps the neutral look otherwise.
    restyle: function(root) {
      var instance = App.DtPlaceForm.instance(root);
      var layers = instance && instance.editableLayers;

      if (!layers || !layers.length || !App.Utils || !App.Utils.getLeafletMarkerHTML) {
        return;
      }

      layers.forEach(function(layer) {
        if (!layer.setIcon) {
          return;
        }

        layer.options.feature_color = instance.featureColor;
        layer.options.feature_icon_name = instance.featureIconName;
        layer.options.feature_category_name = instance.featureCategoryName;
        layer.setIcon(App.Utils.getLeafletMarkerHTML(
          instance.featureColor || instance.defaultFeatureColor,
          instance.featureIconName || "circle"
        ));
      });

      if (instance.featuresInput && instance.updateFeaturesInput) {
        instance.updateFeaturesInput(instance.featuresInput, layers);
      }
    },

    // The map sets the value of the hidden field from its own code: no event tells.
    watch: function(root) {
      var input = App.DtPlaceForm.featuresInput(root);
      var inherited = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value");

      if (!input || input.dtPlaceWatched || !inherited || !inherited.set) {
        return;
      }

      input.dtPlaceWatched = true;

      Object.defineProperty(input, "value", {
        configurable: true,
        enumerable: inherited.enumerable,
        get: function() {
          return inherited.get.call(this);
        },
        set: function(value) {
          inherited.set.call(this, value);
          App.DtPlaceForm.changed(root, "map");
        }
      });
    },

    changed: function(root, key) {
      if (App.DtPlaceForm.filled(root, key)) {
        App.DtPlaceForm.clear(root, key);
      }

      App.DtPlaceForm.refresh(root);
    },

    missing: function(root) {
      return App.DtPlaceForm.items(root).map(function(item) {
        return item.getAttribute("data-item");
      }).filter(function(key) {
        return !App.DtPlaceForm.filled(root, key);
      });
    },

    initialize: function() {
      Array.prototype.forEach.call(document.querySelectorAll(ROOT), function(root) {
        App.DtPlaceForm.watch(root);
        App.DtPlaceForm.refresh(root);
      });
    }
  };

  $(document).on("change", ROOT + " .js-dt-place-category", function() {
    var root = this.closest(ROOT);
    var tile = this.closest(".js-map-change-feature-style");

    // App.Map marks the tile on a click; a choice made another way is marked here.
    if (tile && !tile.classList.contains("marked")) {
      tile.click();
    }

    App.DtPlaceForm.changed(root, "category");
    window.setTimeout(function() { App.DtPlaceForm.restyle(root); }, 0);
  });

  $(document).on("click", ROOT + " .js-dt-place-jump", function(event) {
    event.preventDefault();
    App.DtPlaceForm.visit(this.closest(ROOT), this.closest(".js-dt-place-item").getAttribute("data-item"));
  });

  // rails-ujs locks the button of a form as soon as it hears "submit": a form that is not
  // sent must stop the event before it gets there.
  document.addEventListener("submit", function(event) {
    var root = event.target.closest ? event.target.closest(ROOT) : null;
    var missing;

    if (!root) {
      return;
    }

    missing = App.DtPlaceForm.missing(root);

    if (!missing.length) {
      return;
    }

    event.preventDefault();
    event.stopPropagation();

    missing.forEach(function(key) {
      App.DtPlaceForm.fail(root, key);
    });

    App.DtPlaceForm.refresh(root);
    App.DtPlaceForm.visit(root, missing[0]);
  }, true);

  $(document).on("turbolinks:load", function() {
    App.DtPlaceForm.initialize();
  });
}).call(this);
