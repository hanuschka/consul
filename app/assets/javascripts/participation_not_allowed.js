(function() {
  "use strict";

  App.ParticipationNotAllowed = {
    not_allowed: function(votes_selector) {
      var buttons_selector = votes_selector + " [type='submit']";

      $("body").on("click", buttons_selector, function(event) {
        var votes = $(event.target).closest(votes_selector);
        var not_allowed = $("div.participation-not-allowed", votes);

        // custom: the note of the user view (admin topbar) counts only while that view is on
        if (!$("body").hasClass("-preview-mode")) {
          not_allowed = not_allowed.filter(function() {
            return $(this).closest(".js-studio-show-on-preview").length === 0;
          });
        }

        if (not_allowed.length > 0) {
          event.preventDefault();
          not_allowed.show().focus();

          if (votes.parent().hasClass('comment-votes')) { // custom
            votes.find('.comment-votes-controls').hide() // custom
            not_allowed.css('display', 'inline') // custom
          } else if (votes_selector === "div.votes" || votes.hasClass("-rating")) { // custom: -rating
            $("button", votes).prop("disabled", true);
          } else {
            $(event.target).closest("form").remove();
          }
        }
      });
    },
    initialize: function() {
      App.ParticipationNotAllowed.not_allowed("div.votes");
      App.ParticipationNotAllowed.not_allowed("div.supports");
    }
  };
}).call(this);
