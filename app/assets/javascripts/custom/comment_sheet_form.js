(function() {
  "use strict";

  // The writing line of the comment sheet (comments/_sheet_form): one line that opens
  // when it gets the focus and stays open while something is written in it. "Cancel"
  // empties and closes it, a sent comment closes it too. The line of a reply is opened
  // and closed by App.Comments; this puts the cursor into it.
  App.CommentSheetForm = {
    initialize: function() {
      if (this.bound) {
        return;
      }

      this.bound = true;

      $(document).on("focusin", ".js-comment-sheet-form textarea", (event) => {
        $(event.currentTarget).closest(".js-comment-sheet-form").addClass("is-open");
      });

      $(document).on("click", ".js-comment-sheet-cancel", (event) => {
        var form = $(event.currentTarget).closest(".js-comment-sheet-form");

        this.close(form);

        if (form.hasClass("-reply")) {
          form.hide();

          // Back to "Reply", so who works with the keyboard stays at this comment.
          $(".js-add-comment-link[data-id='" + (form.attr("id") || "").replace("js-comment-form-", "") + "']")
            .trigger("focus");
        }
      });

      $(document).on("ajax:beforeSend", ".js-comment-sheet-form form", (event) => {
        $(event.currentTarget).find(".callout").remove();
      });

      $(document).on("ajax:success", ".js-comment-sheet-form form", (event) => {
        this.close($(event.currentTarget).closest(".js-comment-sheet-form"));
      });

      // App.Comments answers the click on "Reply" on its way up and stops it there, so
      // this listens on the way down and acts once the line is shown.
      document.addEventListener("click", (event) => {
        var link = event.target.closest ? event.target.closest(".dt-comment .js-add-comment-link") : null;

        if (!link) {
          return;
        }

        window.setTimeout(() => {
          var form = $("#js-comment-form-" + link.getAttribute("data-id"));

          if (form.is(":visible")) {
            // Who is not signed in gets a hint in place of the line.
            form.addClass("is-open").find("textarea, .dt-comment-reply-gate--text").first().trigger("focus");
          }
        }, 0);
      }, true);
    },

    close: function(form) {
      var field = form.find("textarea");

      field.val("").css("height", "");
      form.find(".callout").remove();
      form.removeClass("is-open");

      if (form.has(document.activeElement).length) {
        document.activeElement.blur();
      }
    }
  };
}).call(this);
