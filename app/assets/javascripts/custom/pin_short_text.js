(function() {
  "use strict";

  // Keeps the "12 / 150" counter under the short text of a new
  // point-of-interest pin up to date. The page renders the first value.
  App.PinShortText = {
    initialize: function() {
      document.querySelectorAll(".js-pin-short-text-input").forEach(function(input) {
        if (input.dataset.pinShortTextBound) {
          return;
        }

        input.dataset.pinShortTextBound = "true";
        input.addEventListener("input", function() {
          App.PinShortText.update(input);
        });
      });
    },

    update: function(input) {
      var counter = input.closest(".js-pin-short-text").querySelector(".js-pin-short-text-count");

      if (counter) {
        counter.textContent = input.value.length + " / " + input.dataset.maxLength;
      }
    }
  };
}).call(this);
