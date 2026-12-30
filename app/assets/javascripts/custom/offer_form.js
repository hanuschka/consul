(function() {
  "use strict";

  // The offer form keeps several things up to date while it is filled in:
  // the row of section chips (ticked when a section is done), the list of
  // required entries beside the form, the card as it will appear in the list,
  // the length counters, and the helpers for place, times, costs, registration
  // and contact. The page renders the first state of everything; this script
  // only follows the changes.
  App.OfferForm = {
    EDITOR_ATTEMPTS: 20,
    EDITOR_INTERVAL: 300,
    OBSERVER_DELAY: 200,
    DESCRIPTION_PREVIEW_LENGTH: 160,
    TITLE_PREVIEW_LENGTH: 72,
    observers: [],

    destroy: function() {
      App.OfferForm.observers.forEach(function(observer) {
        observer.disconnect();
      });

      App.OfferForm.observers = [];

      document.querySelectorAll(".js-offer-form").forEach(function(form) {
        delete form.dataset.progressInitialized;
      });

      document.querySelectorAll("textarea[data-offer-editor-watched]").forEach(function(textarea) {
        delete textarea.dataset.offerEditorWatched;
      });
    },

    initialize: function() {
      document.querySelectorAll(".js-offer-form").forEach(function(form) {
        var progress = form.querySelector(".js-offer-form-progress");

        if (!progress || form.dataset.progressInitialized === "true") {
          return;
        }

        form.dataset.progressInitialized = "true";

        var update = function() {
          App.OfferForm.update(form, progress);
        };

        App.OfferForm.setupLocationType(form);
        App.OfferForm.setupTimes(form);
        App.OfferForm.setupCosts(form);
        App.OfferForm.setupRegistration(form);
        App.OfferForm.setupContactFill(form, update);
        App.OfferForm.setupRequiredLinks(form);

        form.addEventListener("input", update);
        form.addEventListener("change", update);
        App.OfferForm.watchEditors(form, update, 0);
        App.OfferForm.watchWidgets(form, update);
        update();
      });
    },

    // The rich text editor starts after this script and does not report its
    // changes as input events, so its own change event is used once it exists.
    watchEditors: function(form, update, attempt) {
      var pending = false;

      form.querySelectorAll("textarea[data-offer-required]").forEach(function(textarea) {
        if (textarea.dataset.offerEditorWatched === "true") {
          return;
        }

        var editor = App.OfferForm.editorFor(textarea);

        if (editor) {
          textarea.dataset.offerEditorWatched = "true";
          editor.model.document.on("change:data", update);
          update();
        } else {
          pending = true;
        }
      });

      if (pending && attempt < App.OfferForm.EDITOR_ATTEMPTS) {
        setTimeout(function() {
          App.OfferForm.watchEditors(form, update, attempt + 1);
        }, App.OfferForm.EDITOR_INTERVAL);
      }
    },

    // The image upload and the map change the page without input events: a
    // chosen image marks its preview, a placed marker adds itself to the map.
    watchWidgets: function(form, update) {
      if (typeof MutationObserver === "undefined") {
        return;
      }

      var timer = null;
      var observer = new MutationObserver(function() {
        clearTimeout(timer);
        timer = setTimeout(update, App.OfferForm.OBSERVER_DELAY);
      });

      App.OfferForm.observers.push(observer);

      form.querySelectorAll("div[data-offer-optional]").forEach(function(widget) {
        observer.observe(widget, { subtree: true, childList: true, attributes: true, attributeFilter: ["class", "src"] });
      });
    },

    hasFeatures: function(value) {
      try {
        var collection = JSON.parse(value || "{}");

        return Array.isArray(collection.features) && collection.features.length > 0;
      } catch (error) {
        return false;
      }
    },

    editorFor: function(textarea) {
      var editable = textarea.parentNode.querySelector(".ck-editor__editable");

      return editable && editable.ckeditorInstance;
    },

    // The text of a field as the visitor sees it: for the editor without markup.
    text: function(element) {
      var editor = element.tagName === "TEXTAREA" && App.OfferForm.editorFor(element);
      var value = element.value || "";

      if (editor) {
        var container = document.createElement("div");
        container.innerHTML = editor.getData();
        value = container.textContent;
      }

      return value.replace(/ /g, " ").trim();
    },

    filled: function(element) {
      if (element.tagName === "FIELDSET") {
        return element.querySelector("input[type=checkbox]:checked") !== null;
      }

      if (element.tagName === "DIV") {
        var features = element.querySelector("[data-features-input-for]");

        return element.querySelector(".js-direct-image-upload--preview-area.-preview-set") !== null ||
          (features !== null && App.OfferForm.hasFeatures(features.value));
      }

      return App.OfferForm.text(element) !== "";
    },

    update: function(form, progress) {
      var texts = JSON.parse(progress.dataset.texts);

      App.OfferForm.updateSteps(form, progress, texts);
      App.OfferForm.updateRequiredList(form, texts);
      App.OfferForm.updateCounters(form);
      App.OfferForm.updatePreview(form);
    },

    updateSteps: function(form, progress, texts) {
      progress.querySelectorAll("[data-offer-progress]").forEach(function(step) {
        var section = step.dataset.offerProgress;
        var fields = form.querySelectorAll("[data-offer-required='" + section + "']");
        var missing = Array.prototype.filter.call(fields, function(field) {
          return !App.OfferForm.filled(field);
        }).length;

        var note = step.querySelector(".js-offer-form-progress-note");

        if (missing === 0) {
          note.textContent = texts.complete;
        } else {
          note.textContent = (missing === 1 ? texts.one : texts.other).replace("%{count}", missing);
        }

        step.classList.toggle("-complete", missing === 0);
      });

      progress.querySelectorAll("[data-offer-progress-optional]").forEach(function(step) {
        var section = step.dataset.offerProgressOptional;
        var fields = form.querySelectorAll("[data-offer-optional='" + section + "']");
        var filled = Array.prototype.some.call(fields, function(field) {
          return App.OfferForm.filled(field);
        });

        step.querySelector(".js-offer-form-progress-note").textContent = filled ? texts.filled : texts.optional;
        step.classList.toggle("-complete", filled);
      });
    },

    updateRequiredList: function(form, texts) {
      var items = form.querySelectorAll("[data-offer-required-item]");

      if (items.length === 0) {
        return;
      }

      var open = 0;

      items.forEach(function(item) {
        var field = form.querySelector("[data-offer-required-key='" + item.dataset.offerRequiredItem + "']");
        var done = field !== null && App.OfferForm.filled(field);

        if (!done) {
          open += 1;
        }

        item.classList.toggle("-done", done);
        item.querySelector("i").className = done ? "fas fa-check" : "far fa-circle";
        item.querySelector(".js-offer-form-required-state").textContent = done ? texts.item_done : texts.item_open;
      });

      var head = form.querySelector(".js-offer-form-required-head");
      var bar = form.querySelector(".js-offer-form-bar");

      if (open === 0) {
        head.textContent = texts.head_complete;
      } else {
        head.textContent = (open === 1 ? texts.head_one : texts.head_other).replace("%{count}", open);
      }

      bar.style.width = Math.round((items.length - open) * 100 / items.length) + "%";
    },

    // A link in the list of required entries moves the focus into the field.
    setupRequiredLinks: function(form) {
      form.querySelectorAll("[data-offer-required-item] a").forEach(function(link) {
        link.addEventListener("click", function() {
          var key = link.closest("[data-offer-required-item]").dataset.offerRequiredItem;
          var field = form.querySelector("[data-offer-required-key='" + key + "']");

          if (!field) {
            return;
          }

          setTimeout(function() {
            var target = field;

            if (field.tagName === "FIELDSET") {
              target = field.querySelector("input[type=checkbox]");
            } else if (App.OfferForm.editorFor(field)) {
              target = field.parentNode.querySelector(".ck-editor__editable");
            }

            if (target) {
              target.focus({ preventScroll: true });
            }
          }, 0);
        });
      });
    },

    updateCounters: function(form) {
      form.querySelectorAll(".js-offer-form-count").forEach(function(counter) {
        var field = counter.closest(".offer-form--field").querySelector("[data-offer-count]");

        if (!field) {
          return;
        }

        var max = parseInt(field.dataset.offerCount, 10);
        var length = App.OfferForm.text(field).length;

        counter.textContent = length + " / " + max;
        counter.classList.toggle("-over", length > max);
      });
    },

    truncate: function(text, length) {
      return text.length > length ? text.slice(0, length - 3).trim() + "..." : text;
    },

    // The card beside the form shows the entries as the list will show them.
    updatePreview: function(form) {
      var preview = form.querySelector(".js-offer-form-preview");

      if (!preview) {
        return;
      }

      var texts = JSON.parse(preview.dataset.texts);
      var title = form.querySelector("[data-offer-preview='title']");
      var description = form.querySelector("[data-offer-preview='description']");
      var titleText = title ? App.OfferForm.text(title) : "";
      var descriptionText = description ? App.OfferForm.text(description) : "";

      App.OfferForm.setPreviewText(preview.querySelector(".resource-item--title"),
        App.OfferForm.truncate(titleText, App.OfferForm.TITLE_PREVIEW_LENGTH), texts.title);
      App.OfferForm.setPreviewText(preview.querySelector(".resource-item--description"),
        App.OfferForm.truncate(descriptionText, App.OfferForm.DESCRIPTION_PREVIEW_LENGTH), texts.description);

      var tags = preview.querySelector(".js-offer-preview-tags");
      tags.innerHTML = "";
      App.OfferForm.checkedNames(form, "offer_type").forEach(function(name) {
        var tag = document.createElement("span");
        tag.className = "resource-item--tag";
        tag.textContent = name;
        tags.appendChild(tag);
      });

      var areas = App.OfferForm.checkedNames(form, "social_area");
      preview.querySelector(".js-offer-preview-areas-names").textContent = areas.join(", ");
      preview.querySelector(".js-offer-preview-areas").hidden = areas.length === 0;

      preview.querySelectorAll(".js-offer-preview-group").forEach(function(line) {
        var names = App.OfferForm.checkedNames(form, line.dataset.offerPreviewGroup);

        line.querySelector(".js-offer-preview-group-names").textContent = names.join(", ");
        line.hidden = names.length === 0;
      });

      var provider = form.querySelector(".js-offer-form-provider");

      if (provider) {
        var option = provider.options[provider.selectedIndex];
        var name = provider.value && option ? option.textContent.trim() : "";

        preview.querySelector(".js-offer-preview-provider-name").textContent = name;
        preview.querySelector(".js-offer-preview-provider").hidden = name === "";

        var logoUrl = provider.value && option ? option.getAttribute("data-logo") || "" : "";
        var logo = preview.querySelector(".js-offer-preview-provider-logo");
        var icon = preview.querySelector(".js-offer-preview-provider-icon");

        if (logo && icon) {
          if (logoUrl) {
            logo.setAttribute("src", logoUrl);
          } else {
            logo.removeAttribute("src");
          }

          logo.hidden = logoUrl === "";
          icon.hidden = logoUrl !== "";
        }
      }

      var type = form.querySelector(".js-offer-form-location-type:checked");

      if (type) {
        preview.querySelector(".js-offer-preview-location-name").textContent = texts.location_types[type.value];
        preview.querySelector(".js-offer-preview-location").hidden = type.value === "on_site";
      }

      App.OfferForm.updatePreviewImage(form, preview);
    },

    setPreviewText: function(element, text, placeholder) {
      if (!element) {
        return;
      }

      element.textContent = text || placeholder;
      element.classList.toggle("-placeholder", !text);
    },

    checkedNames: function(form, kind) {
      var fieldset = form.querySelector("[data-offer-kind='" + kind + "']");

      if (!fieldset) {
        return [];
      }

      return Array.prototype.map.call(fieldset.querySelectorAll("input[type=checkbox]:checked"), function(box) {
        return box.closest("label").textContent.trim();
      });
    },

    updatePreviewImage: function(form, preview) {
      var frame = preview.querySelector(".resource-image");

      if (!frame) {
        return;
      }

      if (frame.dataset.offerInitial === undefined) {
        frame.dataset.offerInitial = frame.innerHTML;
      }

      var uploaded = form.querySelector(".js-direct-image-upload--preview-area.-preview-set img");
      var source = uploaded && uploaded.getAttribute("src");

      if (source) {
        var image = frame.querySelector("img.resource-image--main");

        if (!image || image.getAttribute("src") !== source) {
          frame.innerHTML = "";
          image = document.createElement("img");
          image.className = "resource-image--main";
          image.alt = "";
          image.src = source;
          frame.appendChild(image);
        }
      } else if (frame.innerHTML !== frame.dataset.offerInitial) {
        frame.innerHTML = frame.dataset.offerInitial;
      }
    },

    // Online offers have no address and no place on the map.
    setupLocationType: function(form) {
      var place = form.querySelector(".js-offer-form-place");
      var note = form.querySelector(".js-offer-form-online-note");

      form.querySelectorAll(".js-offer-form-location-type").forEach(function(radio) {
        radio.addEventListener("change", function() {
          var wasHidden = place.hidden;

          place.hidden = radio.value === "online";
          note.hidden = radio.value === "on_site";

          // The map was measured while hidden; it measures again on resize.
          if (wasHidden && !place.hidden) {
            window.dispatchEvent(new Event("resize"));
          }
        });
      });
    },

    // Days, times and "by arrangement" write the text of the field "Zeiten",
    // which stays free to change. A text the helper wrote is read back into it.
    setupTimes: function(form) {
      var widget = form.querySelector(".js-offer-form-times");
      var field = form.querySelector(".js-offer-form-times-text");

      if (!widget || !field) {
        return;
      }

      var texts = JSON.parse(widget.dataset.texts);
      var days = widget.querySelectorAll(".js-offer-form-day");
      var from = widget.querySelector(".js-offer-form-time-from");
      var to = widget.querySelector(".js-offer-form-time-to");
      var arrangement = function() {
        return widget.querySelector(".js-offer-form-by-arrangement");
      };

      var compose = function() {
        var switchInput = arrangement();

        if (switchInput && switchInput.checked) {
          return texts.by_arrangement;
        }

        var chosen = Array.prototype.filter.call(days, function(day) {
          return day.checked;
        }).map(function(day) {
          return day.value;
        });
        var time = "";

        if (from.value && to.value) {
          time = texts.range.replace("%{from}", from.value).replace("%{to}", to.value);
        } else if (from.value) {
          time = texts.from.replace("%{from}", from.value);
        }

        return [chosen.join(", "), time].filter(function(part) {
          return part !== "";
        }).join(texts.separator);
      };

      var write = function() {
        var switchInput = arrangement();
        var byArrangement = switchInput && switchInput.checked;

        Array.prototype.forEach.call(days, function(day) {
          day.disabled = byArrangement;
        });
        from.disabled = byArrangement;
        to.disabled = byArrangement;

        field.value = compose();
        field.dispatchEvent(new Event("input", { bubbles: true }));
      };

      App.OfferForm.readTimes(field.value, texts, days, from, to, arrangement);

      widget.addEventListener("change", function(event) {
        if (event.target !== field) {
          write();
        }
      });
    },

    readTimes: function(value, texts, days, from, to, arrangement) {
      value = (value || "").trim();

      if (value === "") {
        return;
      }

      if (value === texts.by_arrangement) {
        // The switch renders itself after this script; check it once it is there.
        var check = function(attempt) {
          var input = arrangement();

          if (input) {
            input.checked = true;
            Array.prototype.forEach.call(days, function(day) {
              day.disabled = true;
            });
            from.disabled = true;
            to.disabled = true;
          } else if (attempt < 20) {
            setTimeout(function() {
              check(attempt + 1);
            }, 50);
          }
        };
        check(0);
        return;
      }

      var names = Array.prototype.map.call(days, function(day) {
        return day.value;
      });
      var parts = value.split(texts.separator);
      var chosen = [];
      var times = null;

      if (parts.length > 2) {
        return;
      }

      if (parts[0].split(", ").every(function(name) {
        return names.indexOf(name) !== -1;
      })) {
        chosen = parts[0].split(", ");
        times = parts[1] || null;
      } else if (parts.length === 1) {
        times = parts[0];
      } else {
        return;
      }

      var start = null;
      var end = null;

      if (times !== null) {
        var pattern = function(template) {
          return new RegExp("^" + template.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
            .replace("%\\{from\\}", "(\\d{2}:\\d{2})")
            .replace("%\\{to\\}", "(\\d{2}:\\d{2})") + "$");
        };
        var range = times.match(pattern(texts.range));
        var single = times.match(pattern(texts.from));

        if (range) {
          start = range[1];
          end = range[2];
        } else if (single) {
          start = single[1];
        } else {
          return;
        }
      }

      Array.prototype.forEach.call(days, function(day) {
        day.checked = chosen.indexOf(day.value) !== -1;
      });
      from.value = start || "";
      to.value = end || "";
    },

    // Costs: no answer leaves the field empty, "free" writes the word, a fee
    // opens the field for the details.
    setupCosts: function(form) {
      var wrapper = form.querySelector(".js-offer-form-costs");

      if (!wrapper) {
        return;
      }

      var details = wrapper.querySelector(".js-offer-form-costs-details");
      var field = wrapper.querySelector(".js-offer-form-costs-text");
      var freeText = wrapper.dataset.freeText;
      var kept = field.value.trim() === freeText ? "" : field.value;

      wrapper.querySelectorAll(".js-offer-form-costs-choice").forEach(function(radio) {
        radio.addEventListener("change", function() {
          if (field.value.trim() !== freeText && field.value.trim() !== "") {
            kept = field.value;
          }

          details.hidden = radio.value !== "paid";

          if (radio.value === "free") {
            field.value = freeText;
          } else if (radio.value === "paid") {
            field.value = kept;
          } else {
            field.value = "";
          }

          field.dispatchEvent(new Event("input", { bubbles: true }));
        });
      });
    },

    // Registration: the field opens with the switch; switched off it is
    // emptied, and its text comes back when switched on again.
    setupRegistration: function(form) {
      var wrapper = form.querySelector(".js-offer-form-registration");

      if (!wrapper) {
        return;
      }

      var details = wrapper.querySelector(".js-offer-form-registration-details");
      var field = wrapper.querySelector(".js-offer-form-registration-text");
      var kept = field.value;

      wrapper.addEventListener("change", function(event) {
        if (!event.target.classList.contains("js-offer-form-registration-switch")) {
          return;
        }

        if (event.target.checked) {
          details.hidden = false;
          field.value = kept;
          field.focus();
        } else {
          kept = field.value;
          field.value = "";
          details.hidden = true;
        }

        field.dispatchEvent(new Event("input", { bubbles: true }));
      });
    },

    // The contact of the last offer of the chosen provider, with one click.
    setupContactFill: function(form, update) {
      var button = form.querySelector(".js-offer-form-fill");

      if (!button) {
        return;
      }

      var contacts = JSON.parse(button.dataset.contacts || "{}");
      var source = button.querySelector(".js-offer-form-fill-source");
      var provider = form.querySelector(".js-offer-form-provider");

      var current = function() {
        var id = provider ? provider.value : form.dataset.offerProviderId;

        return contacts[id || ""];
      };

      var refresh = function() {
        var contact = current();

        button.hidden = !contact;
        source.textContent = contact ? contact.title : "";
      };

      if (provider) {
        provider.addEventListener("change", refresh);
      }

      button.addEventListener("click", function() {
        var contact = current();

        if (!contact) {
          return;
        }

        ["contact_name", "contact_phone", "contact_email", "contact_website"].forEach(function(attribute) {
          var field = form.querySelector("[name='offer[" + attribute + "]']");

          if (field && contact[attribute]) {
            field.value = contact[attribute];
          }
        });

        update();
      });

      refresh();
    }
  };
}).call(this);
