(function() {
  "use strict";

  // The summary above a form that came back with errors (shared/_errors). The focus goes to
  // the summary, so a screen reader reads it and the page scrolls there. An entry whose
  // field stands visibly on the page becomes a link that leads into the field.
  App.ErrorSummary = {
    initialize: function() {
      var summary = App.ErrorSummary.visibleSummary();

      if (!summary) {
        return;
      }

      Array.prototype.forEach.call(summary.querySelectorAll("li[data-error-field]"), App.ErrorSummary.linkEntry);
      summary.focus();
    },

    visibleSummary: function() {
      var summaries = document.querySelectorAll(".js-error-summary");
      var index;

      for (index = 0; index < summaries.length; index++) {
        if (summaries[index].offsetParent !== null) {
          return summaries[index];
        }
      }

      return null;
    },

    // The field of an entry: by its id, or, for a translated field, the first visible one of
    // the form whose name ends with the attribute.
    field: function(entry) {
      var form = entry.closest("form") || document;
      var attribute = entry.getAttribute("data-error-attribute");
      var candidates = [document.getElementById(entry.getAttribute("data-error-field"))];
      var index;

      if (attribute) {
        Array.prototype.push.apply(candidates, form.querySelectorAll("[name$='[" + attribute + "]']"));
      }

      for (index = 0; index < candidates.length; index++) {
        if (candidates[index] && candidates[index].id && candidates[index].type !== "hidden" &&
            candidates[index].offsetParent !== null) {
          return candidates[index];
        }
      }

      return null;
    },

    linkEntry: function(entry) {
      var field = App.ErrorSummary.field(entry);
      var link;

      if (!field || entry.querySelector("a")) {
        return;
      }

      link = document.createElement("a");
      link.href = "#" + field.id;
      link.textContent = entry.textContent.trim();
      link.addEventListener("click", function(event) {
        event.preventDefault();
        field.focus();
      });

      entry.textContent = "";
      entry.appendChild(link);
    }
  };
}).call(this);
