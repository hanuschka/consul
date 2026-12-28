(function() {
  "use strict";

  App.SharedNewButtonComponent = {
    not_allowed: function() {
      $("body").on("click", ".new-resource-button", function(event) {
        var notAllowedMessage = $(event.target).next(".new-resource-not-allowed-message");

        if (notAllowedMessage.length === 0) return
        if (App.SharedNewButtonComponent.staffNoteOutsideUserView(notAllowedMessage)) return

        event.preventDefault();
        App.SharedNewButtonComponent.hideButton($(event.target), notAllowedMessage);
        notAllowedMessage.show().focus();
      });
    },
    staffNoteOutsideUserView: function(notAllowedMessage) {
      return notAllowedMessage.hasClass("js-studio-show-on-preview") &&
        !document.body.classList.contains("-preview-mode");
    },
    hideButton: function($button, notAllowedMessage) {
      if (notAllowedMessage.hasClass("js-studio-show-on-preview")) {
        $button.addClass("js-studio-hide-on-preview");
      } else {
        $button.hide();
      }
    },
    initialize: function() {
      App.SharedNewButtonComponent.not_allowed();
    }
  };
}).call(this);
